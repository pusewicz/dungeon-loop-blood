#include <SDL3/SDL.h>
#include <stdint.h>

#include "game_miniaudio.h"

enum {
  SAMPLE_RATE = 48000,
  SOUND_GROUP_COUNT = 3,
  MAX_LOOPS = 8,
  VOICE_COUNT = 32,
  LOOP_COUNT = MAX_LOOPS * 2,
  FADE_FRAMES = SAMPLE_RATE / 20,
  SMOOTH_FRAMES = SAMPLE_RATE / 100,
  BLOCK_FRAMES = 256,
  MAX_CLIPS = 256,
};

static const float LIMITER_CEILING = 0.9f;
static const float LIMITER_RELEASE = (float)(1.0 / (0.2 * SAMPLE_RATE));

typedef struct {
  float left;
  float right;
} Stereo;

typedef struct {
  size_t count;
  Stereo *frames;
} Clip;

typedef struct {
  ma_sound sound;
  ma_audio_buffer_ref source;
  bool active;
  bool ending;
  bool requested;
  uint64_t loop;
  uint64_t started;
} Voice;

typedef struct {
  bool system;
  SDL_AudioStream *stream;
  ma_engine engine;
  ma_resource_manager resources;
  bool resources_ready;
  bool engine_ready;
  int group_count;
  ma_sound_group groups[SOUND_GROUP_COUNT];
  bool paused[SOUND_GROUP_COUNT];
  int clip_count;
  Clip clips[MAX_CLIPS];
  Voice voices[VOICE_COUNT];
  Voice loops[LOOP_COUNT];
  uint64_t play_count;
  float limiter_gain;
  SDL_AtomicInt allocations;
} Audio;

static bool check(ma_result result) {
  if (result != MA_SUCCESS) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "miniaudio failed: %s", ma_result_description(result));
    return false;
  }
  return true;
}

static void *count_malloc(size_t size, void *user_data) {
  SDL_AddAtomicInt(&((Audio *)user_data)->allocations, 1);
  return SDL_malloc(size);
}

static void *count_realloc(void *memory, size_t size, void *user_data) {
  SDL_AddAtomicInt(&((Audio *)user_data)->allocations, 1);
  return SDL_realloc(memory, size);
}

static void count_free(void *memory, void *user_data) {
  (void)user_data;
  SDL_free(memory);
}

static void lock(Audio *audio) {
  if (audio->stream != NULL) SDL_LockAudioStream(audio->stream);
}

static void unlock(Audio *audio) {
  if (audio->stream != NULL) SDL_UnlockAudioStream(audio->stream);
}

static void limit(float *gain, int count, Stereo output[]) {
  for (int index = 0; index < count; index++) {
    Stereo *frame = &output[index];
    *gain += (1 - *gain) * LIMITER_RELEASE;
    float peak = SDL_max(SDL_fabsf(frame->left), SDL_fabsf(frame->right));
    if (peak * *gain > LIMITER_CEILING) *gain = LIMITER_CEILING / peak;
    frame->left *= *gain;
    frame->right *= *gain;
  }
}

static void render(Audio *audio, int count, Stereo output[]) {
  ma_uint64 read = 0;
  if (ma_engine_read_pcm_frames(&audio->engine, output, (ma_uint64)count, &read) != MA_SUCCESS) read = 0;
  for (int index = (int)read; index < count; index++) output[index] = (Stereo){0};
  limit(&audio->limiter_gain, count, output);
}

static void SDLCALL output_callback(void *user_data, SDL_AudioStream *stream, int additional, int total) {
  (void)total;
  Stereo frames[BLOCK_FRAMES];
  for (int left = additional; left > 0; left -= (int)sizeof frames) {
    render(user_data, BLOCK_FRAMES, frames);
    if (!SDL_PutAudioStreamData(stream, frames, sizeof frames)) return;
  }
}

