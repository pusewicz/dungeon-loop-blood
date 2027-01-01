#ifndef _WIN32
#include <poll.h>
#endif
#include <SDL3/SDL.h>
#include <signal.h>
#include <stdint.h>

enum {
  PATH_SIZE = 1024,
};

static SDL_Process *process;

int32_t gv_start(const uint8_t *path, size_t path_size, int32_t width, int32_t height, int32_t rate) {
  char target[PATH_SIZE];
  char size_text[32];
  char rate_text[16];
  if (process != NULL || path_size >= sizeof target) return 0;
  SDL_memcpy(target, path, path_size);
  target[path_size] = '\0';
  SDL_snprintf(size_text, sizeof size_text, "%dx%d", width, height);
  SDL_snprintf(rate_text, sizeof rate_text, "%d", rate);
  const char *const command[] = {
      "ffmpeg", "-loglevel", "error",    "-y",      "-f", "rawvideo", "-pix_fmt", "rgba",
      "-s",     size_text,   "-r",       rate_text, "-i", "-",        "-c:v",     "libx264",
      "-crf",   "14",        "-pix_fmt", "yuv420p", target, NULL,
  };
#ifdef SIGPIPE
  signal(SIGPIPE, SIG_IGN);
#endif
  SDL_PropertiesID properties = SDL_CreateProperties();
  SDL_SetPointerProperty(properties, SDL_PROP_PROCESS_CREATE_ARGS_POINTER, (void *)(uintptr_t)command);
  SDL_SetNumberProperty(properties, SDL_PROP_PROCESS_CREATE_STDIN_NUMBER, SDL_PROCESS_STDIO_APP);
  process = SDL_CreateProcessWithProperties(properties);
  SDL_DestroyProperties(properties);
  if (process == NULL) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Cannot start ffmpeg: %s", SDL_GetError());
    return 0;
  }
  return 1;
}

static void wait_for_pipe(SDL_IOStream *input) {
#ifndef _WIN32
  Sint64 descriptor = SDL_GetNumberProperty(SDL_GetIOProperties(input), SDL_PROP_IOSTREAM_FILE_DESCRIPTOR_NUMBER, -1);
  if (descriptor >= 0) {
    struct pollfd pipe = {.fd = (int)descriptor, .events = POLLOUT};
    poll(&pipe, 1, 100);
    return;
  }
#endif
  SDL_Delay(1);
}

int32_t gv_write(const uint8_t *pixels, size_t size) {
  if (process == NULL) return 0;
  SDL_IOStream *input = SDL_GetProcessInput(process);
  while (size > 0) {
    size_t added = SDL_WriteIO(input, pixels, size);
    pixels += added;
    size -= added;
    if (added == 0) {
      if (SDL_GetIOStatus(input) != SDL_IO_STATUS_NOT_READY) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "ffmpeg stopped: %s", SDL_GetError());
        return 0;
      }
      wait_for_pipe(input);
    }
  }
  return 1;
}

int32_t gv_finish(void) {
  if (process == NULL) return 0;
  int code = -1;
  SDL_CloseIO(SDL_GetProcessInput(process));
  bool ended = SDL_WaitProcess(process, true, &code);
  SDL_DestroyProcess(process);
  process = NULL;
  if (!ended || code != 0) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "ffmpeg failed with code %d", code);
    return 0;
  }
  return 1;
}
