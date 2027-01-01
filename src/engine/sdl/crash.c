#ifdef __linux__
#define _GNU_SOURCE
#endif

#include <SDL3/SDL.h>
#include <stdint.h>
#include <stdlib.h>

#if defined(__SANITIZE_ADDRESS__) || defined(__SANITIZE_THREAD__)
#define WITH_SANITIZER
#elif defined(__has_feature)
#if __has_feature(address_sanitizer) || __has_feature(thread_sanitizer)
#define WITH_SANITIZER
#endif
#endif

enum {
  CRASH_TEST_EXIT_CODE = 86,
  TRAP_EXIT_CODE = 101,
  FACT_LIMIT = 12,
  FACT_NAME_SIZE = 24,
  FACT_VALUE_SIZE = 240,
  PATH_SIZE = 1024,
  REPORT_SIZE = 16 * 1024,
  STACK_DEPTH = 48,
  STACK_BLOCK = 4096,
  TAIL_SIZE = 2048,
  SIGNAL_STACK_SIZE = 256 * 1024,
  TEST_MEMORY = 1,
  TEST_STACK = 2,
};

typedef struct {
  char name[FACT_NAME_SIZE];
  char value[FACT_VALUE_SIZE];
} Fact;

static char report_path[PATH_SIZE];
static int fact_count;
static Fact facts[FACT_LIMIT];
static char report[REPORT_SIZE];
static size_t report_size;
static SDL_AtomicInt written;
static bool exit_after_report;
static char tail[TAIL_SIZE];
static size_t tail_size;

static void add_line(const char *format, ...) {
  va_list arguments;
  va_start(arguments, format);
  size_t left = REPORT_SIZE - report_size;
  int length = SDL_vsnprintf(&report[report_size], left, format, arguments);
  va_end(arguments);
  if (length > 0) {
    size_t added = (size_t)length;
    report_size += added < left ? added : left - 1;
  }
}

static const char *base_name(const char *path) {
  size_t start = 0;
  for (size_t index = 0; path[index] != '\0'; index++) {
    if (path[index] == '/' || path[index] == '\\') start = index + 1;
  }
  return &path[start];
}

static void tail_add(const char *text, size_t size) {
  if (size >= TAIL_SIZE) {
    text += size - (TAIL_SIZE - 1);
    size = TAIL_SIZE - 1;
  }
  if (tail_size + size >= TAIL_SIZE) {
    size_t dropped = tail_size + size - (TAIL_SIZE - 1);
    SDL_memmove(tail, &tail[dropped], tail_size - dropped);
    tail_size -= dropped;
  }
  SDL_memcpy(&tail[tail_size], text, size);
  tail_size += size;
  tail[tail_size] = '\0';
}

static const char *trap_message(void) {
  const char *found = NULL;
  for (const char *at = tail; (at = SDL_strstr(at, "blood trap: ")) != NULL; at += 1) found = at;
  if (found == NULL) return "Blood trap";
  static char line[512];
  size_t length = 0;
  while (found[length] != '\0' && found[length] != '\n' && length < sizeof line - 1) length += 1;
  SDL_memcpy(line, found, length);
  line[length] = '\0';
  return line;
}

#ifdef _WIN32

#include <fcntl.h>
#include <io.h>
#include <windows.h>

enum {
  RESERVED_STACK_SIZE = 128 * 1024,
  WIDE_PATH_SIZE = 4096,
  MODULE_SIZE = 1024,
};

static HANDLE real_stderr = INVALID_HANDLE_VALUE;
static HANDLE captured = INVALID_HANDLE_VALUE;
static CRITICAL_SECTION tail_lock;
static void crash_write(const char *message, bool trapped, uintptr_t fault);

static bool trap_is_complete(void) {
  const char *found = NULL;
  for (const char *at = tail; (at = SDL_strstr(at, "blood trap: ")) != NULL; at += 1) found = at;
  if (found == NULL) return false;
  const char *stack = SDL_strstr(found, "backtrace:");
  return stack != NULL && SDL_strstr(stack, "\n\n") != NULL;
}

