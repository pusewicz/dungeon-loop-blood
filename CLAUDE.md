# Blood Game Template

A base for one game in Blood on SDL3. `README.md` tells how to start a game, how to update from the template, and what is different from the C template.

## Rules

- A game can change each file: the engine, the host, the build, the checks, the CI and this file. Do not refuse or avoid a change because of its folder.
- The rules below describe the design of now. If the owner wants a different design, change the code, its check and the rule here together.
- Do all work through Rake. `rake -T` lists the tasks. Add a task when a command is necessary more than once.
- Before you write Blood, read the skill `blood` in `.claude/skills/blood`. Blood is new and changes with each release: do not write it from memory.
  `blood map --sig 'std.*<word>*'` finds a procedure of the standard library, and `blood show --docs <name>` explains one.
- Do not write comments in code. The owner writes them by hand: do not remove or change those. If a change makes one wrong, put `// TODO-UPDATE-COMMENT: <reason>` and `// ---` above it.
- `GAME:` marks a part that a new game replaces. `rake game:todo` lists them. The person removes a mark when the part is done.
- Use two spaces in all files, never tabs. Blood has no formatter yet, and `rake lint:format` checks only tabs, spaces at the end and odd indents.
- Write imperative, procedural Blood: structs, enums and plain procedures. Use a service only for a thing outside the program, as `Platform` is.
- Types and enum values are `UpperCamel`, procedures and variables `snake_case`, constants `UPPER_CASE`.
- Use `match` for each table of an enum, without `_`. Then a missing entry stops the build.
- `assert` stops also in release builds. Use it for each rule that must be true.
- Do not turn off a lint in `blood-lint.json` to make a check pass. Ask the owner.
- Use SDL3 only, and only in `src/engine/sdl`. Do not add SDL_mixer, SDL_ttf or SDL_image.
- `build/`, `.tools/`, `src/engine/sdl/vendor/` and `src/host/commit.blood` are generated, so an edit there is lost. `rake info` writes `src/host/info.blood` from `game.rb`: change `game.rb`.
- `.claude/skills/blood` is a copy. Do not edit it: `rake skills:update` replaces it.
- `rake template:update` keeps the version of the game for the paths in `GAME_OWNED_PATHS` in `rakelib/template.rake`. It merges all other files, and a file that
  both changed can conflict. This is no reason against a change. If the game replaces a file fully, add its path to that list.
- Change the state of an actor in one procedure, which also clears the timers of the old state.
- Each fact has one owner. If two numbers must fit, calculate one from the other, or test it.
- Saved enum values have fixed numbers, and saved fields have fixed sizes. Write and read them with the `_le` procedures, never as the bytes of a struct.
- When the owner asks for commits, make one for each working step.

## Commands

- `rake setup`: check the compiler, build the pinned static SDL, and use the commit hook. Do this first.
- `rake`: lint, test and build.
- `rake run`: build with `--dev` and run. `rake run:release`: full speed. `ARGS="-seed:7 -mute"` gives options.
- `rake shot SEED=7 AT=4`: save a picture without a window. The same seed and time give the same bytes. It also saves `sound.wav`, from the start to that time.
- `rake record SEED=7 SECONDS=10`: save a video with sound. Without ffmpeg it fails, but the pictures and `sound.wav` are complete.
- `rake playtest SEEDS=500`: the bot must finish each seed, and `is_valid` must accept each state. It prints a hash of the last states.
- `rake reference:check`: compare pictures, sound and states with `references`. Only a person decides about `reference:update`.
- `rake speed`: measure the rules and the building of the frame. It warns above the limits in `game.rb`.
- `rake smoke`: present frames in a window while the bot plays. It needs a display.
- `rake smoke:crash`: crash in three ways and check that each report names its place. A trap ends with code 101.
- `rake replay FILE=...`: play a session of a player again. `replay:record` does it without a window.
- `rake save:sample`, `rake save:check`: see "Save and settings".
- The binary takes `-help`. `-data:<folder>` uses other files for settings, save and logs. `-paused` starts in the menu. `-assets:<folder>` reads other assets.
- `shot`, `record`, `playtest`, `reference:*`, `speed` and `save:*` use `build/<platform>/tools`, which has no SDL. They work before `rake setup`.

## Skills

- `blood`: the language, its errors, its traps and its packages. It is a copy from the Blood repository for the pinned release.
- `verify-change`: prove a change. `add-content`: add a sprite, sound, action, text, pass or setting. `release`: make a release.

## Build

- `workspace.blood` lists the packages and pins the Blood release. Each folder with a `package.blood` is a package.
- `blood` keeps its results in a store outside the repository, so a second build is fast. `build/` has only the programs.
- `src/app` is the game. `src/tools` is the program for pictures and checks. Both use `src/host`.
- To use a newer Blood: change `toolchain`, run `blood rewrite --to <version>`, then `rake` and `rake skills:update`. Read the release notes first.

## Layers

- `shared` uses no package. `game` uses `shared`. `view` uses `shared` and `game`. `module` uses these three. `passes` uses `shared`.
- `engine/audio`, `engine/codec` and `engine/platform` use only `shared`. `engine/codec` also uses the package `image` of Blood.
- These packages have `caps: []`: no files, no clock, no network. The compiler refuses a use of the system there, and a package that is not in `deps`.
  `rake lint:layers` checks that nobody widened `deps` or `caps`. `LAYER_DEPS` in `rakelib/lint.rake` has the permitted lists.
