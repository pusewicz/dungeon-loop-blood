# Dungeon Loop

A small dungeon crawler in [Blood](https://github.com/anomalyco/blood) on SDL3: a knight walks through six rooms in a loop, and fights what waits in two of them.
It is a new version of the [DragonRuby game](https://pusewicz.itch.io/dungeon-loop), made from the
[Blood Game Template](https://github.com/pusewicz/blood-game-template). `CLAUDE.md` tells how the parts work.

## Run

1. Install Blood: `curl -fsSL https://blood-lang.org/install.sh | sh`. It needs macOS 15 or later on ARM, or Linux.
2. macOS: `brew install llvm ninja cmake`. Linux: `sudo packaging/ubuntu/setup.sh`. Both need Ruby 3.3 or later with Rake.
3. `rake setup`, then `rake run:release`. `rake run` loads changes while the game runs.

## Play

| | Keyboard | Gamepad |
|---|---|---|
| Walk, attack, open a door | WASD or arrow keys | left stick or D-pad |
| Start, try again, select in the menu | Space or Enter | bottom button |
| Menu | Escape | Start |

Walk into an enemy to attack it. The faster fighter strikes first, and only that strike counts. The exit opens when no enemy is left.

## Rules from the original

- One press is one step of seven ticks. A press during a movement does nothing.
- `u^(1/initiative)` decides who strikes. The damage is attack minus defense, at least 1.
- An enemy acts after the player when it is at most three cells away and a path exists.
- All enemies of a room have one kind. A room gets one to three new enemies each time the player enters it. The second room also has those from the start of the run.
- A defeated enemy has one last turn before it leaves the room.

## Different from the original

- After a death, a new run can start. The best loop is saved.
- It has the menu, settings, German, replays and the bot of the template.
- The debug drawings (paths, mouse cell) are not here.

## Rooms and pictures

- `assets/rooms/*.tmj` are the Tiled maps. A map with `empty` in its name has no enemies. `rake generate` writes them to `src/game/embedded.blood`.
- `assets/sounds/*.mp3` stay files: keep the folder `sounds` next to the program. `*.wav` are part of the program.
- `rake assets:draw` puts `assets/sprites` and the fonts into `assets/atlas.png`.

## Checks

`rake` checks, tests and builds. `rake playtest`, `rake shot SEED=3 AT=5` and `rake record SEED=3 SECONDS=20` use the bot. `rake template:update` merges the newest template.

It was built and tested on Linux x86-64 with a software graphics driver, and on macOS ARM with a real graphics card. There the pictures and states are equal, but the sound of the scene `play` differs from its reference.

Not tested: Windows, the sound by ear, a gamepad, and a person at the keyboard on macOS.

## License

`LICENSE` is for the code of the template. The pictures, sounds and fonts come from the original game and keep their own licenses.
