---
name: verify-change
description: Proves that a change in this game works and breaks nothing else. Use after each change of rules, view, sound, passes, engine or assets, before you say that it is done.
---

# Verify a change

1. Before the change, save the old result: `rake shot SEED=7 AT=4 OUT=build/before`. Choose a seed and a time that show the change. It saves
   `picture.png`, `state.txt`, and `sound.wav` from the start to that time.
2. Make the change. Run the same command with `OUT=build/after`.
3. Compare: `cmp build/before/picture.png build/after/picture.png`, and the same for `sound.wav` and `state.txt`. The same seed and time give the
   same bytes, so each difference comes from the change.
4. Open `build/after/picture.png` and look at it. Equal bytes do not show that the change is visible, and different bytes do not
   show that it is correct.
5. Look at the diff for comments that you added, and remove them. Only `GAME:` and `TODO-UPDATE-COMMENT:` may stay.
6. Run `rake`. Then run `rake playtest SEEDS=500`: the bot must finish each game with a valid state.
   For a change of a reader of files or of C code, also run `rake fuzz` and `rake test:asan`.
7. Run `rake reference:check`. It compares the scenes of `game.rb` with `references`. On a difference, it names the result, and the new files are
   in `build/references/<scene>`. Open the new picture next to `references/<scene>.png`.
8. For the host, the engine or the window, also run `rake smoke` and `rake smoke:crash`.
9. For `shared.Api`, `src/module` or `src/engine/sdl/hot.*`: start `rake run`, change a text in `src/view/text.blood`, and read the line
   "reload: game state kept" in the output. Then change a field of `game.State`, and read "game state reset".
10. Before a release, run `rake check`.

## If a test fails after a change that looks correct

`blood test` shows the two values of a failed `assert`. Read `.claude/skills/blood/references/errors.md` for a message of the compiler, and
`traps.md` for a trap. Do not change a test to make it pass before you know why it failed.

## If a reference is different

- You expected no difference: find the cause. Do not update the references.
- You expected it: look at the new picture, and tell the owner what changed and why. Run
  `rake reference:update` only when the owner agrees, and tell them that the references belong in the same commit.
- A changed `state` line means that the rules changed. A change of the view alone must not do this.
- The pictures come from one graphics driver. On another one they differ without a change: `rake reference:results` compares only sound and states.
  If these differ on another processor without a change, tell the owner: this was never tested.

## What this does not prove

The bot does not use the menu, a real gamepad, the window or the sound device. Say so if the change is there.
Sound can be compared, but only a person can say that it sounds good.
`rake smoke` needs a display. With `SDL_VIDEO_DRIVER=offscreen` it shows only that the loop runs and the graphics card accepts the passes.
`README.md` lists under "Not tested" the systems where nobody ran the game.
