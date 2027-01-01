# Dungeon Loop

A small dungeon crawler in Blood on SDL3, made from the Blood Game Template. `README.md` tells the rules of the game and what is different from the DragonRuby original.

## Game

- `src/game/world.blood` builds the rooms from the seed, `state.blood` has the run, the movements and the fight, `room.blood` the enemies and gifts, `path.blood` the search for a path, and `bot.blood` the bot.
- The rules think in cells of `ROOM_CELLS` by `ROOM_CELLS`, with row 0 at the top. `Fighter.cell` is the place in the rules, and `Fighter.position` is where the view draws it.
- `State.motions` is a queue: the first motion moves, with those after it that are `together`. The player can act only when it is empty. `Motion.after` tells what happens at its end.
- `State.pause` stops the motions for some ticks after a hit. `State.marks` are the hits, gifts and locked doors that the view shows, and `State.counts` tells it which sounds to play.
- The numbers of the enemies and gifts are in `room.blood`. After a change, the test of 100 bot runs in `game_tests.blood` checks how long a run lasts.
- `relic.blood` has the charms and each wound, and `magic.blood` the spells, critical hits, spikes and the die. Every wound goes through `State.wound_enemy` or `State.hurt_player`.
  After a change of a number, run `rake balance` and `KILLS=1000 rake balance`: no taste may be the best on all seeds, and every run must end.
- `guardian.blood` has the goal: `SEALS`, the guardian of each loop, and `Plan`, the cells that an enemy will hit in the next turn. The view draws `Room.planned_cells` in red, and the bot steps out of them with `State.is_threatened`.
- `encounter.blood` has the dialogs: an `Encounter` with its `Choice`s. While `State.dialog` is open, nothing else acts. A new one needs its choices, cost and gain there, an answer in `bot.blood`, and its texts in `src/view/dialog.blood`.
- A blow of the knight always hits, and `first_chance` is the chance to parry a blow.
- `src/view/goal.blood` draws the banner, the seals and the bar of the guardian, and `src/view/sky.blood` has the `Mood` of each loop: light, sky, moon. The sky and the land outside the room are in `ground.frag.slang`.
- No part of the view may be empty: `rake empty` measures it in five shapes of the window.
- A piece must look the same way in all its states: a door stands upright, open or closed.
- `src/game/moment.blood` has the `Moment`s that `rake look` photographs: each dialog, each guardian, the gifts, the win and the death. A new dialog needs its name there. The bot plays to each one, so no seed or time is fixed.
- `src/view/particles.blood` draws the particles. It has no state: each place comes from the tick, the age of a mark and `mix_number`. A new `MarkKind` needs its case there, in `view.blood` and in `salt`.
- `src/view/charms.blood` has the tiles, names and captions of charms and spells. A caption has at most `CAPTION_WIDTH`, only ASCII.
- `src/view/panel.blood` draws the panel. Its numbers come from `State.enemy_blow`, `hits_needed`, `first_chance`, `attack_now` and `gift_gain` of the rules: never calculate them again in the view.
- `src/view/places.blood` says where the room and the panel are. A portrait picture has the panel below the room, a third of its height at most and drawn by `src/view/panel_wide.blood`, and keeps both out of `safe_top` and `safe_bottom` of `PictureLayout`.
  `picture_layout` takes `CANVAS_PORTRAIT` when it gives larger pixels than `CANVAS_SMALLEST`. Its canvas fills the window. `-phone` (`src/host/phone.blood`) emulates an iPhone.
- `src/view/small.blood` has the small font of the panel, only ASCII. The menu uses the font of the template.
- A room is a grid of `Piece`, solved with wave function collapse. `sides_of` and `sockets_fit` say which pieces can touch, and `piece_weight` how often each comes in a `Biome`.
  A new piece needs its zone, weight, sides, `is_free`, and its tile and shadow in `src/view/tiles.blood`. `Level.is_playable` refuses a room without a way through. The rules never name a tile.
