#include <SDL3/SDL.h>
#include <stdint.h>

#ifdef _WIN32
#define LIBRARY_EXTENSION "dll"
#elif defined(__APPLE__)
#define LIBRARY_EXTENSION "dylib"
#else
#define LIBRARY_EXTENSION "so"
#endif

typedef uint64_t (*Entry)(uint32_t op, uint64_t a, uint64_t b, uint64_t c, uint64_t d);

typedef struct {
  SDL_SharedObject *handle;
  char *path;
  Entry entry;
} Loaded_Library;

static char *directory;
static char *source_path;
static SDL_Time last_write;
static int count;
static Loaded_Library *libraries;

int32_t gh_init(const uint8_t *name, size_t name_size, const uint8_t *entry, size_t entry_size) {
  (void)entry;
  (void)entry_size;
  const char *base = SDL_GetBasePath();
  if (base == NULL) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Cannot find the executable directory: %s", SDL_GetError());
    return 0;
  }
  SDL_free(directory);
  SDL_free(source_path);
  directory = SDL_strdup(base);
  source_path = NULL;
  last_write = 0;
  return SDL_asprintf(&source_path, "%s%.*s." LIBRARY_EXTENSION, directory, (int)name_size, (const char *)name) > 0;
}

void gh_destroy(void) {
  for (int index = 0; index < count; index++) {
    SDL_UnloadObject(libraries[index].handle);
    SDL_RemovePath(libraries[index].path);
    SDL_free(libraries[index].path);
  }
  SDL_free(libraries);
  SDL_free(source_path);
  SDL_free(directory);
  libraries = NULL;
  source_path = NULL;
  directory = NULL;
  count = 0;
  last_write = 0;
}

int32_t gh_poll(const uint8_t *entry, size_t entry_size) {
  SDL_PathInfo info;
  if (source_path == NULL || !SDL_GetPathInfo(source_path, &info) || info.modify_time == last_write) return 0;
  last_write = info.modify_time;

  char name[128];
  if (entry_size >= sizeof name) return 0;
  SDL_memcpy(name, entry, entry_size);
  name[entry_size] = '\0';
  char *path = NULL;
  if (SDL_asprintf(&path, "%shot_%" SDL_PRIu64 "_%d." LIBRARY_EXTENSION, directory, SDL_GetPerformanceCounter(), count) <= 0) {
    return 0;
  }
  Loaded_Library library = {.path = path};
  if (!SDL_CopyFile(source_path, path)) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Cannot copy the library: %s", SDL_GetError());
  } else if ((library.handle = SDL_LoadObject(path)) == NULL) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Cannot load the library: %s", SDL_GetError());
  } else if ((library.entry = (Entry)SDL_LoadFunction(library.handle, name)) == NULL) {
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "The library does not export the module API");
  } else {
    Loaded_Library *grown = SDL_realloc(libraries, ((size_t)count + 1) * sizeof library);
    if (grown != NULL) {
      libraries = grown;
      libraries[count] = library;
      count += 1;
      return 1;
    }
  }
  if (library.handle != NULL) SDL_UnloadObject(library.handle);
  SDL_RemovePath(path);
  SDL_free(path);
  return 0;
}

void gh_refuse(void) {
  if (count == 0) return;
  count -= 1;
  SDL_RemovePath(libraries[count].path);
  SDL_free(libraries[count].path);
}

int32_t gh_count(void) {
  return count;
}

uint64_t gh_call(int32_t age, uint32_t op, uint64_t a, uint64_t b, uint64_t c, uint64_t d) {
  if (age < 0 || age >= count) return 0;
  return libraries[count - 1 - age].entry(op, a, b, c, d);
}