static DWORD WINAPI read_captured(void *unused) {
  (void)unused;
  char text[1024];
  DWORD size = 0;
  while (ReadFile(captured, text, sizeof text, &size, NULL) && size > 0) {
    EnterCriticalSection(&tail_lock);
    tail_add(text, size);
    bool trapped = trap_is_complete();
    LeaveCriticalSection(&tail_lock);
    DWORD shown = 0;
    WriteFile(real_stderr, text, size, &shown, NULL);
    if (trapped) {
      crash_write(trap_message(), true, 0);
      if (exit_after_report) TerminateProcess(GetCurrentProcess(), CRASH_TEST_EXIT_CODE);
    }
  }
  return 0;
}

static void capture_start(void) {
  HANDLE read_end;
  HANDLE write_end;
  if (captured != INVALID_HANDLE_VALUE || !CreatePipe(&read_end, &write_end, NULL, 0)) return;
  InitializeCriticalSection(&tail_lock);
  real_stderr = GetStdHandle(STD_ERROR_HANDLE);
  int descriptor = _open_osfhandle((intptr_t)write_end, _O_BINARY);
  if (descriptor < 0 || _dup2(descriptor, 2) != 0) {
    CloseHandle(read_end);
    CloseHandle(write_end);
    return;
  }
  SetStdHandle(STD_ERROR_HANDLE, (HANDLE)_get_osfhandle(2));
  captured = read_end;
  HANDLE thread = CreateThread(NULL, 0, read_captured, NULL, 0, NULL);
  if (thread != NULL) CloseHandle(thread);
}

void gc_pump(void) {}

static int capture_stack(int limit, uintptr_t frames[]) {
  void *addresses[STACK_DEPTH];
  int count = CaptureStackBackTrace(0, (DWORD)(limit < STACK_DEPTH ? limit : STACK_DEPTH), addresses, NULL);
  for (int index = 0; index < count; index++) frames[index] = (uintptr_t)addresses[index];
  return count;
}

static void address_owner(uintptr_t address, const char **module, uintptr_t *base, const char **procedure) {
  static char name[MODULE_SIZE];
  *module = "unknown";
  *base = 0;
  *procedure = "";
  MEMORY_BASIC_INFORMATION memory;
  if (VirtualQuery((const void *)address, &memory, sizeof memory) == 0) return;
  WCHAR wide[MODULE_SIZE / 4];
  DWORD length = GetModuleFileNameW((HMODULE)memory.AllocationBase, wide, (DWORD)SDL_arraysize(wide));
  int bytes = WideCharToMultiByte(CP_UTF8, 0, wide, (int)length, name, MODULE_SIZE - 1, NULL, NULL);
  name[bytes] = '\0';
  *module = name;
  *base = (uintptr_t)memory.AllocationBase;
}

