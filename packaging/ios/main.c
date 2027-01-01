#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <stdio.h>
#include <unistd.h>

#include "game.h"

enum { TRAP_EXIT_CODE = 101 };

int main(int argc, char *argv[]) {
  char lines[4096] = "";
  for (int index = 1; index < argc; index++) {
    SDL_strlcat(lines, argv[index], sizeof lines);
    SDL_strlcat(lines, "\n", sizeof lines);
  }
  int result = game_main((const uint8_t *)lines, SDL_strlen(lines));
  if (blood_last_trap_code() != 0) {
    fprintf(stderr, "blood trap: %s\n", blood_last_trap_msg());
    _exit(TRAP_EXIT_CODE);
  }
  return result;
}
