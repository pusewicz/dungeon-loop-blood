# Blood Game Template

A small base for one game in [Blood](https://github.com/anomalyco/blood) on SDL3. It has a window, pixel art with shaders, sound, a menu, settings, saves, two
languages, replays, hot reload, crash reports, packages, a bot and tests. The example is a square that moves in an empty room and beeps.

It is the Blood version of the [C Game Template](https://github.com/pusewicz/c-game-template), with the same parts and the same Rake tasks where
Blood permits them. "Different from the C template" below lists what is not the same.

Blood is pre-alpha, and has no promise that the next release compiles this code. `workspace.blood` pins release 0.0.28.

## Tools

- Blood: `curl -fsSL https://blood-lang.org/install.sh | sh`. The compiler downloads the pinned release itself. It runs on macOS 15 or later on ARM,
  and on Linux (x86-64 and ARM). Windows is experimental in Blood, and this template was not tried there.
- Clang, Ninja, CMake and Ruby 3.3 or later with Rake. macOS: `brew install llvm ninja cmake`. They build SDL, miniaudio and the C files that call them.
- On Linux, a Vulkan driver. Without a graphics card: `mesa-vulkan-drivers`. For `rake test:asan` and `test:tsan`: `libclang-rt-dev`.
- `ffmpeg` for `rake record`. `bundle install` for `rake lint:ruby`. Docker for `rake build:linux` and `smoke:linux`.
- Rake is the only interface. It calls `blood`.

## Start a new game

1. Clone this repository, and keep it as the remote `template`:

   ```
   git clone -o template https://github.com/pusewicz/blood-game-template.git my-game
   cd my-game
   git remote add origin <address of the new, empty repository>
   ```

2. Run `rake setup`. It checks the compiler, installs the pinned SDL, miniaudio and `slangc` in `.tools`, and sets `core.hooksPath` of this repository to `.githooks`.
   Before each commit, the hook checks format, names, layers and types of the staged files.
3. Answer the questions below, and write a new `README.md`.
4. Run `rake game:check` until it finds nothing. In Claude Code, a hook runs it at the start of each session, and Claude offers to do the missing steps.
5. Run `rake game:todo`. It lists each part to replace, with file and line. Remove the `GAME:` comment when a part is done.
6. At the end, run `rake reference:update`, and look at the pictures in `references`.
7. Run `rake`, commit, and push: `git push -u origin main`

Do not use the GitHub button "Use this template". It drops the common history, and then updates cannot merge.

### Questions before you start

- Which systems?
- How long is one run, and why does a player start a second one?
- What must be deterministic, and on one computer or on all?
- What is the one special thing?
- What can be cut?

## Play

| | Keyboard | Gamepad |
|---|---|---|
| Move | WASD or arrow keys | left stick or D-pad |
| Beep, select in the menu | Space or Enter | bottom button |
| Menu | Escape | Start |

The menu changes the volumes, full screen, the language, and the keys and buttons.

## Structure

Each folder with a `package.blood` is one Blood package. A package can use only the packages in its `deps`, and only the parts of the system in
its `caps`. The compiler refuses all other uses, so the layers need no extra tool.

| Folder | Content |
|---|---|
| `game.rb` | name, window title, bundle id, version, reference scenes and speed limits |
| `src/shared` | the types between all parts: vectors, input, settings, picture, frame, sounds |
| `src/game` | rules, state, save, bot and random numbers. A fixed step of 1/60 s and a seed. The same input gives the same game |
| `src/view` | turns the state into sprites, sounds and loops. It also has the menu, the font and the texts |
| `src/passes` | the drawing passes of the game, and their Slang shaders in `src/passes/shaders`. The example has one pass that draws sprites |
| `src/module` | game and view behind the service `shared.Api`. The release program has them inside, the dev program loads them as a library |
| `src/engine/audio` | the service `Audio`: sounds, loops, groups and volumes. It has no miniaudio |
| `src/engine/renderer` | the service `Gpu`: textures, buffers, pipelines and passes. It has no SDL |
| `src/engine/codec` | PNG and WAV, to check the assets and to write pictures and sound |
| `src/engine/platform` | the service `Platform` for window, input and crash reports, and the keys and buttons. It has no SDL |
| `src/engine/sdl` | the layers of these services, and the only C files: SDL_GPU, miniaudio, the crash handler and the loader for hot reload |
| `src/host` | the main loop, options, settings file, save file, log, replays and the recorder |
| `src/app` | the game program: `host` with the SDL layers. `src/app/hot` is the same program for hot reload |
| `src/tools` | a program without SDL for bot games, speed and save samples |
| `doctor` | small faults that the checks must find. `rake doctor` proves it |
| `packaging` | the files for the macOS app, the Linux package and the Windows program |
| `assets` | atlas with the font, sound and icon. `rake assets:draw` makes them with `assets/draw.rb` |
| `references` | pictures and hashes of the bot games. `rake reference:check` compares them |
| `rakelib` | the Rake tasks |
| `.claude`, `.githooks` | skills and a setup hook for Claude Code, and the commit hook |

A usual game changes only `game.rb`, `README.md`, `references`, `assets`, `src/game`, `src/view`, `src/passes` and `src/shared/picture.blood`.
`rake -T` lists all tasks.

## Checks

- `rake`: lint, tests and the dev build.
- `rake check`: all checks before a release: doctor, lint, tests with the address and the thread sanitizer and at full speed, bot games, references.
- `rake fuzz`: change files of replays, saves, settings, pictures and sounds, and look for one that stops the game.
- `rake playtest SEEDS=500`, `rake reference:check`, `rake speed`, `rake smoke`, `rake smoke:crash`.
- CI (`.github/workflows/ci.yml`) runs the checks on macOS and Linux, and tries Windows. It was written without a run: correct it at its first failure.

## Hot reload

`rake run` starts the dev program and watches `src/shared`, `src/game`, `src/view`, `src/module` and the assets. After a change it builds the
library of game and view again, and the running game loads it. The states stay if their types did not change. If a type of the game state
changed, the game starts again with the same seed. If a type in `src/shared` changed, the program refuses the library: start it again.

## Crash reports

A trap of Blood, a failed `assert` and a fault in C code write `crash.txt` in the folder of the player: the message, the commit, the system, the
graphics card and the stack as offsets. The next start keeps it as `crash.1.txt` and tells it in the log. `REPORT=<file> rake crash` shows the
procedures, from the copy of the release program with names in `build`.

## Packages

- `rake app`, `rake package:macos`: the macOS app with a local signature. `rake app:release` signs with `SIGN_IDENTITY`, notarizes with
  `NOTARY_PROFILE` and packs.
- `rake package:linux`: builds in the Steam Linux Runtime 4.0 with Docker. `NATIVE=1` builds on this Linux system.
- `rake package:windows`: only on Windows, in the x64 Native Tools prompt of Visual Studio.
- Each package task stops if a file has the home folder, the project folder or the user name of this computer.
- Blood builds for processors with AVX2 on x86-64. `BLOOD_CPU=generic rake package:linux` builds for older ones.

## Files of the player

The folder is `~/Library/Application Support/<id>` on macOS, `~/.local/share/<id>` on Linux and `%APPDATA%\<id>` on Windows.

- `settings.txt`: a wrong value gets its default.
- `save.dat`: `save.dat.backup` is the last good file before it.
- `log.txt` and three older logs.
- `crash.txt` and three older reports.
- `replay-*.dat`: the last five sessions, with the seed, the save and the actions. `rake replay FILE=<file>` plays one again.

Nothing goes over the network.

## Update from the template

```
rake template:check
rake template:update
```

`template:update` needs a clean tree. It fetches the template, merges `template/main` and runs the tests. It always keeps your version of the
paths in `GAME_OWNED_PATHS` in `rakelib/template.rake`. If you and the template changed the same other file, it stops and lists the file.

`rake skills:update` copies the Blood skill of the pinned release again. Run it after you change `toolchain` in `workspace.blood`.

## Different from the C template

- The rules, the view and the host are Blood. C is only in `src/engine/sdl`: the calls of SDL_GPU, miniaudio, the crash handler and the loader.
- The layers are Blood packages. The compiler enforces them with `deps` and `caps`, so there is no check of includes and globals.
- Blood cannot put a file into a program. Rake writes the atlas, the sounds and the compiled shaders as Blood sources (`embedded.blood`).
- Hot reload keeps the states in `std.hot` of Blood. There is no hash of the layout: Blood refuses a state whose type changed.
- A video is made from PNG files that Rake gives to ffmpeg, not through a pipe.
- A crash report takes the stack of a trap from the lines that Blood prints. On macOS the stack of a fault comes from `backtrace`, not libunwind.
- Windows builds only on Windows, with Visual Studio. Blood has no MinGW target, so there is no cross-build and no test in Wine.
  The Windows program has the manifest, but no icon and no version resource, and it opens a console window.
- Blood has no formatter, so there is no `rake fmt` for Blood. `rake fmt:ruby` corrects the Ruby files.
- Not ported: the tests with other compilers and with `-O0`, the memory sanitizer, `rake leaks` (the address sanitizer finds leaks), clang-tidy and
  the safety rules for C. Blood checks bounds, overflow and ownership itself.
- The layout test checks that each sprite is in the picture and in the atlas. It does not check that no text covers another text.

## Not tested

This template was made and tested on Linux x86-64 without a display, with the software Vulkan driver of Mesa.

- macOS: nothing was built or run there. This includes Metal, the shaders as MSL, the app, the signature and the crash reports.
- Windows: nothing was compiled there. The C files pass a check against the Windows headers of MinGW, and no more.
- Docker: `build:linux` and `smoke:linux` were not run. `NATIVE=1 rake package:linux` was.
- A real window, a real graphics card, a real sound device, a keyboard and a gamepad. The window ran only with the offscreen driver of SDL.
- The CI workflow.
- Equal pictures on another graphics card or driver. The pictures in `references` come from the software driver, so `rake reference:check`
  will find other pictures on a Mac. Look at them, and then run `rake reference:update` there. `rake reference:results` compares only sound and states.
- Equal sounds and states on another processor.

## License

The template has the zlib license, in `LICENSE`. You can use it for commercial and closed games, and a released game does not
need to name it. Keep `LICENSE` in the source of your game: it covers the parts that come from the template, not your own work.

The font `assets/fonts/monogram-extended.ttf` is [monogram](https://datagoblin.itch.io/monogram) 1.1.0 by datagoblin (Vinicius Menezio). It is
CC0: you can use it for all purposes, and you need not name it.

`.claude/skills/blood` is a copy from the Blood repository, with the MIT license of Anomaly in `.claude/skills/blood/LICENSE`. `SOURCE` in that
folder names the release and the commit.

The repository does not contain SDL (zlib), miniaudio (public domain or MIT No Attribution), Slang (Apache 2.0 with LLVM exceptions) or the Blood
compiler and its packages (MIT). `rake setup` and `blood` download them. SDL and miniaudio are in the released program, and Slang is not.
