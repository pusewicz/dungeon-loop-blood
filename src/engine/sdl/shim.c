#include <SDL3/SDL.h>
#include <stdint.h>
#include <string.h>

enum {
  EVENT_NONE,
  EVENT_QUIT,
  EVENT_KEY_DOWN,
  EVENT_KEY_UP,
  EVENT_BUTTON_DOWN,
  EVENT_BUTTON_UP,
  EVENT_STICK,
  EVENT_GAMEPAD_REMOVED,
  EVENT_FOCUS_LOST,
  EVENT_FOCUS_GAINED,
  EVENT_MINIMIZED,
  EVENT_RESTORED,
  EVENT_FULL_SCREEN_ENTERED,
  EVENT_FULL_SCREEN_LEFT,
};

#define TEXT_SIZE 256
#define SAMPLE_RATE 48000
#define CHANNELS 2
#define STICK_RANGE 32767.0f

static SDL_Window *window;
static SDL_Renderer *renderer;
static SDL_Texture *texture;
static int texture_width;
static int texture_height;
static SDL_AudioStream *stream;
static SDL_Gamepad *gamepad;
static float stick_x;
static float stick_y;

static void text_copy(char *target, const uint8_t *text, size_t size) {
  if (size >= TEXT_SIZE) size = TEXT_SIZE - 1;
  memcpy(target, text, size);
  target[size] = 0;
}

static uint64_t text_give(const char *text, uint8_t *target, size_t size) {
  size_t length = text ? strlen(text) : 0;
  if (length > size) length = size;
  if (length > 0) memcpy(target, text, length);
  return length;
}

static void gamepad_open(SDL_JoystickID id) {
  if (!gamepad) gamepad = SDL_OpenGamepad(id);
}

int32_t gt_open(const uint8_t *title, size_t title_size, const uint8_t *id, size_t id_size, int32_t width, int32_t height,
                int32_t minimum_width, int32_t minimum_height, int32_t hidden) {
  char title_text[TEXT_SIZE];
  char id_text[TEXT_SIZE];
  text_copy(title_text, title, title_size);
  text_copy(id_text, id, id_size);
  SDL_SetAppMetadata(title_text, NULL, id_text);
  if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD)) return 0;

  SDL_WindowFlags flags = SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY | (hidden ? SDL_WINDOW_HIDDEN : 0);
  float scale = SDL_GetDisplayContentScale(SDL_GetPrimaryDisplay());
  if (scale <= 0.0f) scale = 1.0f;
#ifdef __APPLE__
  scale = 1.0f;
#endif
  window = SDL_CreateWindow(title_text, (int)((float)width * scale), (int)((float)height * scale), flags);
  if (!window) return 0;
  SDL_SetWindowMinimumSize(window, minimum_width, minimum_height);
  renderer = SDL_CreateRenderer(window, NULL);
  if (!renderer) return 0;
  SDL_SetRenderVSync(renderer, 1);

  int count = 0;
  SDL_JoystickID *ids = SDL_GetGamepads(&count);
  if (ids && count > 0) gamepad_open(ids[0]);
  SDL_free(ids);
  return 1;
}

void gt_close(void) {
  if (stream) SDL_DestroyAudioStream(stream);
  if (gamepad) SDL_CloseGamepad(gamepad);
  if (texture) SDL_DestroyTexture(texture);
  if (renderer) SDL_DestroyRenderer(renderer);
  if (window) SDL_DestroyWindow(window);
  stream = NULL;
  gamepad = NULL;
  texture = NULL;
  renderer = NULL;
  window = NULL;
  SDL_Quit();
}