- The world belongs to the seed: `State.new` builds it one time, and a new run after a death keeps it.
- A new enemy needs its `Kind`, cost and stats in `room.blood`, and its tile in `src/view/tiles.blood`. `State.enemies_act` has what it does.
- The music is not embedded. `App` reads each `.mp3` of `assets/sounds` from `sounds/` in the folder of the program, on macOS from `Contents/Resources/sounds`.
  `copy_sound_files` puts them there for each build and package. A missing file stops the start with its name.
- Blood needs a time that grows with the square of the size of a literal in a release build. So `blood_file` in `rakelib/generated.rake` cuts each file into parts of `EMBEDDED_PART_BYTES`.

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
- Use SDL3 and miniaudio only, and only in `src/engine/sdl`. Do not add SDL_mixer, SDL_ttf or SDL_image.
- Test on the system that you have. `README.md` lists under "Not tested" what nobody ran: do not call one of these parts working without a run there.
- `build/`, `.tools/`, `src/engine/sdl/vendor/`, `src/host/commit.blood`, `src/view/embedded.blood` and `src/passes/embedded.blood` are generated, so an edit there is lost. `rake info` writes `src/host/info.blood` from `game.rb`: change `game.rb`.
- `.claude/skills/blood` is a copy. Do not edit it: `rake skills:update` replaces it.
- `rake template:update` keeps the version of the game for the paths in `GAME_OWNED_PATHS` in `rakelib/template.rake`. It merges all other files, and a file that
  both changed can conflict. This is no reason against a change. If the game replaces a file fully, add its path to that list.
- Change the state of an actor in one procedure, which also clears the timers of the old state.
- Each fact has one owner. If two numbers must fit, calculate one from the other, or test it.
- Saved enum values have fixed numbers, and saved fields have fixed sizes. Write and read them with the `_le` procedures, never as the bytes of a struct.
- When the owner asks for commits, make one for each working step.

## Commands

- `rake setup`: check the compiler, install the pinned SDL, miniaudio and `slangc`, and use the commit hook. Do this first.
- `rake`: lint, test and build the dev program with its library.
- `rake run`: hot reload. `rake run:release`: full speed. `ARGS="-seed:7 -mute"` gives options.
- `rake shot SEED=7 AT=4`: save a picture without a window. The same seed and time give the same bytes on the same graphics driver. It also saves `sound.wav`, from the start to that time.
- `rake look`: save a picture of each named scene, as a phone and a wide window, in all languages, and one sheet for each in `build/look`. `SCENES=camp,death SHAPES=phone LANGUAGES=de` limits it.
- `rake record SEED=7 SECONDS=10`: save a video with sound. The game gives the frames to ffmpeg through a pipe, so it needs ffmpeg.
- `rake playtest SEEDS=500`: the bot must finish each seed, and `is_valid` must accept each state. It prints a hash of the last states.
- `rake balance`: play 200 runs to the death with each taste in gifts. `SEEDS`, `KILLS` and `SKILL` change it.
- `rake reference:check`: compare pictures, sound and states with `references`. Only a person decides about `reference:update`.
  `reference:results` leaves out the pictures, which are different on another graphics card or driver. CI uses it.
- `rake check`: doctor, lint, the tests with the address and the thread sanitizer and at full speed, bot games and references. Run it before a release.
- `rake doctor`: prove that Blood and the sanitizers stop at the faults in `doctor/`. `rake fuzz FUZZ_SECONDS=30`: search for files that stop the game.
- `rake speed`: measure the rules and the building of the frame. It warns above the limits in `game.rb`.
- `rake smoke`: present frames in a window while the bot plays. It needs a display, or `SDL_VIDEO_DRIVER=offscreen`.
- `rake smoke:crash`: crash in five ways and check the reports. `-crash:<kind>` ends with code 86 after the report. `-crash-to-system` gives the crash to the system.
- `REPORT=<file> rake crash`: show the procedures of a crash report.
- `rake replay FILE=...`: play a session of a player again. `replay:record` does it without a window.
- `rake app`, `rake package:macos`, `package:linux`, `package:windows`: make the packages. `app:release` notarizes. See "Packages".
- `rake ios:setup`, `ios:simulator`, `ios:check`, `ios:build`, `ios:run`, `ios:logs`: see "iPhone and iPad".
- `rake save:sample`, `rake save:check`: see "Save and settings".
- The binary takes `-help`. `-data:<folder>` uses other files for settings, save and logs. `-paused` starts in the menu.
- `playtest`, `speed` and `save:*` use `build/<platform>/tools`, which has no SDL. `shot`, `record` and `reference:*` use the release program, because they draw with the graphics card.

