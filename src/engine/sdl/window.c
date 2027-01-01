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
  EVENT_DISPLAY_CHANGED,
  EVENT_MAXIMIZED,
  EVENT_FINGER_DOWN,
  EVENT_FINGER_MOVED,
  EVENT_FINGER_UP,
  EVENT_FINGER_CANCELED,
};

#define TEXT_SIZE 256
#define STICK_RANGE 32767.0f

static SDL_Window *window;
static SDL_FingerID finger;
static SDL_Gamepad *gamepad;
static SDL_DisplayID shown_display;
static float shown_content;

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

#define LOG_LINES 32
#define LOG_LINE_SIZE 512

static char log_lines[LOG_LINES][LOG_LINE_SIZE];
static int32_t log_levels[LOG_LINES];
static int log_first;
static int log_count;
static SDL_SpinLock log_lock;

static void SDLCALL log_keep(void *user_data, int category, SDL_LogPriority priority, const char *message) {
  (void)user_data;
  (void)category;
  int32_t level = priority >= SDL_LOG_PRIORITY_ERROR ? 2 : priority >= SDL_LOG_PRIORITY_WARN ? 1 : 0;
  SDL_LockSpinlock(&log_lock);
  if (log_count < LOG_LINES) {
    int at = (log_first + log_count) % LOG_LINES;
    SDL_strlcpy(log_lines[at], message, LOG_LINE_SIZE);
    log_levels[at] = level;
    log_count += 1;
  }
  SDL_UnlockSpinlock(&log_lock);
}

void gt_log_start(void) {
  SDL_SetLogOutputFunction(log_keep, NULL);
}

void gt_log(int32_t level, const uint8_t *text, size_t size) {
  char line[LOG_LINE_SIZE];
  if (size >= sizeof line) size = sizeof line - 1;
  memcpy(line, text, size);
  line[size] = 0;
  log_keep(NULL, 0, level >= 2 ? SDL_LOG_PRIORITY_ERROR : level == 1 ? SDL_LOG_PRIORITY_WARN : SDL_LOG_PRIORITY_INFO, line);
}

uint64_t gt_log_take(int32_t *level, uint8_t *target, size_t size) {
  uint64_t length = 0;
  SDL_LockSpinlock(&log_lock);
  if (log_count > 0) {
    length = text_give(log_lines[log_first], target, size);
    *level = log_levels[log_first];
    if (length == 0) length = text_give(" ", target, size);
    log_first = (log_first + 1) % LOG_LINES;
    log_count -= 1;
  }
  SDL_UnlockSpinlock(&log_lock);
  return length;
}

static void gamepad_open(SDL_JoystickID id) {
  if (!gamepad) gamepad = SDL_OpenGamepad(id);
}

static void gamepad_open_first(void) {
  int count = 0;
  SDL_JoystickID *ids = SDL_GetGamepads(&count);
  if (ids && count > 0) gamepad_open(ids[0]);
  SDL_free(ids);
}

#ifdef _WIN32

#include <windows.h>

typedef DPI_AWARENESS_CONTEXT(WINAPI *Get_Context)(void);
typedef BOOL(WINAPI *Contexts_Equal)(DPI_AWARENESS_CONTEXT a, DPI_AWARENESS_CONTEXT b);