static void voice_stop(Voice *voice) {
  if (voice->active) {
    ma_sound_uninit(&voice->sound);
    ma_audio_buffer_ref_uninit(&voice->source);
    *voice = (Voice){0};
  }
}

static void stop_everything(Audio *audio) {
  for (int index = 0; index < VOICE_COUNT; index++) voice_stop(&audio->voices[index]);
  for (int index = 0; index < LOOP_COUNT; index++) voice_stop(&audio->loops[index]);
}

static void delete_clips(Audio *audio) {
  for (int index = 0; index < audio->clip_count; index++) ma_free(audio->clips[index].frames, NULL);
  audio->clip_count = 0;
}

void ga_destroy(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  if (audio == NULL) return;
  if (audio->stream != NULL) {
    SDL_DestroyAudioStream(audio->stream);
    audio->stream = NULL;
  }
  if (audio->system) SDL_QuitSubSystem(SDL_INIT_AUDIO);
  stop_everything(audio);
  for (int group = 0; group < audio->group_count; group++) ma_sound_group_uninit(&audio->groups[group]);
  if (audio->engine_ready) ma_engine_uninit(&audio->engine);
  if (audio->resources_ready) ma_resource_manager_uninit(&audio->resources);
  delete_clips(audio);
  SDL_free(audio);
}

uint64_t ga_create(void) {
  Audio *audio = SDL_calloc(1, sizeof *audio);
  if (audio == NULL) return 0;
  audio->limiter_gain = 1;
  ma_allocation_callbacks allocations = {
      .pUserData = audio, .onMalloc = count_malloc, .onRealloc = count_realloc, .onFree = count_free};
  ma_resource_manager_config resources = ma_resource_manager_config_init();
  resources.jobThreadCount = 0;
  resources.flags = MA_RESOURCE_MANAGER_FLAG_NON_BLOCKING | MA_RESOURCE_MANAGER_FLAG_NO_THREADING;
  resources.allocationCallbacks = allocations;
  ma_engine_config config = ma_engine_config_init();
  config.noDevice = MA_TRUE;
  config.channels = 2;
  config.sampleRate = SAMPLE_RATE;
  config.pResourceManager = &audio->resources;
  config.allocationCallbacks = allocations;
  audio->resources_ready = check(ma_resource_manager_init(&resources, &audio->resources));
  audio->engine_ready = audio->resources_ready && check(ma_engine_init(&config, &audio->engine));
  bool ready = audio->engine_ready;
  for (int group = 0; ready && group < SOUND_GROUP_COUNT; group++) {
    ma_sound_group_config group_config = ma_sound_group_config_init_2(&audio->engine);
    group_config.volumeSmoothTimeInPCMFrames = SMOOTH_FRAMES;
    group_config.flags = MA_SOUND_FLAG_NO_SPATIALIZATION | MA_SOUND_FLAG_NO_PITCH;
    ready = check(ma_sound_group_init_ex(&audio->engine, &group_config, &audio->groups[group]));
    if (ready) audio->group_count += 1;
  }
  if (!ready) {
    ga_destroy((uint64_t)(uintptr_t)audio);
    return 0;
  }
  return (uint64_t)(uintptr_t)audio;
}

int32_t ga_open_output(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  if (!SDL_InitSubSystem(SDL_INIT_AUDIO)) {
    SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "Cannot start the sound system: %s", SDL_GetError());
    return 0;
  }
  audio->system = true;
  const SDL_AudioSpec spec = {.format = SDL_AUDIO_F32, .channels = 2, .freq = SAMPLE_RATE};
  audio->stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, output_callback, audio);
  if (audio->stream == NULL || !SDL_ResumeAudioStreamDevice(audio->stream)) {
    SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "Cannot open the sound output: %s", SDL_GetError());
    return 0;
  }
  return 1;
}