## Skills

- `blood`: the language, its errors, its traps and its packages. It is a copy from the Blood repository for the pinned release.
- `verify-change`: prove a change. `look`: look at all scenes. `add-content`: add a sprite, sound, action, text, pass or setting. `release`: make a release.

## Hooks

- `.claude/hooks/check-blood` runs `blood check` after an edit or a command that changed a `.blood` file, and shows the errors. It says nothing in a clone without generated sources.
- `.claude/hooks/check-setup` runs `rake game:check` at the start of a session.

## Build

- `workspace.blood` lists the packages and pins the Blood release. Each folder with a `package.blood` is a package.
- `blood` keeps its results in a store outside the repository, so a second build is fast. `build/` has only the programs.
- `src/app` is the game. `src/tools` is the program for bot games and save samples.
- Blood cannot put a file into a program. `rake generate` writes the atlas and the `.wav` sounds to `src/view/embedded.blood`, and the compiled shaders to
  `src/passes/embedded.blood`. Each build task runs it first.
- The release program is built with `--symbols` to `<program>.symbols`, and a copy without names is the program. `rake crash` reads the names from the first.
- To use a newer Blood: change `toolchain`, run `blood rewrite --to <version>`, then `rake` and `rake skills:update`. Read the release notes first.

## Layers

- `shared` uses no package. `game` uses `shared`. `view` uses `shared` and `game`. `module` uses these three.
- `engine/audio`, `engine/renderer`, `engine/codec` and `engine/platform` use only `shared`. `passes` uses `shared` and `engine/renderer`.
- These packages have `caps: []`: no files, no clock, no network. The compiler refuses a package that is not in `deps`, but it accepts
  `needs { std.sys.Fs }` and `x.sin()` there. `rake lint:layers` refuses these in `shared`, `game`, `view` and `module`, and checks that nobody
  widened `deps` or `caps`. `LAYER_DEPS` in `rakelib/lint.rake` has the permitted lists. `rake test:layers` proves the check with forbidden code.
- The rules use `shared.real_sin`, `real_cos`, `real_tan`, `real_exp`, `real_log` and `real_pow`, never the methods of `f32` and `f64`: those
  come from the system, and the states can be different. A test compares a hash of their results with the one of the C template.
- Time and seeds come from the host.
- A Blood package has no changing globals. Put each value in a state.
- The host knows only the service `shared.Api`. It never reads the game state, and `rake lint:layers` refuses `module.` in a host file that is not a test.
- Random numbers of the rules come from `game.Random`.
- The rules use `f32` with `+`, `-`, `*`, `/` and `sqrt` only. For `sin`, `cos` or `pow` in the rules, first prove that two processors give the same bits.
- Blood links the C sources and libraries of each package that a program uses, also when no procedure is called. So only `src/app` and `src/ios` may use `src/engine/sdl`.
  If `host` or `tools` used it, each test would need SDL. The tests of `src/engine/sdl` itself need it.

## Hot reload

- `shared.Api` in `src/shared/api.blood` is all that the host calls. `module.Direct` is its layer in the release program: plain calls.
  `engine.sdl.HotApi` is its layer in `src/app/hot`: it loads `build/<platform>/dev/module.<so|dylib|dll>`.
