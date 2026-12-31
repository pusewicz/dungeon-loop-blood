---
name: add-content
description: Lists the files that change together for a new sprite, sound, loop, text, language, action, button, shader, pass or setting in this game. Use before you add or rename one of them.
---

# Add content

`rake` finds each missing part marked "found by". Prove the result with the skill `verify-change`. Read the skill `blood` before you write Blood.

## Sprite

1. Draw it in `assets/atlas.png`: 16 x 16 pixels in the first row, after the last picture. The example makes the atlas with `rake assets:draw`: change `assets/draw.rb`, or delete it and draw by hand.
2. Add a value in `Tile` in `src/view/atlas.blood`, and its place in the `match` there. A missing place is found by the compiler.
3. Call `draw_tile` in `src/view/view.blood`. `draw_tile_mirrored` turns it to the left. No check finds a picture that is never drawn, or an empty
   place in the atlas: look at `rake shot`.

## Sound or loop

1. Add a WAV file in `assets/sounds`. miniaudio reads it.
2. Add a value in `Sound` in `src/view/sounds.blood`, in `SOUNDS`, and its number and file in the two `match` there. A missing line is found by the
   compiler. A missing file is found by a test and at the start of the game, not by the compiler.
3. Call `frame.sound` at the event, or `frame.loop_sound` in each frame with its own id. A loop fades out when the call stops. The example has no
   loop. The group selects effects, music or interface. No check finds a sound that is never played.

## Text or language

- Text: add a value in `Text` and in `TEXTS` in `src/view/text.blood`, and the text in the `match` of each language. `@` shows the key or button of
  an action. A missing language is found by the compiler. A letter that the font lacks and a different number of marks are found by a test.
  A text that is too wide, or that covers another text, is found by the layout test.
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

## Shader and pass

1. Write `src/passes/shaders/<name>.vert.slang` and `<name>.frag.slang`, with the entries `vertex_main` and `fragment_main`. `sprite.*.slang` is the example.
   A fault in a shader stops the build.
2. Write the pass in its own file in `src/passes`, as `sprite.blood`: `init` makes the pipeline from `<name>_vertex_shader()` and
   `<name>_fragment_shader()`, and `draw` fills the buffer and draws. The floats of a vertex in `PipelineDesc` must fit the inputs of the vertex shader.
3. Call it in `Passes.init`, `Passes.destroy` and `Passes.draw` in `src/passes/passes.blood`, in the order of drawing.
4. Put its data in `Picture` in `src/shared/picture.blood`, and fill it in `src/view`.
5. If the pass needs a new thing of the graphics card, add it to the service `Gpu` in `src/engine/renderer`, to `Gpu.Null`, to `GpuLive` in
   `src/engine/sdl/sdl.blood` and to `gpu.c`.
6. Look at `rake shot`, and run `rake smoke`: the graphics card reports a wrong pipeline only when it draws.

## A call between host and game

Add it to `shared.Api`, to `HotOp` in `src/shared/hot.blood`, to `module_call` in `src/module/hot.blood`, and to the layers `module.Direct` and
`engine.sdl.HotApi`. The compiler finds a missing procedure of a layer. A missing case in `module_call` is found by the compiler too.

## Marks

A comment that starts with `GAME:` marks an example part. When you replace the part, tell the person that the mark can go. Do not add marks.
