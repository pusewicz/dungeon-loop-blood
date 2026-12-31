# Blood Game Template

A small base for one game in [Blood](https://github.com/anomalyco/blood) on SDL3. It has a window, pixel art, sound, a menu, settings, saves, two
languages, replays, a bot and tests. The example is a square that moves in an empty room and beeps.

It is the Blood version of the [C Game Template](https://github.com/pusewicz/c-game-template), with the same parts and the same Rake tasks where
Blood permits them. "Different from the C template" below lists what is not the same.

Blood is pre-alpha, and has no promise that the next release compiles this code. `workspace.blood` pins release 0.0.28.

## Tools

- Blood: `curl -fsSL https://blood-lang.org/install.sh | sh`. The compiler downloads the pinned release itself. It runs on macOS 15 or later on ARM,
  and on Linux (x86-64 and ARM). Windows is experimental in Blood, and this template was not tried there.
- Clang, Ninja, CMake and Ruby 3.3 or later with Rake. macOS: `brew install llvm ninja cmake`. They build SDL and the small C file that calls it.
- `ffmpeg` for `rake record`.
- Rake is the only interface. It calls `blood`.

## Start a new game

1. Clone this repository, and keep it as the remote `template`:

   ```
   git clone -o template https://github.com/pusewicz/blood-game-template.git my-game
   cd my-game
   git remote add origin <address of the new, empty repository>
   ```

2. Run `rake setup`. It checks the compiler, builds the pinned static SDL in `.tools`, and sets `core.hooksPath` of this repository to `.githooks`.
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
| `src/passes` | the drawing passes of the game. The example has one pass that draws sprites into the canvas |
| `src/module` | game and view as one closed type. The host sees only this |
| `src/engine/audio` | the sound mixer: voices, loops, groups, pan, pitch and a limiter |
| `src/engine/codec` | PNG and WAV, to read the assets and to write pictures and sound |
| `src/engine/platform` | the service `Platform` for window, input and sound device, and the keys and buttons. It has no SDL |
| `src/engine/sdl` | `Live`, the SDL layer of `Platform`, and `shim.c`, the only C file |
| `src/host` | the main loop, options, settings file, save file, log, replays and the recorder |
| `src/app` | the game program: `host` with the SDL layer |
| `src/tools` | a program without SDL for pictures, videos, bot games, speed and save samples |
| `assets` | atlas with the font, sound and icon. `rake assets:draw` makes them with `assets/draw.rb` |
| `references` | pictures and hashes of the bot games. `rake reference:check` compares them |
| `rakelib` | the Rake tasks |
| `.claude`, `.githooks` | skills and a setup hook for Claude Code, and the commit hook |

A usual game changes only `game.rb`, `README.md`, `references`, `assets`, `src/game`, `src/view`, `src/passes` and `src/shared/picture.blood`.
`rake -T` lists all tasks.

## Checks

- `rake`: lint, tests and a release build.
- `rake playtest SEEDS=500`, `rake reference:check`, `rake speed`, `rake smoke`, `rake smoke:crash`.
- CI (`.github/workflows/ci.yml`) runs the checks on macOS and Linux. It was written without a run: correct it at its first failure.

## Files of the player

The folder is `~/Library/Application Support/<id>` on macOS and `~/.local/share/<id>` on Linux.

- `settings.txt`: a wrong value gets its default.
- `save.dat`: `save.dat.backup` is the last good file before it.
- `log.txt` and three older logs.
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

- The picture is drawn by Blood code into a canvas in memory, and SDL shows this canvas. There is no SDL_GPU and there are no shaders. So a
  picture needs no GPU, and `rake shot` and the tests run on each computer. A game with many large sprites or with 3D needs a GPU pass: add it in
  `src/passes` and `src/engine`.
- The mixer is Blood code. miniaudio is not used. It plays WAV files with 16 bits, and has no streaming and no effects.
- The main loop gives the samples to SDL. There is no audio thread, so a frame that takes longer than 50 ms makes a gap in the sound.
- The game reads `assets/atlas.png` and `assets/sounds` at the start. Blood cannot put a file into the program. `rake build` copies them next to it.
- No hot reload. Blood has one (`blood build --dev --emit dylib --state-type`), but it was not tried here.
- No crash report file. A trap prints its kind, procedure, file and line, and ends with code 101. A fault inside SDL has no report.
- No packages, no signing, no Windows and Linux containers, no fuzz targets, and no `rake check`, `rake doctor`, `rake fmt` (Blood has no formatter yet).
- The layout test checks that each sprite is in the picture and in the atlas. It does not check that no text covers another text.

## Not tested

- macOS. This template was made and tested on Linux x86-64. The frameworks in `src/engine/sdl/package.blood` are those that SDL names for macOS;
  `rake setup` compares them with the built SDL and stops on a difference.
- A real window, a real sound device, a keyboard and a gamepad. The window ran only with the dummy drivers of SDL, with the bot.
- Equal pictures, sounds and states on two different processors. The references come from Linux x86-64. If `rake reference:check` fails on a
  new computer without a change, this is the reason: tell it before you update them.

## License

The template has the zlib license, in `LICENSE`. You can use it for commercial and closed games, and a released game does not
need to name it. Keep `LICENSE` in the source of your game: it covers the parts that come from the template, not your own work.

The font `assets/fonts/monogram-extended.ttf` is [monogram](https://datagoblin.itch.io/monogram) 1.1.0 by datagoblin (Vinicius Menezio). It is
CC0: you can use it for all purposes, and you need not name it.

`.claude/skills/blood` is a copy from the Blood repository, with the MIT license of Anomaly in `.claude/skills/blood/LICENSE`. `SOURCE` in that
folder names the release and the commit.

The repository does not contain SDL (zlib) or the Blood compiler and its packages (MIT). `rake setup` and `blood` download them.