- The library exports one procedure, `module_call` in `src/module/hot.blood`, because a Blood image exports only its entry. `HotOp` in `src/shared/hot.blood` names the calls.
  A new procedure of `Api` needs a value there, a case in `module_call`, and a procedure in both layers.
- The states of game and view are boxes of `std.hot`, and the host has only their numbers. Arguments and results that are not numbers go through boxes too.
- A box is refused when its type changed. So a new library with another `game.State` gets a new game, and `Api.poll` tells it. The log names what was kept.
- A change in `src/shared` can change the types of the calls. The host then refuses the library: build and start again.
- Old libraries stay loaded, because a state can point to their constants.
- The view embeds the assets, so they reload too. The shaders belong to the host and do not.
- `src/engine/sdl/hot.c` copies the library before it loads it, so the build can replace the file. `build_module` writes a new file and renames it.

## Window and SDL

- `Platform`, `Audio` and `Gpu` are all that the host knows of the system. `host.run` needs them, and gets the layers from its caller.
- `src/engine/sdl/sdl.blood` has the layers `Live`, `AudioLive` and `GpuLive`. They call the C files through `extern service`: `window.c` (`gt_`),
  `audio.c` (`ga_`), `gpu.c` (`gg_`), `crash.c` (`gc_`) and `hot.c` (`gh_`).
- A C procedure gives texts back in a buffer of the caller, and sizes as `i32`. Do not give it a Blood struct.
- The numbers of the events are in `window.c` (the `enum`) and in `event_kind` in `sdl.blood`. Change both together.
- `rake setup` copies the SDL headers, `miniaudio.h` and the SDL library to `src/engine/sdl/vendor`, because a Blood package links only files in its own folder.
  `rake sdl:check` fails if SDL needs a system library that `package.blood` does not name.
- A test uses its own layers: see `TestWindow` in `src/host/app_tests.blood`, `Audio.Silent` and `Gpu.Null`.
- While the bot plays or a replay runs, lost focus does not open the menu.

## Renderer

- The view only fills `Picture`. `Passes.draw` in `src/passes` is the list of passes, and `Gpu.show` puts the result in the target.
- `Picture.effects` has the lights, shadows, water, waves and moods, filled in `src/view/effects.blood` from the ticks and marks only, so a shot stays equal.
  The sprites before `lit_sprites` get light, water and glow. The later ones (panel, numbers, menu) are drawn over them without effects.
- The passes with effects: sprites, `light`, two times `blur`, the later sprites, and `present`, which adds the glow at the size of the window. Without effects, only the sprites.
- `light_uniforms` in `src/passes/screen.blood` and `Scene` in `light.frag.slang` have the same order. Use only `float4` there, because Metal and Vulkan pack other types differently.
- Do not let an effect flash a large part of the picture more than three times in a second. `rake flashes SEED=61` measures it in a bot game, and `PHONE=1` in portrait.
- The 2.5D camera is on with `Settings.effects`, and without it the picture is flat. It is `src/shared/camera.blood`, `src/passes/tilt.blood` and `tilt.slang`. The rules and the light stay flat. `ground.frag` traces the floor and the walls,
  `stand.frag` draws the sprites that stand, from far to near, and `focus.frag` blurs what is far from the knight in depth.
  The view draws the ground first, calls `Picture.lay_ground`, and then `Picture.stand` with the foot of each sprite. `Tilt` in `tilt.slang` and `tilt_uniforms` have the same order.
- `src/view/scenery.blood` builds the castles and the land around a room as `Picture.quads`, from far to near. They are only pictures: the rules do not know them. Keep the road in the middle free.
- `src/engine/renderer` is the service `Gpu`: textures, samplers, buffers, pipelines, passes and capture. `gpu.c` does it with SDL_GPU: Metal on macOS, Vulkan on Linux and Windows.
- A shader is a Slang file in `src/passes/shaders`, `<name>.vert.slang` or `<name>.frag.slang`, with the entry `vertex_main` or `fragment_main`.
  Rake compiles it to MSL on macOS and to SPIR-V on the others, and `passes.<name>_vertex_shader()` gives the bytes.