- Time and seeds come from the host.
- A Blood package has no changing globals. Put each value in a state.
- The host knows only `module.Module`, whose fields are private. It never reads the game state.
- Random numbers of the rules come from `game.Random`.
- The rules use `f32` with `+`, `-`, `*`, `/` and `sqrt` only. For `sin`, `cos` or `pow` in the rules, first prove that two processors give the same bits.
- Blood links the C sources and libraries of each package that a program uses, also when no procedure is called. So only `src/app` may use `src/engine/sdl`.
  If `host` or `tools` used it, each test would need SDL.

## Window and SDL

- `Platform` in `src/engine/platform/platform.blood` is all that the host knows of the system. `host.run` needs it, and gets the layer from its caller.
- `src/engine/sdl/sdl.blood` is the layer `Live`. It calls `shim.c` through the `extern service Shim`. Each procedure of the shim starts with `gt_`.
- The shim gives texts back in a buffer of the caller, and sizes as `i32`. Do not give it a Blood struct.
- The numbers of the events are in `shim.c` (the `enum`) and in `event_kind` in `sdl.blood`. Change both together.
- `rake setup` copies the SDL headers and `libSDL3.a` to `src/engine/sdl/vendor`, because a Blood package links only files in its own folder.
- A test uses its own layer of `Platform`: see `TestWindow` in `src/host/app_tests.blood`.
- While the bot plays or a replay runs, lost focus does not open the menu.

## Renderer

- The view only fills `Picture`. `Passes.draw` in `src/passes` draws it into `Passes.canvas`, an RGBA picture in memory. The host gives the canvas to `Platform.present`.
- `picture_layout` in `src/shared/picture.blood` gives the size of the picture. The rules use `CANVAS_SMALLEST`, never the size of the window.
- The colors are not linear. Blending is done on the values of the picture files.
- `src/view/layout_tests.blood` checks menu pages and a bot game in all languages: each sprite is in the picture and in the atlas.

## Font

- The font is `assets/fonts/monogram-extended.ttf`. `rake assets:draw` draws its letters in `assets/atlas.png` with `assets/truetype.rb`. The game reads only the atlas.
- `LETTERS` in `assets/draw.rb` and the ranges in `src/view/font.blood` must name the same letters in the same order. A test finds a letter of a text that the font lacks.

## Replay

- A session writes `replay-*.dat` in the folder of the player: seed, loaded save, inputs and a state hash each second. The last five stay.
- All that the rules use must come from the seed, the save and `Input`. If the rules need more at the start, add it to `SessionHeader` and increase `SESSION_FORMAT`.
- Make a commit before a test session: a replay from a changed tree has `+changes` in its commit, and cannot name its rules.
- A replay that ends with other states gives exit code 2, and the log names the first different tick.

## Save and settings

- Before the first release, change `Save` in `src/game/save.blood` as you like, and then run `rake save:sample`. Before each release, `rake save:sample` keeps a sample in `src/game/saves`.
- To change `Save` after a release: copy the old type to `Save<n>`, increase `SAVE_VERSION`, add its size to `SAVE_SIZES`, and a case with an upgrade to `save_read`.
  Keep all old cases.
- `rake test` loads all samples. It fails if `Save` changed after its sample, or if a version has no sample.
- The host writes when `Status.save_revision` changes. The old good file becomes the backup. A save from a newer version is never replaced.
- The view changes the settings, and the host applies and stores them.

## Pause

- Lost focus, a minimized window, a removed gamepad and a sleep of the computer set `ViewInput.interrupted`. The view opens the menu.
- While `Frame.paused` is true, the game gets no ticks, and effects and music stop. The interface group continues.

## Audio

- `src/engine/audio` is the mixer. The main loop asks it for samples and gives them to SDL, about 50 ms ahead. There is no audio thread.
- The mixer must not allocate while it plays. A test counts the allocations.
- The recorder calls the same `Mixer.render`, so `sound.wav` is what a player hears.

## Traps

- `move` and `fail` are words of the language. A field or a procedure cannot have these names.
- `let` is always changeable. A parameter is a borrow: write `mut` or `move` at the parameter and at the call, or `.clone()`.
- There is no `as`. Change a number with `.to_u64()`, `.to_f32()` and so on. Integer `+`, `-` and `*` trap on overflow, also in release builds.
- A test and a procedure cannot have the same name. A test that uses files needs `provide { std.sys.MemFs }`.
- `blood test` runs only the tests that a change can reach, and shows the others as `cached`.
- `blood check` alone fails in a new clone, because `src/host/commit.blood` is missing. Each Rake task writes it.
- SDL on Linux needs the X11 or Wayland headers to build. Without a desktop, `SDL_FLAGS=-DSDL_UNIX_CONSOLE_BUILD=ON rake setup` builds it for
  `SDL_VIDEODRIVER=dummy`.
- The dummy video driver of SDL sends "focus lost" at the start. So a game without `-bot` opens the menu there, and makes no ticks.
