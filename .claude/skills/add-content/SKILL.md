---
name: add-content
description: Lists the files that change together for a new sprite, sound, loop, text, language, action, button, pass or setting in this game. Use before you add or rename one of them.
---

# Add content

`rake` finds each missing part marked "found by". Prove the result with the skill `verify-change`. Read the skill `blood` before you write Blood.

## Sprite

1. Draw it in `assets/atlas.png`: 16 x 16 pixels in the first row, after the last picture. The example makes the atlas with `rake assets:draw`: change `assets/draw.rb`, or delete it and draw by hand.
2. Add a value in `Tile` in `src/view/atlas.blood`, and its place in the `match` there. A missing place is found by the compiler.
3. Call `draw_tile` in `src/view/view.blood`. `draw_tile_mirrored` turns it to the left. No check finds a picture that is never drawn, or an empty
   place in the atlas: look at `rake shot`.

## Sound or loop

1. Add a WAV file with 16 bits in `assets/sounds`.
2. Add a value in `Sound` in `src/view/sounds.blood`, in `SOUNDS`, and its number and file in the two `match` there. A missing line is found by the
   compiler. A missing file is found at the start of the game and by `rake reference:check`, not by the compiler.
3. Call `frame.sound` at the event, or `frame.loop_sound` in each frame with its own id. A loop fades out when the call stops. The example has no
   loop. The group selects effects, music or interface. No check finds a sound that is never played.

## Text or language

- Text: add a value in `Text` and in `TEXTS` in `src/view/text.blood`, and the text in the `match` of each language. `@` shows the key or button of
  an action. A missing language is found by the compiler. A letter that the font lacks and a different number of marks are found by a test.
  A text that is too wide is found by the layout test only if it leaves the picture.
- Language: add it in `Language`, `LANGUAGES`, `code` and `language_of` in `src/shared/settings.blood`, and a procedure with all texts in
  `src/view/text.blood`. The font has the letters of Western and Central Europe. For others, add them in `LETTERS` in `assets/draw.rb` and at the
  same place in the ranges or `FONT_EXTRA` in `src/view/font.blood`, and run `rake assets:draw`.

## Action, key or button

1. `src/shared/input.blood`: add it in `Action`, `ACTIONS`, `index` and `name`. The arrays with one entry for each action get one more: the compiler names each one.
2. `src/engine/platform/bindings.blood`: the default key and button. A missing line is found by the compiler, and a key that is used two times by a test.
3. `src/view/menu.blood`: the item of the page Controls and its text. Look at the page Controls: `rake shot` with `ARGS` does not open it, so
   write a test that opens it, as `src/view/view_tests.blood` does.
4. `src/view/text.blood`: its name.
5. `src/game`: use it in the rules.

## Setting

1. `src/shared/settings.blood`: the field and its default.
2. `src/host/settings.blood`: its line in `settings_parse` and in `settings_format`, with the limit. A missing line is found by a test.
3. `src/view/menu.blood`: the item, its text, what a press does, and how the value looks. No check finds a setting that is not in the menu.
4. `src/host/app.blood` or `src/host/run.blood`: apply it, if the engine needs it.

## Pass

1. Write the pass in its own file in `src/passes`, as `sprite.blood`: a procedure that draws from `Picture` into the canvas.
2. Call it in `Passes.draw` in `src/passes/passes.blood`, in the order of drawing.
3. Put its data in `Picture` in `src/shared/picture.blood`, and fill it in `src/view`.
4. Run `rake speed`. The passes run on the processor, so a pass that touches each pixel many times is slow.

## Marks

A comment that starts with `GAME:` marks an example part. When you replace the part, tell the person that the mark can go. Do not add marks.