void ga_set_output_active(uint64_t handle, int32_t active) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  SDL_AudioStream *stream = audio->stream;
  if (stream == NULL || SDL_AudioStreamDevicePaused(stream) == !active) return;
  bool changed = active ? SDL_ResumeAudioStreamDevice(stream) : SDL_PauseAudioStreamDevice(stream);
  if (!changed) SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "Cannot pause or resume the sound output: %s", SDL_GetError());
}

void ga_clear_sounds(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  lock(audio);
  stop_everything(audio);
  delete_clips(audio);
  unlock(audio);
}

int32_t ga_check_sound(const uint8_t *file, size_t size) {
  ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, SAMPLE_RATE);
  ma_decoder decoder;
  if (ma_decoder_init_memory(file, size, &config, &decoder) != MA_SUCCESS) return 0;
  ma_uint64 count = 0;
  ma_result result = ma_decoder_get_length_in_pcm_frames(&decoder, &count);
  ma_decoder_uninit(&decoder);
  return result == MA_SUCCESS && count > 0;
}

int32_t ga_add_sound(uint64_t handle, const uint8_t *file, size_t size) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  if (audio->clip_count >= MAX_CLIPS) return 0;
  ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, SAMPLE_RATE);
  ma_uint64 count = 0;
  void *frames = NULL;
  if (!check(ma_decode_memory(file, size, &config, &count, &frames))) return 0;
  lock(audio);
  audio->clips[audio->clip_count] = (Clip){.count = (size_t)count, .frames = frames};
  audio->clip_count += 1;
  unlock(audio);
  return 1;
}

static Voice *oldest_voice(int count, Voice voices[]) {
  Voice *chosen = &voices[0];
  for (int index = 0; index < count; index++) {
    if (!voices[index].active) return &voices[index];
    if (voices[index].started < chosen->started) chosen = &voices[index];
  }
  return chosen;
}

static void voice_adjust(Voice *voice, float gain, float pan, float pitch) {
  ma_sound_set_volume(&voice->sound, gain);
  ma_sound_set_pan(&voice->sound, pan);
  ma_sound_set_pitch(&voice->sound, pitch);
}

static bool voice_start(Audio *audio, Voice *voice, int32_t sound, int32_t group, float gain, float pan, float pitch,
                        bool looping) {
  voice_stop(voice);
  if (sound < 0 || sound >= audio->clip_count || group < 0 || group >= SOUND_GROUP_COUNT) return false;
  const Clip *clip = &audio->clips[sound];
  if (!check(ma_audio_buffer_ref_init(ma_format_f32, 2, clip->frames, clip->count, &voice->source))) return false;
  if (!check(ma_sound_init_from_data_source(&audio->engine, &voice->source, MA_SOUND_FLAG_NO_SPATIALIZATION,
                                            &audio->groups[group], &voice->sound))) {
    ma_audio_buffer_ref_uninit(&voice->source);
    return false;
  }
  audio->play_count += 1;
  voice->active = true;
  voice->started = audio->play_count;
  voice_adjust(voice, gain, pan, pitch);
  if (looping) {
    ma_sound_set_looping(&voice->sound, MA_TRUE);
    ma_sound_set_fade_in_pcm_frames(&voice->sound, 0, 1, FADE_FRAMES);
  }
  return check(ma_sound_start(&voice->sound));
}

void ga_update_begin(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  lock(audio);
  for (int index = 0; index < VOICE_COUNT; index++) {
    Voice *voice = &audio->voices[index];
    if (voice->active && ma_sound_at_end(&voice->sound)) voice_stop(voice);
  }
  for (int index = 0; index < LOOP_COUNT; index++) audio->loops[index].requested = false;
}

void ga_play(uint64_t handle, int32_t sound, int32_t group, float gain, float pan, float pitch) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  (void)voice_start(audio, oldest_voice(VOICE_COUNT, audio->voices), sound, group, gain, pan, pitch, false);
}