static const char *dpi_awareness(void) {
  HMODULE library = GetModuleHandleW(L"user32.dll");
  Get_Context get = (Get_Context)(void (*)(void))GetProcAddress(library, "GetThreadDpiAwarenessContext");
  Contexts_Equal equal = (Contexts_Equal)(void (*)(void))GetProcAddress(library, "AreDpiAwarenessContextsEqual");
  if (!get || !equal) return "not known, the system is too old";
  DPI_AWARENESS_CONTEXT current = get();
  if (equal(current, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) return "per monitor, version 2";
  if (equal(current, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE)) return "per monitor";
  return equal(current, DPI_AWARENESS_CONTEXT_SYSTEM_AWARE) ? "system" : "none";
}

#else

static const char *dpi_awareness(void) {
  return "";
}

#endif

uint64_t gt_dpi_awareness(uint8_t *target, size_t size) {
  return text_give(dpi_awareness(), target, size);
}

int32_t gt_open(const uint8_t *title, size_t title_size, const uint8_t *id, size_t id_size, const uint8_t *version,
                size_t version_size, int32_t width, int32_t height, int32_t mouse_is_touch) {
  char title_text[TEXT_SIZE];
  char id_text[TEXT_SIZE];
  char version_text[TEXT_SIZE];
  text_copy(title_text, title, title_size);
  text_copy(id_text, id, id_size);
  text_copy(version_text, version, version_size);
  if (mouse_is_touch) SDL_SetHint(SDL_HINT_MOUSE_TOUCH_EVENTS, "1");
  if (!SDL_SetAppMetadata(title_text, version_text, id_text) || !SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD)) return 0;

  SDL_WindowFlags flags = SDL_WINDOW_HIDDEN | SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY;
#ifdef SDL_PLATFORM_IOS
  SDL_SetHint(SDL_HINT_IOS_HIDE_HOME_INDICATOR, "2");
  flags |= SDL_WINDOW_BORDERLESS;
#endif
  window = SDL_CreateWindow(title_text, width, height, flags);
  if (!window) return 0;
  shown_display = SDL_GetDisplayForWindow(window);
  shown_content = 0.0f;
  finger = 0;
  gamepad_open_first();
  return 1;
}

int32_t gt_show(void) {
  return SDL_ShowWindow(window);
}

int32_t gt_usable_area(int32_t *x, int32_t *y, int32_t *width, int32_t *height) {
  SDL_Rect usable;
  if (!SDL_GetDisplayUsableBounds(SDL_GetDisplayForWindow(window), &usable)) return 0;
  int top = 0, left = 0, bottom = 0, right = 0;
  SDL_GetWindowBordersSize(window, &top, &left, &bottom, &right);
  *x = usable.x + left;
  *y = usable.y + top;
  *width = usable.w - left - right;
  *height = usable.h - top - bottom;
  return *width > 0 && *height > 0;
}

void gt_position(int32_t *x, int32_t *y) {
  int px = 0, py = 0;
  SDL_GetWindowPosition(window, &px, &py);
  *x = px;
  *y = py;
}

int32_t gt_is_fixed(void) {
#ifdef SDL_PLATFORM_IOS
  return 1;
#else
  return (SDL_GetWindowFlags(window) & (SDL_WINDOW_FULLSCREEN | SDL_WINDOW_MAXIMIZED | SDL_WINDOW_MINIMIZED)) != 0;
#endif
}

int32_t gt_display_change(float content) {
  SDL_DisplayID display = SDL_GetDisplayForWindow(window);
  int32_t change = (display == shown_display ? 1 : 0) | (content != shown_content ? 2 : 0);
  shown_display = display;
  shown_content = content;
  return change;
}

int32_t gt_set_minimum(int32_t width, int32_t height) {
  return SDL_SetWindowMinimumSize(window, width, height);
}

int32_t gt_set_size(int32_t width, int32_t height) {
  return SDL_SetWindowSize(window, width, height);
}

int32_t gt_set_position(int32_t x, int32_t y) {
  return SDL_SetWindowPosition(window, x, y);
}

int32_t gt_center(void) {
  int center = (int)SDL_WINDOWPOS_CENTERED_DISPLAY(SDL_GetDisplayForWindow(window));
  return SDL_SetWindowPosition(window, center, center);
}

