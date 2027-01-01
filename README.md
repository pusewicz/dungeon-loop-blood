# Dungeon Loop

A small dungeon crawler in [Blood](https://github.com/anomalyco/blood) on SDL3: a knight walks through six rooms in a loop, and fights what waits in three of them.
Each start builds a new world from a seed.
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
| Cast the spell, start, try again, select in the menu | Space or Enter | bottom button |
| Menu | Escape | Start |

**The goal:** break three seals and slay the Lich King. A guardian waits in the last hall of each loop: the Ogre, the Broodmother and the Warlock have a seal each, and the Lich King comes in loop 4. Then go home as a hero, or fight on without an end.

Walk into an enemy to attack it. Your blow always hits. The blow of an enemy can be parried: more initiative makes that more probable. The exit opens when no enemy is left.

Hold a direction to walk on. A held key never attacks and does not walk while enemies are in the room: each step of a fight is one press.
When a hall is clear, take one of three gifts: a heart, a stat or a spell, and a charm. Each loop makes the enemies stronger.
Between the halls, a road winds through forests, marshes and graveyards. Its dead ends have potions, which fill again in each loop, and sometimes a chest.

- **Critical hits:** your blow does double damage with a chance of your initiative in percent, from 5 to 50. Enemies have no critical hits.
- **Magic:** you start with one of three spells. It needs four mana, one for each kill, and does not take a turn.
  Fire burns what is within two cells, frost stops all enemies for three turns, and the storm hits all at half power.
- **Spikes** come out at every third turn of a fight, and blink one turn before. They hurt everyone who stands there, also the enemies. Bats and ghosts fly over them.
- **Guardians** show red cells one turn before a heavy blow, which does three times the damage: step out of them. Then the guardian is tired for a turn, and below half of its health it calls help one time.
- **Strangers** wait on the first road: an altar sells a charm for health, a gambler rolls for a charm and a heart, a smith trades shield and sword. A camp fire before the guardian gives a rest or a sharper sword.
- **The skull** is a dare: the enemies of the next hall are 35 % stronger, and it gives two gifts. It never lies on a shortest way.
- **A chest** rolls a die: 1 is a bomb, which never kills, 2 to 4 are a sword, a shield or boots, 5 is a charm, and 6 is the jackpot.

| Charm | What it does | Kills needed |
|---|---|---|
| Fang | each kill heals 12 | 0 |
| Rage | attack +50 % below half of the health | 0 |
| Thorns | who hits you loses two times your shield | 0 |
| Ward | the first hit in each hall does nothing | 0 |
| Cleave | your blow hits all enemies beside you | 25 |
| Charge | double damage to an unhurt enemy | 75 |
| Ambush | you parry each blow of an unhurt enemy | 150 |
| Pride | a hall without a wound gives attack +5 | 250 |

The kills of all runs count, so each run brings the next charm closer. Charms, spells and stats are lost with a death.

| Enemy | What it does |
|---|---|
| Bandit, bat, ghost, orc | walks to you and attacks; the bat is quick and weak, the orc slow and strong |
| Spider | goes two cells in one turn |
| Slime | breaks into two small ones |
| Skeleton | rises one time with half of its health |
| Mage | aims along a row or column for one turn, and then shoots: step out of the line |

## The panel

- The line of rooms shows the way through this loop: boxes are halls with fights, lines are roads, and the red box is the guardian. The four gems are the three seals and the Lich King.
- The orange end of the health bar is what the strongest blow in the room would take.
- Sword, shield and boots are attack, defense and initiative.
- The nearest enemies, three beside the room and more below it: the orange marks count the hits that you need without a critical one, `-7` is what its hit takes, and the percent under `Parry` is your chance to parry it.
  `Dodge!` is an enemy that aims, and `Tired` one that rests for a turn.
- After the fight, each gift shows its value now and after you take it.

## Portrait

In a tall window the panel goes below the room, takes a third of the height at most, and gives each enemy a health bar. `rake run:phone` opens a window with the size and the safe area of an iPhone 17,
and `PHONE=1 rake shot` saves a picture in its real pixels. `-touch` lets the mouse act as a finger.

## iPhone and iPad

`brew install xcodegen`, then `rake ios:setup` once. `rake ios:simulator` starts the game in the Simulator, and `rake ios:run` builds, signs, installs and
starts it on each connected iPhone and iPad (`DEVICE=iPad` selects one). The first signed build registers the app with your Apple account. `rake ios:logs` copies logs,
crash reports and replays back. Swipe to walk and fight, hold to keep walking, and tap to cast and to select.

## World and seed

The last line of the panel shows the seed of the world. `ARGS="-seed:1234" rake run:release` builds the same world with the same enemies again. Without it, each start takes a random seed.
A new run after a death keeps the world and gets new enemies.

`src/game/world.blood` makes each room with wave function collapse: each cell can first be each piece, the cell with the fewest choices takes one,
and its neighbors lose what does not fit. The doors, the core of a hall and the road are set before, so there is always a way through.
All rooms are ready before the first one is shown.

## Rules from the original

- One press is one step of seven ticks.
- `u^(1/initiative)` decides if a blow is parried. The damage is attack minus defense, at least 1.
- An enemy acts after the player when it is at most three cells away and a path exists.

## Different from the original

- A press during a movement counts for `BUFFER_TICKS`, and a held direction repeats after `HOLD_TICKS`.
- All enemies move at the same time, and then attack one after another. A defeated enemy does nothing more.
- Damage falls when the attacker arrives, and the movement stops for a moment.
- The rooms are generated, not drawn by hand, and the world has three halls with fights and three roads.
- There are eight kinds of enemies and four guardians, and a new loop brings new kinds. They are mixed in each hall. A hall has a budget that grows with the loop, and `Kind.cost` is the price of each kind.
- Enemies grow by `GROWTH_PERCENT` in each loop, and by `LATE_GROWTH_PERCENT` with the square of the loops, so each run ends.
- The blow of the knight always hits. In the original, the faster fighter struck and only that strike counted.
- The goal, guardians, seals, strangers, charms, spells, critical hits, spikes, the skull and chests are new.
- A tilted 2.5D camera shows walls, standing figures, a focus on the knight, and castles, land, mountains and a sky around each room that come from the seed. Each loop has its own sky, and the sun rises after the victory. The menu item "Light and glow" turns off all shader effects, and then the picture is flat.
- A run starts with at least 100 health. `rake balance` compares seven ways to choose gifts, and `KILLS=1000 rake balance` does it with all charms open. `SKILL=greedy` is a bot that does not step out of the way.
- After a death, a new run can start. The best loop, the kills and the victories are saved.
- It has the menu, settings, German, replays and the bot of the template.
- The debug drawings (paths, mouse cell) are not here.

## Rooms and pictures

- `assets/rooms/*.tmj` are the Tiled maps of the original. The game does not use them any more.
- `assets/sounds/*.mp3` stay files: keep the folder `sounds` next to the program. `*.wav` are part of the program.
- `rake assets:draw` puts `assets/sprites` and the fonts into `assets/atlas.png`.

## Checks

`rake` checks, tests and builds. `rake playtest`, `rake shot SEED=3 AT=5` and `rake record SEED=3 SECONDS=20` use the bot. `rake template:update` merges the newest template.

It was built and tested on macOS ARM with a real graphics card. The version before the generated world and the shader effects also ran on Linux x86-64 with a software graphics driver; this one did not.

Not tested: a real iPhone or iPad and a real finger, Windows, the linking of SDL on Linux after the iOS change, the light and glow shaders on Vulkan (Linux and Windows), the sound by ear, a gamepad, and a person at the keyboard on macOS.

## License

`LICENSE` is for the code of the template. The pictures, sounds and fonts come from the original game and keep their own licenses.
