---
name: look
description: Photographs each named scene of this game (title, gifts, dialogs, guardians, win, death) in a phone and a wide window and in both languages, and lists what to look for. Use after a change of the view, panel, texts, shaders, camera or scenery, when someone asks how the game looks, or when you need a picture of one scene.
---

# Look at the game

1. Run `rake look`. It takes about 20 seconds. For one scene: `rake look SCENES=camp,guardian-4 SHAPES=phone LANGUAGES=de`.
   A wrong name shows the list of names. Each run deletes the old pictures: copy `build/look` first to compare before and after.
2. Open the sheets, `build/look/<shape>-<language>.png`. The task prints the order of the scenes.
3. Open the full picture of each scene that the change touches, `build/look/<shape>-<language>/<scene>.png`. A sheet is too small to show a cut letter or a seam.
4. Look for each of these:
   - black or empty areas, and hard edges where the world ends
   - text that is cut, covers other text, or leaves its box. German is the longest
   - something important behind the panel, a dialog, the menu button or the safe area of the phone
   - a piece that changes its shape or angle between two states, such as a door
   - the knight, the enemies and the red cells: can you find each one in a second?
5. Tell the owner what you saw, with the pictures. Name what looks wrong, also if the change did not cause it.

`guardian-1` to `guardian-4` are the guardians of the loops 1 to 4. `victory` is the dialog after the last one, and `triumph` the end after it.

## What this does not show

The pictures stand still: for movement use `rake record`, for flashes `rake flashes`. They show one seed for each scene, so use `rake empty` and
`rake shot SEED=... AT=...` for other worlds. The menu and the spells have no scene.

## A new scene

Add a `Moment` in `src/game/moment.blood`, with its name and its case in `State.shows`. If the bot does not reach it in 200 seeds, `rake look` stops with its name.