uint64_t gt_display_report(int32_t index, uint8_t *target, size_t size) {
  char text[TEXT_SIZE];
  if (index == 0) {
    int x = 0, y = 0;
    SDL_GetWindowPosition(window, &x, &y);
    SDL_snprintf(text, sizeof text, "Video driver: %s. Window position: %d, %d on display %u", SDL_GetCurrentVideoDriver(), x, y,
                 SDL_GetDisplayForWindow(window));
    return text_give(text, target, size);
  }
  int count = 0;
  SDL_DisplayID *displays = SDL_GetDisplays(&count);
  uint64_t length = 0;
  if (displays && index <= count) {
    SDL_DisplayID display = displays[index - 1];
    SDL_Rect bounds = {0};
    SDL_Rect usable = {0};
    SDL_GetDisplayBounds(display, &bounds);
    SDL_GetDisplayUsableBounds(display, &usable);
    SDL_snprintf(text, sizeof text, "Display %u: %dx%d at %d, %d, usable %dx%d at %d, %d, content scale %g", display, bounds.w,
                 bounds.h, bounds.x, bounds.y, usable.w, usable.h, usable.x, usable.y,
                 (double)SDL_GetDisplayContentScale(display));
    length = text_give(text, target, size);
  }
  SDL_free(displays);
  return length;
}

SDL_Window *gt_window(void) {
  return window;
}

void gt_close(void) {
  if (gamepad) SDL_CloseGamepad(gamepad);
  if (window) SDL_DestroyWindow(window);
  gamepad = NULL;
  window = NULL;
  SDL_Quit();
}

static int32_t finger_event(const SDL_TouchFingerEvent *event, float *x, float *y) {
  if (event->type == SDL_EVENT_FINGER_DOWN && finger == 0) finger = event->fingerID;
  if (finger == 0 || event->fingerID != finger) return EVENT_NONE;
  int width = 0, height = 0;
  SDL_GetWindowSize(window, &width, &height);
  *x = event->x * (float)width;
  *y = event->y * (float)height;
  if (event->type == SDL_EVENT_FINGER_DOWN) return EVENT_FINGER_DOWN;
  if (event->type == SDL_EVENT_FINGER_MOTION) return EVENT_FINGER_MOVED;
  finger = 0;
  return event->type == SDL_EVENT_FINGER_UP ? EVENT_FINGER_UP : EVENT_FINGER_CANCELED;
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
    case SDL_EVENT_WINDOW_CLOSE_REQUESTED:
      return EVENT_QUIT;
    case SDL_EVENT_WINDOW_DISPLAY_CHANGED:
    case SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED:
      return EVENT_DISPLAY_CHANGED;
    case SDL_EVENT_KEY_DOWN:
      if (event.key.repeat || (event.key.mod & SDL_KMOD_GUI) != 0) break;
      *code = (int32_t)event.key.scancode;
      return EVENT_KEY_DOWN;
    case SDL_EVENT_KEY_UP:
      if (event.key.repeat) break;
      *code = (int32_t)event.key.scancode;
      return EVENT_KEY_UP;
    case SDL_EVENT_GAMEPAD_ADDED:
      gamepad_open(event.gdevice.which);
      break;
    case SDL_EVENT_GAMEPAD_REMOVED:
      if (!gamepad || SDL_GetGamepadID(gamepad) != event.gdevice.which) break;
      SDL_CloseGamepad(gamepad);
      gamepad = NULL;
      gamepad_open_first();
      return EVENT_GAMEPAD_REMOVED;
    case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
      *code = (int32_t)event.gbutton.button;
      return EVENT_BUTTON_DOWN;
    case SDL_EVENT_GAMEPAD_BUTTON_UP:
      *code = (int32_t)event.gbutton.button;
      return EVENT_BUTTON_UP;
    case SDL_EVENT_WINDOW_FOCUS_LOST:
      return EVENT_FOCUS_LOST;
    case SDL_EVENT_WINDOW_FOCUS_GAINED:
      return EVENT_FOCUS_GAINED;
    case SDL_EVENT_WINDOW_MINIMIZED:
      return EVENT_MINIMIZED;
    case SDL_EVENT_WINDOW_RESTORED:
      return EVENT_RESTORED;
    case SDL_EVENT_WINDOW_MAXIMIZED:
      return EVENT_MAXIMIZED;
    case SDL_EVENT_WINDOW_ENTER_FULLSCREEN:
      return EVENT_FULL_SCREEN_ENTERED;
    case SDL_EVENT_WINDOW_LEAVE_FULLSCREEN:
      return EVENT_FULL_SCREEN_LEFT;
    case SDL_EVENT_FINGER_DOWN:
    case SDL_EVENT_FINGER_MOTION:
    case SDL_EVENT_FINGER_UP:
    case SDL_EVENT_FINGER_CANCELED: {
      int32_t kind = finger_event(&event.tfinger, x, y);
      if (kind != EVENT_NONE) return kind;
      break;
    }
    default:
      break;
    }
  }
  return EVENT_NONE;
}