- `picture_layout` in `src/shared/picture.blood` gives the size of the picture. The rules use `CANVAS_SMALLEST`, never the size of the window.
- The colors are not linear. Blending is done on the values of the picture files.
- A shot and a video draw into a texture and read it back (`Gpu.capture_begin`, `capture_end`), without a window.
- `src/view/layout_tests.blood` checks scenes, menu pages and a bot game in all languages and sizes: no text over a text, all in the picture and in the atlas.

## Font

- The font is `assets/fonts/monogram-extended.ttf`. `rake assets:draw` draws its letters in `assets/atlas.png` with `assets/truetype.rb`. The game reads only the atlas.
- `LETTERS` in `assets/draw.rb` and the ranges in `src/view/font.blood` must name the same letters in the same order. A test finds a letter of a text that the font lacks.

## Replay

- A session writes `replay-*.dat` in the folder of the player: seed, loaded save, inputs and a state hash each second. The last five stay.
- All that the rules use must come from the seed, the save and `Input`. If the rules need more at the start, add it to `SessionHeader` and increase `SESSION_FORMAT`.
- Make a commit before a test session: a replay from a changed tree has `+changes` in its commit, and cannot name its rules.
- A session has a hash each second, so the reader ends a replay before an entry that is more than `TICKS_PER_SECOND` after the one before it.
- A replay that ends with other states gives exit code 2, and the log names the first different tick.

## Save and settings

- Before the first release, change `Save` in `src/game/save.blood` as you like, and then run `rake save:sample`. Before each release, `rake save:sample` keeps a sample in `src/game/saves`.
- To change `Save` after a release: copy the old type to `Save<n>`, increase `SAVE_VERSION`, and add its size and an upgrade procedure to `save_steps`.
  Keep all old steps. `src/shared/save_tests.blood` has an example with three versions.
- `rake test` loads all samples. It fails if `Save` changed after its sample, or if a version has no sample. The name of a sample has the
  version and the hash of `Save` from `rakelib/layouts.rb`. That hash comes from the text of the type and of the types that it uses, so a new
  name of a field changes it too. `rake test:layouts` proves it.
- The host writes when `Status.save_revision` changes. The old good file becomes the backup. A save from a newer version is never replaced.
- The view changes the settings, and the host applies and stores them.

## Pause

- Lost focus, a minimized window, a removed gamepad and a sleep of the computer set `ViewInput.interrupted`. The view opens the menu.
- While `Frame.paused` is true, the game gets no ticks, and effects and music stop. The interface group continues.

## Audio

- SDL is the device. miniaudio has no device and no threads: the SDL callback and the recorder both call `ga_render` in `src/engine/sdl/audio.c`.
- The audio callback holds the lock of the SDL stream. Use the service `Audio`, not miniaudio, in the host.
- Do not allocate in the callback. A test counts the allocations.
- `game_miniaudio.h` has the options of miniaudio. `miniaudio.c` and `audio.c` must include it, because the options change the structures.
- The tests in `src/engine/sdl/audio_tests.blood` play real sounds through miniaudio, without a device.

## Crash reports

- `crash.c` writes `crash.txt` for a trap of Blood and for a signal. Blood ends a trap with `_exit(101)` after it printed the place and the stack:
  `crash.c` has its own `_exit`, and reads the last text of stderr, which goes through a pipe. `Platform.crash_pump` forwards that text in each frame.
- The report has the facts that `Platform.crash_fact` set: commit, version, system, graphics card, driver, display, replay.
- Do not put a path or the name of the player in a report or a log.
- The handlers are not installed in a build with a sanitizer.
- Only the main thread has a stack for the signal handler. An overflow on another thread gives no report.
- The Windows part reads the trap in a thread, and Blood may end the process before the report is complete. Nobody ran it.

## Packages

- `rakelib/package.rake` has the tasks, and `packaging/` the files. `rakelib/private.rake` stops a package that has the home folder, the project folder or
  the user name of this computer. `rake test:private` proves that this check finds them.