int32_t gt_next_event(int32_t *code, float *x, float *y) {
  SDL_Event event;
  *code = 0;
  *x = 0.0f;
  *y = 0.0f;
  while (SDL_PollEvent(&event)) {
    switch (event.type) {
    case SDL_EVENT_QUIT:
      return EVENT_QUIT;
    case SDL_EVENT_KEY_DOWN:
      if (event.key.repeat) break;
      *code = (int32_t)event.key.scancode;
      return EVENT_KEY_DOWN;
    case SDL_EVENT_KEY_UP:
      *code = (int32_t)event.key.scancode;
      return EVENT_KEY_UP;
    case SDL_EVENT_GAMEPAD_ADDED:
      gamepad_open(event.gdevice.which);
      break;
    case SDL_EVENT_GAMEPAD_REMOVED:
      if (!gamepad || SDL_GetGamepadID(gamepad) != event.gdevice.which) break;
      SDL_CloseGamepad(gamepad);
      gamepad = NULL;
      stick_x = 0.0f;
      stick_y = 0.0f;
      return EVENT_GAMEPAD_REMOVED;
    case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
      *code = (int32_t)event.gbutton.button;
      return EVENT_BUTTON_DOWN;
    case SDL_EVENT_GAMEPAD_BUTTON_UP:
      *code = (int32_t)event.gbutton.button;
      return EVENT_BUTTON_UP;
    case SDL_EVENT_GAMEPAD_AXIS_MOTION:
      if (event.gaxis.axis == SDL_GAMEPAD_AXIS_LEFTX) stick_x = (float)event.gaxis.value / STICK_RANGE;
      else if (event.gaxis.axis == SDL_GAMEPAD_AXIS_LEFTY) stick_y = (float)event.gaxis.value / STICK_RANGE;
      else break;
      *x = stick_x;
      *y = stick_y;
      return EVENT_STICK;
    case SDL_EVENT_WINDOW_FOCUS_LOST:
      return EVENT_FOCUS_LOST;
    case SDL_EVENT_WINDOW_FOCUS_GAINED:
      return EVENT_FOCUS_GAINED;
    case SDL_EVENT_WINDOW_MINIMIZED:
      return EVENT_MINIMIZED;
    case SDL_EVENT_WINDOW_RESTORED:
      return EVENT_RESTORED;
    case SDL_EVENT_WINDOW_ENTER_FULLSCREEN:
      return EVENT_FULL_SCREEN_ENTERED;
    case SDL_EVENT_WINDOW_LEAVE_FULLSCREEN:
      return EVENT_FULL_SCREEN_LEFT;
    default:
      break;
    }
  }
  return EVENT_NONE;
}

void gt_scale(int32_t *width, int32_t *height, int32_t *pixel_width, int32_t *pixel_height, float *density, float *display,
              int32_t *full_screen) {
  int w = 0, h = 0, pw = 0, ph = 0;
  SDL_GetWindowSize(window, &w, &h);
  SDL_GetWindowSizeInPixels(window, &pw, &ph);
  *width = w;
  *height = h;
  *pixel_width = pw;
  *pixel_height = ph;
  *density = SDL_GetWindowPixelDensity(window);
  *display = SDL_GetWindowDisplayScale(window);
  *full_screen = (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN) != 0;
}

int32_t gt_is_visible(void) {
  return (SDL_GetWindowFlags(window) & (SDL_WINDOW_MINIMIZED | SDL_WINDOW_HIDDEN | SDL_WINDOW_OCCLUDED)) == 0;
}