int32_t gt_stick(float *x, float *y) {
  if (!gamepad) return 0;
  *x = (float)SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_LEFTX) / STICK_RANGE;
  *y = (float)SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_LEFTY) / STICK_RANGE;
  return 1;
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

void gt_safe_area(int32_t *top, int32_t *bottom) {
  *top = 0;
  *bottom = 0;
#ifdef SDL_PLATFORM_IOS
  int height = 0;
  SDL_Rect safe;
  SDL_GetWindowSize(window, NULL, &height);
  if (!SDL_GetWindowSafeArea(window, &safe)) return;
  float density = SDL_GetWindowPixelDensity(window);
  *top = (int32_t)SDL_ceilf((float)safe.y * density);
  *bottom = (int32_t)SDL_ceilf((float)(height - safe.y - safe.h) * density);
#endif
}

int32_t gt_is_visible(void) {
  return (SDL_GetWindowFlags(window) & (SDL_WINDOW_MINIMIZED | SDL_WINDOW_HIDDEN | SDL_WINDOW_OCCLUDED)) == 0;
}

int32_t gt_set_full_screen(int32_t full_screen) {
  return SDL_SetWindowFullscreen(window, full_screen != 0);
}

uint64_t gt_position_name(int32_t code, uint8_t *target, size_t size) {
  return text_give(SDL_GetScancodeName((SDL_Scancode)code), target, size);
}

uint64_t gt_key_name(int32_t code, uint8_t *target, size_t size) {
  SDL_Keycode key = SDL_GetKeyFromScancode((SDL_Scancode)code, SDL_KMOD_NONE, false);
  return text_give(SDL_GetKeyName(key), target, size);
}

enum { FAMILY_XBOX, FAMILY_PLAYSTATION, FAMILY_NINTENDO, FAMILY_COUNT };

typedef struct {
  SDL_GamepadButton button;
  const char *names[FAMILY_COUNT];
} Button_Names;

static const Button_Names BUTTON_NAMES[] = {
    {SDL_GAMEPAD_BUTTON_BACK, {"View", "Create", "-"}},
    {SDL_GAMEPAD_BUTTON_START, {"Menu", "Options", "+"}},
    {SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, {"LB", "L1", "L"}},
    {SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, {"RB", "R1", "R"}},
};

static int gamepad_family(SDL_GamepadType type) {
  if (type == SDL_GAMEPAD_TYPE_PS3 || type == SDL_GAMEPAD_TYPE_PS4 || type == SDL_GAMEPAD_TYPE_PS5) return FAMILY_PLAYSTATION;
  if (type == SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO || type == SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_LEFT ||
      type == SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_RIGHT || type == SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR ||
      type == SDL_GAMEPAD_TYPE_GAMECUBE) {
    return FAMILY_NINTENDO;
  }
  return FAMILY_XBOX;
}