void ga_loop(uint64_t handle, uint64_t id, int32_t sound, int32_t group, float gain, float pan, float pitch) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  for (int index = 0; index < LOOP_COUNT; index++) {
    Voice *loop = &audio->loops[index];
    if (loop->active && !loop->ending && loop->loop == id) {
      voice_adjust(loop, gain, pan, pitch);
      loop->requested = true;
      return;
    }
  }
  Voice *loop = oldest_voice(LOOP_COUNT, audio->loops);
  if (voice_start(audio, loop, sound, group, gain, pan, pitch, true)) {
    loop->loop = id;
    loop->requested = true;
  }
}

void ga_update_end(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  for (int index = 0; index < LOOP_COUNT; index++) {
    Voice *loop = &audio->loops[index];
    if (!loop->active) continue;
    if (loop->ending) {
      if (!ma_sound_is_playing(&loop->sound)) voice_stop(loop);
    } else if (!loop->requested) {
      loop->ending = true;
      ma_sound_stop_with_fade_in_pcm_frames(&loop->sound, FADE_FRAMES);
    }
  }
  unlock(audio);
}

void ga_set_volume(uint64_t handle, float master, float effects, float music, float interface) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  const float groups[SOUND_GROUP_COUNT] = {effects, music, interface};
  lock(audio);
  (void)check(ma_engine_set_volume(&audio->engine, master));
  for (int group = 0; group < SOUND_GROUP_COUNT; group++) ma_sound_group_set_volume(&audio->groups[group], groups[group]);
  unlock(audio);
}

void ga_set_paused(uint64_t handle, int32_t effects, int32_t music, int32_t interface) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  const bool paused[SOUND_GROUP_COUNT] = {effects != 0, music != 0, interface != 0};
  if (SDL_memcmp(paused, audio->paused, sizeof audio->paused) == 0) return;
  lock(audio);
  for (int group = 0; group < SOUND_GROUP_COUNT; group++) {
    ma_sound *sound = &audio->groups[group];
    if (paused[group] && !audio->paused[group]) {
      ma_sound_stop_with_fade_in_pcm_frames(sound, SMOOTH_FRAMES);
    } else if (!paused[group] && audio->paused[group]) {
      ma_sound_reset_stop_time_and_fade(sound);
      ma_sound_set_fade_in_pcm_frames(sound, 0, 1, SMOOTH_FRAMES);
      (void)check(ma_sound_start(sound));
    }
    audio->paused[group] = paused[group];
  }
  unlock(audio);
}

void ga_render(uint64_t handle, float *output, size_t count) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  render(audio, (int)(count / 2), (Stereo *)output);
}

uint64_t ga_allocations(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  return (uint64_t)SDL_GetAtomicInt(&audio->allocations);
}

void ga_test_stop_voices(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  for (int index = 0; index < VOICE_COUNT; index++) {
    if (audio->voices[index].active) ma_sound_stop(&audio->voices[index].sound);
  }
  audio->limiter_gain = 1;
}

uint64_t ga_test_decode(const uint8_t *file, size_t size, float *output, size_t count) {
  ma_decoder_config config = ma_decoder_config_init(ma_format_f32, 2, SAMPLE_RATE);
  ma_uint64 frames = 0;
  void *samples = NULL;
  if (ma_decode_memory(file, size, &config, &frames, &samples) != MA_SUCCESS) return 0;
  size_t copied = SDL_min((size_t)frames * 2, count);
  SDL_memcpy(output, samples, copied * sizeof(float));
  ma_free(samples, NULL);
  return frames;
}

uint64_t ga_test_played_frames(uint64_t handle) {
  Audio *audio = (Audio *)(uintptr_t)handle;
  for (int wait = 0; wait < 500 && ma_engine_get_time_in_pcm_frames(&audio->engine) == 0; wait++) SDL_Delay(10);
  return ma_engine_get_time_in_pcm_frames(&audio->engine);
}

int32_t ga_test_dummy_driver(void) {
  return SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "dummy", SDL_HINT_OVERRIDE);
}