- Blood builds for macOS 15.0 or later, and for x86-64 with AVX2. `MACOSX_DEPLOYMENT_TARGET` and `BLOOD_CPU=generic` change this.
  `BLOOD_MACOS_MINIMUM_VERSION` in `rakelib/package.rake` must fit.
- `packaging/linux/Dockerfile` pins the Steam Linux Runtime and installs the Blood release of `workspace.blood`.
- Windows builds only on Windows. `mt.exe` adds `packaging/windows/game.manifest` to the program.

## iPhone and iPad

- `src/ios` is the program as a static library with one export, `game_main`. `packaging/ios/main.c` calls it, and `xcodegen` makes the project from `project.yml.erb`.
- A static library does not carry link flags, so the SDL library is named for each system in `src/engine/sdl/package.blood`, not in `common`.
- A trap in a library returns to C. `main.c` prints it and ends with code 101, so `crash.c` writes the report.
- SDL refuses the GPU of the Simulator. `ios_sdl_source` changes that one check, only in the copy for the Simulator.
- A finger is `Device.Touch`. `Controls` turns a swipe into a direction and a short touch into a tap. `-touch` does the same with the mouse.
- The safe area comes from `gt_safe_area` through `WindowScale`, and the panel and the menu button keep out of it.
- Never write the team, the identifiers or the names of devices to the repository or a log. A signed app has the name of its developer inside.

## HiDPI

- SDL window sizes are pixels on Windows and X11, and points on macOS and Wayland. `src/engine/platform/display.blood` converts them. Do not give SDL a size without it.
- The picture and the layout use real pixels, and read the size in each frame. Do not store it.
- `-display` writes sizes and scales to the log, and exits. A crash report has the last values.
- Windows reads the DPI awareness from `packaging/windows/game.manifest`.

## Traps

- `rake lint:ruby` and `rake fmt:ruby` are RuboCop for the Rake files, and need `bundle install`. The rules are for the Ruby of `.ruby-version`, but
  the Rake files must also run on Ruby 3.3, which the Steam container has. Do not use newer syntax: RuboCop does not find it.
- SDL on Linux has a window only if its headers for X11 or Wayland were there at `rake setup`: see `packaging/ubuntu/setup.sh`. Tests on Linux
  with a window run in `xvfb-run -a`, as GitHub does.
- `packaging/leaks.txt` names the leaks of system libraries that the address sanitizer must leave out. Do not add a leak of this project there.
- The C procedures with `_test_` in their name in `src/engine/sdl` are only for the tests: virtual gamepads, the SDL event queue and counts.
- The picture stops during a change of the window size on macOS and Windows, because Blood has no callback from C.

- `move` and `fail` are words of the language. A field or a procedure cannot have these names.
- `let` is always changeable. A parameter is a borrow: write `mut` or `move` at the parameter and at the call, or `.clone()`.
- There is no `as`. Change a number with `.to_u64()`, `.to_f32()` and so on. Integer `+`, `-` and `*` trap on overflow, also in release builds.
- A test and a procedure cannot have the same name. A test that uses files needs `provide { std.sys.MemFs }`.
- `blood test` runs only the tests that a change can reach, and shows the others as `cached`.
- `blood check` alone fails in a new clone, because the generated sources are missing. `rake generate` writes them.
- `blood test --asan` also finds a state that a test did not free: stop each state that a test starts.
- A `--symbols` build has other addresses than a plain build. So the program is a copy of it without names, not a second build.
- SDL on Linux needs the X11 or Wayland headers to build. Without a desktop, `SDL_FLAGS=-DSDL_UNIX_CONSOLE_BUILD=ON rake setup` builds it for
  `SDL_VIDEO_DRIVER=offscreen`. The dummy video driver cannot draw with the graphics card.
- The offscreen video driver of SDL sends "focus lost" at the start. So a game without `-bot` opens the menu there, and makes no ticks.