static const char *button_name(SDL_GamepadType type, SDL_GamepadButton button) {
  switch (SDL_GetGamepadButtonLabelForType(type, button)) {
  case SDL_GAMEPAD_BUTTON_LABEL_A: return "A";
  case SDL_GAMEPAD_BUTTON_LABEL_B: return "B";
  case SDL_GAMEPAD_BUTTON_LABEL_X: return "X";
  case SDL_GAMEPAD_BUTTON_LABEL_Y: return "Y";
  case SDL_GAMEPAD_BUTTON_LABEL_CROSS: return "\xC3\x97";
  case SDL_GAMEPAD_BUTTON_LABEL_CIRCLE: return "\xE2\x97\x8B";
  case SDL_GAMEPAD_BUTTON_LABEL_SQUARE: return "\xE2\x96\xA1";
  case SDL_GAMEPAD_BUTTON_LABEL_TRIANGLE: return "\xE2\x96\xB3";
  default: break;
  }
  for (size_t index = 0; index < SDL_arraysize(BUTTON_NAMES); index++) {
    if (BUTTON_NAMES[index].button == button) return BUTTON_NAMES[index].names[gamepad_family(type)];
  }
  const char *name = SDL_GetGamepadStringForButton(button);
  return name ? name : "";
}

uint64_t gt_button_name(int32_t type, int32_t code, uint8_t *target, size_t size) {
  SDL_GamepadType used = type >= 0 ? (SDL_GamepadType)type : gamepad ? SDL_GetGamepadType(gamepad) : SDL_GAMEPAD_TYPE_STANDARD;
  return text_give(button_name(used, (SDL_GamepadButton)code), target, size);
}

uint64_t gt_wall_ns(void) {
  SDL_Time now = 0;
  return SDL_GetCurrentTime(&now) && now > 0 ? (uint64_t)now : 0;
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

int32_t gt_test_start(void) {
  return SDL_InitSubSystem(SDL_INIT_EVENTS | SDL_INIT_GAMEPAD);
}

void gt_test_stop(void) {
  if (gamepad) SDL_CloseGamepad(gamepad);
  gamepad = NULL;
  SDL_QuitSubSystem(SDL_INIT_EVENTS | SDL_INIT_GAMEPAD);
}

int32_t gt_test_push(int32_t kind, int32_t code, int32_t system_key) {
  static const Uint32 TYPES[] = {SDL_EVENT_KEY_DOWN, SDL_EVENT_KEY_UP, SDL_EVENT_WINDOW_FOCUS_LOST, SDL_EVENT_WINDOW_FOCUS_GAINED,
                                 SDL_EVENT_QUIT};
  SDL_Event event = {0};
  event.type = TYPES[kind];
  if (kind <= 1) {
    event.key.scancode = (SDL_Scancode)code;
    event.key.down = kind == 0;
    event.key.mod = system_key ? SDL_KMOD_LGUI : SDL_KMOD_NONE;
  }
  return SDL_PushEvent(&event);
}

int32_t gt_test_finger(int32_t kind, int32_t id) {
  static const Uint32 TYPES[] = {SDL_EVENT_FINGER_DOWN, SDL_EVENT_FINGER_MOTION, SDL_EVENT_FINGER_UP, SDL_EVENT_FINGER_CANCELED};
  SDL_Event event = {0};
  event.type = TYPES[kind];
  event.tfinger.fingerID = (SDL_FingerID)id;
  return SDL_PushEvent(&event);
}

int32_t gt_test_type(int32_t family) {
  static const SDL_GamepadType TYPES[] = {SDL_GAMEPAD_TYPE_XBOXONE, SDL_GAMEPAD_TYPE_PS5, SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO,
                                          SDL_GAMEPAD_TYPE_COUNT};
  return (int32_t)TYPES[family];
}

int32_t gt_test_button(int32_t button) {
  static const SDL_GamepadButton BUTTONS[] = {SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_START, SDL_GAMEPAD_BUTTON_COUNT};
  return (int32_t)BUTTONS[button];
}

uint32_t gt_test_gamepad_attach(void) {
  SDL_VirtualJoystickDesc desc;
  SDL_INIT_INTERFACE(&desc);
  desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
  desc.naxes = 6;
  desc.nbuttons = 15;
  return SDL_AttachVirtualJoystick(&desc);
}

int32_t gt_test_gamepad_detach(uint32_t id) {
  return SDL_DetachVirtualJoystick(id);
}

int32_t gt_test_has_gamepad(void) {
  return gamepad != NULL;
}