static void write_report(void) {
  WCHAR wide[WIDE_PATH_SIZE];
  if (MultiByteToWideChar(CP_UTF8, 0, report_path, -1, wide, WIDE_PATH_SIZE) == 0) return;
  HANDLE file = CreateFileW(wide, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  if (file == INVALID_HANDLE_VALUE) return;
  DWORD size = 0;
  WriteFile(file, report, (DWORD)report_size, &size, NULL);
  CloseHandle(file);
}

static LONG WINAPI handle_exception(EXCEPTION_POINTERS *exception) {
  const EXCEPTION_RECORD *record = exception->ExceptionRecord;
  char message[128];
  SDL_snprintf(message, sizeof message, "Exception 0x%lX at address 0x%" SDL_PRIx64, record->ExceptionCode,
               (uint64_t)(uintptr_t)record->ExceptionAddress);
  crash_write(message, false, 0);
  if (exit_after_report) TerminateProcess(GetCurrentProcess(), CRASH_TEST_EXIT_CODE);
  return EXCEPTION_CONTINUE_SEARCH;
}

static void install_handlers(void) {
  ULONG size = RESERVED_STACK_SIZE;
  SetThreadStackGuarantee(&size);
  SetUnhandledExceptionFilter(handle_exception);
}

#else

#include <dlfcn.h>
#include <execinfo.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/ucontext.h>
#endif

static int real_stderr = -1;
static int captured = -1;
static char signal_stack[SIGNAL_STACK_SIZE];
static const int SIGNALS[] = {SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT, SIGTRAP};

static void capture_start(void) {
  int ends[2];
  if (captured >= 0 || pipe(ends) != 0) return;
  real_stderr = dup(STDERR_FILENO);
  if (real_stderr < 0 || dup2(ends[1], STDERR_FILENO) < 0) {
    close(ends[0]);
    close(ends[1]);
    return;
  }
  close(ends[1]);
  fcntl(ends[0], F_SETFL, fcntl(ends[0], F_GETFL) | O_NONBLOCK);
  fcntl(STDERR_FILENO, F_SETFL, fcntl(STDERR_FILENO, F_GETFL) | O_NONBLOCK);
  fcntl(ends[0], F_SETFD, FD_CLOEXEC);
  fcntl(real_stderr, F_SETFD, FD_CLOEXEC);
  captured = ends[0];
}

void gc_pump(void) {
  if (captured < 0) return;
  char text[1024];
  ssize_t size;
  while ((size = read(captured, text, sizeof text)) > 0) {
    tail_add(text, (size_t)size);
    ssize_t shown = write(real_stderr, text, (size_t)size);
    (void)shown;
  }
}

static int capture_stack(int limit, uintptr_t frames[]) {
  void *addresses[STACK_DEPTH];
  int count = backtrace(addresses, limit < STACK_DEPTH ? limit : STACK_DEPTH);
  for (int index = 0; index < count; index++) frames[index] = (uintptr_t)addresses[index];
  return count;
}

static void address_owner(uintptr_t address, const char **module, uintptr_t *base, const char **procedure) {
  Dl_info info;
  *module = "unknown";
  *base = 0;
  *procedure = "";
  if (dladdr((const void *)address, &info) == 0 || info.dli_fname == NULL) return;
  *module = info.dli_fname;
  *base = (uintptr_t)info.dli_fbase;
  if (info.dli_sname != NULL) *procedure = info.dli_sname;
}

static void write_report(void) {
  int file = open(report_path, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR);
  if (file < 0) return;
  ssize_t size = write(file, report, report_size);
  (void)size;
  close(file);
}

static uintptr_t fault_address(void *context) {
#if defined(__APPLE__) && defined(__aarch64__)
  const ucontext_t *state = context;
  return (uintptr_t)__darwin_arm_thread_state64_get_pc(state->uc_mcontext->__ss);
#else
  (void)context;
  return 0;
#endif
}

static void leave(int code) {
  _Exit(code);
}

#endif

static int trap_stack(int limit, uintptr_t frames[]) {
  const char *at = NULL;
  for (const char *next = tail; (next = SDL_strstr(next, "blood trap: ")) != NULL; next += 1) at = next;
  int count = 0;
  if (at != NULL) at = SDL_strstr(at, "backtrace:");
  while (at != NULL && count < limit && (at = SDL_strstr(at, "0x")) != NULL) {
    char *end = NULL;
    frames[count] = (uintptr_t)SDL_strtoull(at, &end, 16) + 1;
    count += 1;
    at = end;
  }
  return count;
}

static void crash_write(const char *message, bool trapped, uintptr_t fault) {
  if (report_path[0] == '\0' || SDL_SetAtomicInt(&written, 1) != 0) return;
  uintptr_t frames[STACK_DEPTH];
  int count = trapped ? trap_stack(STACK_DEPTH, frames) : 0;
  if (count == 0) {
    if (fault != 0) frames[count++] = fault + 1;
    count += capture_stack(STACK_DEPTH - count, &frames[count]);
  }
  add_line("%s\n\n", message);
  for (int index = 0; index < fact_count; index++) add_line("%s: %s\n", facts[index].name, facts[index].value);
  add_line("\n");
  for (int depth = 0; depth < count; depth++) {
    uintptr_t address = frames[depth] == 0 ? 0 : frames[depth] - 1;
    const char *module;
    const char *procedure;
    uintptr_t base;
    address_owner(address, &module, &base, &procedure);
    add_line("%s+0x%" SDL_PRIx64 " %s\n", base_name(module), (uint64_t)(address - base), procedure);
  }
  write_report();
}

#ifndef _WIN32

static const char *signal_name(int number) {
  switch (number) {
  case SIGSEGV:
    return "SIGSEGV";
  case SIGBUS:
    return "SIGBUS";
  case SIGILL:
    return "SIGILL";
  case SIGFPE:
    return "SIGFPE";
  case SIGABRT:
    return "SIGABRT";
  case SIGTRAP:
    return "SIGTRAP";
  default:
    return "unknown";
  }
}

static void handle_signal(int number, siginfo_t *info, void *context) {
  signal(number, SIG_DFL);
  char message[128];
  SDL_snprintf(message, sizeof message, "Signal %s at address 0x%" SDL_PRIx64, signal_name(number),
               (uint64_t)(uintptr_t)info->si_addr);
  gc_pump();
  crash_write(message, false, fault_address(context));
  if (exit_after_report) leave(CRASH_TEST_EXIT_CODE);
}

static void install_handlers(void) {
  const stack_t stack = {.ss_sp = signal_stack, .ss_size = SIGNAL_STACK_SIZE};
  sigaltstack(&stack, NULL);
  struct sigaction action = {.sa_flags = SA_SIGINFO | SA_ONSTACK};
  action.sa_sigaction = handle_signal;
  for (size_t index = 0; index < SDL_arraysize(SIGNALS); index++) sigaction(SIGNALS[index], &action, NULL);
}

void _exit(int code) {
  gc_pump();
  if (code == TRAP_EXIT_CODE) {
    crash_write(trap_message(), true, 0);
    if (exit_after_report && report_path[0] != '\0') leave(CRASH_TEST_EXIT_CODE);
  }
  leave(code);
  for (;;) {
  }
}

#endif

static void text_copy(char *target, size_t target_size, const uint8_t *text, size_t size) {
  if (size >= target_size) size = target_size - 1;
  if (size > 0) SDL_memcpy(target, text, size);
  target[size] = '\0';
}

void gc_install(const uint8_t *directory, size_t size) {
  char folder[PATH_SIZE - 16];
  text_copy(folder, sizeof folder, directory, size);
  SDL_snprintf(report_path, sizeof report_path, "%s/crash.txt", folder);
  uintptr_t frames[4];
  (void)capture_stack(4, frames);
  capture_start();
  atexit(gc_pump);
#ifndef WITH_SANITIZER
  install_handlers();
#endif
}

void gc_set_fact(const uint8_t *name, size_t name_size, const uint8_t *value, size_t value_size) {
  char wanted[FACT_NAME_SIZE];
  text_copy(wanted, sizeof wanted, name, name_size);
  Fact *fact = NULL;
  for (int index = 0; index < fact_count; index++) {
    if (SDL_strcmp(facts[index].name, wanted) == 0) fact = &facts[index];
  }
  if (fact == NULL) {
    if (fact_count >= FACT_LIMIT) return;
    fact = &facts[fact_count];
    SDL_memcpy(fact->name, wanted, sizeof wanted);
  }
  text_copy(fact->value, sizeof fact->value, value, value_size);
  if (fact == &facts[fact_count]) fact_count += 1;
}

uint64_t gc_system(uint8_t *target, size_t size) {
#if defined(__aarch64__) || defined(_M_ARM64)
  const char *processor = "arm64";
#else
  const char *processor = "x86_64";
#endif
  char name[64];
  SDL_snprintf(name, sizeof name, "%s %s", SDL_GetPlatform(), processor);
  size_t length = SDL_strlen(name);
  if (length > size) length = size;
  SDL_memcpy(target, name, length);
  return length;
}

void gc_exit_after_report(int32_t wanted) {
  exit_after_report = wanted != 0;
}

#if defined(__clang__) || defined(__GNUC__)
__attribute__((noinline))
#endif
static int use_stack(int depth, int limit) {
  volatile int memory[STACK_BLOCK] = {0};
  memory[depth % STACK_BLOCK] = depth;
  if (depth == limit) return depth;
  return use_stack(depth + 1, limit) ^ memory[(depth * 7LL) % STACK_BLOCK];
}

int32_t gc_test(int32_t kind) {
  volatile int limit = -1;
  if (kind == TEST_MEMORY) *(volatile int *)(uintptr_t)((size_t)fact_count * sizeof(int) & 0xfff) = 1;
  if (kind == TEST_STACK) limit = use_stack(0, limit);
  return limit;
}

int32_t gc_test_fact_count(void) {
  return fact_count;
}

uint64_t gc_test_fact(int32_t index, uint8_t *target, size_t size) {
  if (index < 0 || index >= fact_count) return 0;
  char line[FACT_NAME_SIZE + sizeof facts[0].value + 4];
  SDL_snprintf(line, sizeof line, "%s: %s", facts[index].name, facts[index].value);
  size_t length = SDL_strlen(line);
  if (length > size) length = size;
  SDL_memcpy(target, line, length);
  return length;
}

int32_t gc_test_exits_after_report(void) {
  return exit_after_report;
}