int32_t gt_present(const uint8_t *pixels, size_t size, int32_t width, int32_t height, int32_t source_x, int32_t source_y,
                   int32_t source_width, int32_t source_height, int32_t output_x, int32_t output_y, int32_t output_width,
                   int32_t output_height, int32_t red, int32_t green, int32_t blue) {
  if (width <= 0 || height <= 0 || size < (size_t)width * (size_t)height * 4) return 0;
  if (!texture || texture_width != width || texture_height != height) {
    if (texture) SDL_DestroyTexture(texture);
    texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STREAMING, width, height);
    if (!texture) return 0;
    SDL_SetTextureScaleMode(texture, SDL_SCALEMODE_NEAREST);
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_NONE);
    texture_width = width;
    texture_height = height;
  }
  if (!SDL_UpdateTexture(texture, NULL, pixels, width * 4)) return 0;
  SDL_FRect source = {(float)source_x, (float)source_y, (float)source_width, (float)source_height};
  SDL_FRect output = {(float)output_x, (float)output_y, (float)output_width, (float)output_height};
  SDL_SetRenderDrawColor(renderer, (Uint8)red, (Uint8)green, (Uint8)blue, 255);
  SDL_RenderClear(renderer);
  SDL_RenderTexture(renderer, texture, &source, &output);
  return SDL_RenderPresent(renderer);
}

void gt_set_full_screen(int32_t full_screen) {
  SDL_SetWindowFullscreen(window, full_screen != 0);
}

uint64_t gt_key_name(int32_t code, uint8_t *target, size_t size) {
  SDL_Keycode key = SDL_GetKeyFromScancode((SDL_Scancode)code, SDL_KMOD_NONE, false);
  return text_give(SDL_GetKeyName(key), target, size);
}

uint64_t gt_button_name(int32_t code, uint8_t *target, size_t size) {
  const char *name = NULL;
  if (gamepad) {
    switch (SDL_GetGamepadButtonLabel(gamepad, (SDL_GamepadButton)code)) {
    case SDL_GAMEPAD_BUTTON_LABEL_A: name = "A"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_B: name = "B"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_X: name = "X"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_Y: name = "Y"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_CROSS: name = "Cross"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_CIRCLE: name = "Circle"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_SQUARE: name = "Square"; break;
    case SDL_GAMEPAD_BUTTON_LABEL_TRIANGLE: name = "Triangle"; break;
    default: break;
    }
  }
  return text_give(name, target, size);
}

int32_t gt_audio_open(void) {
  if (stream) return 1;
  if (!SDL_InitSubSystem(SDL_INIT_AUDIO)) return 0;
  SDL_AudioSpec spec = {SDL_AUDIO_F32, CHANNELS, SAMPLE_RATE};
  stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, NULL, NULL);
  if (!stream) return 0;
  return SDL_ResumeAudioStreamDevice(stream);
}

uint64_t gt_audio_queued(void) {
  if (!stream) return 0;
  int bytes = SDL_GetAudioStreamQueued(stream);
  return bytes > 0 ? (uint64_t)bytes / (sizeof(float) * CHANNELS) : 0;
}

void gt_audio_push(const float *frames, size_t count) {
  if (stream) SDL_PutAudioStreamData(stream, frames, (int)(count * sizeof(float)));
}

uint64_t gt_ticks_ns(void) {
  return SDL_GetTicksNS();
}

void gt_sleep_ms(uint32_t duration) {
  SDL_Delay(duration);
}

uint64_t gt_user_folder(const uint8_t *id, size_t id_size, uint8_t *target, size_t size) {
  char id_text[TEXT_SIZE];
  text_copy(id_text, id, id_size);
  char *path = SDL_GetPrefPath(NULL, id_text);
  uint64_t length = text_give(path, target, size);
  SDL_free(path);
  return length;
}

uint64_t gt_base_folder(uint8_t *target, size_t size) {
  return text_give(SDL_GetBasePath(), target, size);
}

void gt_show_failure(const uint8_t *title, size_t title_size, const uint8_t *message, size_t message_size) {
  char title_text[TEXT_SIZE];
  char message_text[TEXT_SIZE * 4];
  text_copy(title_text, title, title_size);
  if (message_size >= sizeof(message_text)) message_size = sizeof(message_text) - 1;
  memcpy(message_text, message, message_size);
  message_text[message_size] = 0;
  SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, title_text, message_text, window);
}

uint64_t gt_failure(uint8_t *target, size_t size) {
  return text_give(SDL_GetError(), target, size);
}
