# frozen_string_literal: true

require "zlib"
require_relative "picture"
require_relative "truetype"

DIRECTORY = __dir__
ATLAS_SIZE = [768, 612].freeze
GLYPH_TOP = 16
SPRITES = {
  "sprites/2bitsunrise_b.png" => [0, 148],
  "sprites/intro_hero.png" => [256, 0],
  "sprites/intro_text.png" => [408, 0],
  "sprites/sheet_window__2.png" => [408, 24],
  "fonts/tom_thumb_4x6.png" => [256, 142]
}.freeze
TITLE_FONT = "#{__dir__}/fonts/alagard.ttf".freeze
TITLE_PIXELS = 16
TITLE_SIZE = [84, 16].freeze
TITLE_BASELINE = 12
TITLES = { "You died!" => [500, 24], "Du bist tot!" => [500, 44] }.freeze
SOLID_CORNER = [250, 2].freeze
SOLID_SIZE = 4
FONT = "#{DIRECTORY}/fonts/monogram-extended.ttf".freeze
FONT_PIXELS = 16
GLYPH_SIZE = [8, 12].freeze
GLYPH_OVERHANG = 1
GLYPH_BASELINE = 10
GLYPH_COLUMNS = 32
SOFT_HYPHEN = 0xad
LETTERS = [*0x20..0x7e, *0xa0..0x17e, *"‘’‚“”„–—…•€←↑→↓○□△".codepoints].freeze
SHAPES = {
  "×" => %w[..... #...# .#.#. ..#.. .#.#. #...# .....],
  "○" => %w[.###. #...# #...# #...# #...# #...# .###.],
  "□" => %w[..... ##### #...# #...# #...# ##### .....],
  "△" => %w[..... ..#.. ..#.. .#.#. .#.#. ##### .....]
}.freeze
ICON_SIZE = 1024
ICON_RADIUS = 200
ICON_SPRITE = "sprites/intro_hero.png"
ICON_SCALE = 5
CLEAR = [0, 0, 0, 0].freeze
WHITE = [255, 255, 255, 255].freeze
DARK = [23, 23, 38, 255].freeze
SAMPLE_RATE = 48_000
BEEP_SECONDS = 0.12
BEEP_FREQUENCY = 660
NOISE_SEED = 7
GIFT_NOTES = [523.25, 659.25, 783.99, 1046.5].freeze

def write_png(name, width, height, pixels)
  chunk = ->(type, data) { [data.bytesize, type, data, Zlib.crc32(type + data)].pack("Na4a*N") }
  rows = pixels.each_slice(width).map { |row| "\0".b + row.flatten.pack("C*") }.join
  File.binwrite("#{DIRECTORY}/#{name}", [
    "\x89PNG\r\n\x1A\n".b,
    chunk.call("IHDR", [width, height, 8, 6, 0, 0, 0].pack("NNC5")),
    chunk.call("IDAT", Zlib.deflate(rows, 9)),
    chunk.call("IEND", "")
  ].join)
end

def fill(pixels, corner, size)
  size.times { |y| size.times { |x| pixels[((corner[1] + y) * ATLAS_SIZE[0]) + corner[0] + x] = WHITE } }
end

def letter_pixels(font, letter)
  shape = SHAPES[[letter].pack("U")]
  if shape
    top = GLYPH_BASELINE - shape.size
    return shape.each_with_index.flat_map { |row, y| row.each_char.with_index.filter_map { |mark, x| [GLYPH_OVERHANG + x, top + y] if mark == "#" } }
  end
  letter = "-".ord if letter == SOFT_HYPHEN
  abort "The font has no letter #{[letter].pack("U")}" unless font.letter?(letter)
  font.pixels(letter, FONT_PIXELS).map { |x, y| [GLYPH_OVERHANG + x, GLYPH_BASELINE - 1 - y] }
end

def draw_sprite(pixels, path, corner)
  picture = Picture.new("#{DIRECTORY}/#{path}")
  picture.pixels.each_slice(picture.width).with_index do |row, y|
    pixels[((corner[1] + y) * ATLAS_SIZE[0]) + corner[0], picture.width] = row.map { |color| color[3].zero? ? CLEAR : color }
  end
end

def draw_title(pixels, text, corner)
  font = TrueType.new(TITLE_FONT)
  letters = text.codepoints
  width = letters.sum { |letter| font.advance(letter, TITLE_PIXELS) }
  abort "The title #{text} is larger than its place" if width > TITLE_SIZE[0]
  left = (TITLE_SIZE[0] - width) / 2
  letters.each do |letter|
    font.pixels(letter, TITLE_PIXELS).each do |x, y|
      row = TITLE_BASELINE - 1 - y
      abort "The title #{text} is larger than its place" unless row.between?(0, TITLE_SIZE[1] - 1)

      pixels[((corner[1] + row) * ATLAS_SIZE[0]) + corner[0] + left + x] = WHITE
    end
    left += font.advance(letter, TITLE_PIXELS)
  end
end

def draw_atlas
  pixels = Array.new(ATLAS_SIZE[0] * ATLAS_SIZE[1]) { CLEAR }
  SPRITES.each { |path, corner| draw_sprite(pixels, path, corner) }
  TITLES.each { |text, corner| draw_title(pixels, text, corner) }
  fill(pixels, SOLID_CORNER, SOLID_SIZE)
  font = TrueType.new(FONT)
  LETTERS.each_with_index do |letter, index|
    left = index % GLYPH_COLUMNS * GLYPH_SIZE[0]
    top = GLYPH_TOP + (index / GLYPH_COLUMNS * GLYPH_SIZE[1])
    letter_pixels(font, letter).each do |x, y|
      abort "The letter #{[letter].pack("U")} is larger than its place" unless x.between?(0, GLYPH_SIZE[0] - 1) && y.between?(0, GLYPH_SIZE[1] - 1)

      pixels[((top + y) * ATLAS_SIZE[0]) + left + x] = WHITE
    end
  end
  write_png("atlas.png", *ATLAS_SIZE, pixels)
end

def draw_icon
  inner = ICON_RADIUS..(ICON_SIZE - 1 - ICON_RADIUS)
  hero = Picture.new("#{DIRECTORY}/#{ICON_SPRITE}")
  left, top = [hero.width, hero.height].map { |size| (ICON_SIZE - (size * ICON_SCALE)) / 2 }
  pixels = Array.new(ICON_SIZE * ICON_SIZE) do |index|
    y, x = index.divmod(ICON_SIZE)
    next CLEAR if Math.hypot(x - x.clamp(inner), y - y.clamp(inner)) > ICON_RADIUS

    column = (x - left).div(ICON_SCALE)
    row = (y - top).div(ICON_SCALE)
    next DARK unless column.between?(0, hero.width - 1) && row.between?(0, hero.height - 1)

    color = hero.pixels[(row * hero.width) + column]
    color[3].zero? ? DARK : color
  end
  write_png("icon.png", ICON_SIZE, ICON_SIZE, pixels)
end

def write_wav(name, seconds)
  samples = Array.new((seconds * SAMPLE_RATE).round) do |index|
    time = index.to_f / SAMPLE_RATE
    (yield(time, time / seconds) * 32_767).round.clamp(-32_767, 32_767)
  end
  data = samples.pack("s<*")
  header = ["RIFF", 36 + data.bytesize, "WAVEfmt ", 16, 1, 1, SAMPLE_RATE, SAMPLE_RATE * 2, 2, 16, "data", data.bytesize]
  File.binwrite("#{DIRECTORY}/sounds/#{name}.wav", header.pack("a4Va8VvvVVvva4V") + data)
end

def make_beep
  write_wav("beep", BEEP_SECONDS) do |time, part|
    0.4 * [time / 0.004, 1.0].min * ((1.0 - part)**2) * Math.sin(2 * Math::PI * BEEP_FREQUENCY * time)
  end
end

def square(phase) = (phase % 1.0) < 0.5 ? 1.0 : -1.0

def sweep(from, to, seconds, time) = (from * time) + ((to - from) * time * time / (2 * seconds))

def fade(time, part) = [time / 0.002, 1.0].min * ((1.0 - part)**2)

def make_effects
  noise = Random.new(NOISE_SEED)
  soft = 0.0
  hiss = lambda do |share|
    soft += (noise.rand(-1.0..1.0) - soft) * share
  end
  write_wav("step", 0.05) { |time, part| 0.5 * fade(time, part) * hiss.call(0.12) }
  write_wav("hurt", 0.2) { |time, part| fade(time, part) * ((0.22 * square(sweep(300, 70, 0.2, time))) + (0.3 * hiss.call(0.4))) }
  write_wav("kill", 0.3) { |time, part| fade(time, part) * ((0.2 * square(sweep(620, 50, 0.3, time))) + (0.45 * hiss.call(0.6))) }
  write_wav("door", 0.18) { |time, part| fade(time, part) * ((0.16 * square(sweep(95, 150, 0.18, time))) + (0.35 * hiss.call(0.15))) }
  write_wav("cast", 0.26) do |time, part|
    fade(time, part) * ((0.14 * square(sweep(1100, 240, 0.26, time))) + (0.12 * square(sweep(1650, 300, 0.26, time))) + (0.2 * hiss.call(0.3)))
  end
  write_wav("crit", 0.32) { |time, part| fade(time, part) * ((0.2 * square(sweep(1400, 240, 0.32, time))) + (0.4 * hiss.call(0.7))) }
  write_wav("spikes", 0.14) { |time, part| fade(time, part) * ((0.12 * square(sweep(900, 1900, 0.14, time))) + (0.3 * hiss.call(0.9))) }
  write_wav("boom", 0.6) { |time, part| fade(time, part) * ((0.3 * square(sweep(160, 30, 0.6, time))) + (0.55 * hiss.call(0.25))) }
  write_wav("spell", 0.55) do |time, part|
    fade(time, part) * ((0.14 * square(sweep(220, 1500, 0.55, time))) + (0.1 * square(sweep(330, 2250, 0.55, time))) + (0.25 * hiss.call(0.5)))
  end
  write_wav("locked", 0.16) { |time, _| 0.16 * fade(time % 0.08, (time % 0.08) / 0.08) * square(110 * time) }
  write_wav("gift", 0.36) do |time, part|
    note = [(time / 0.07).floor, GIFT_NOTES.size - 1].min
    0.16 * [time / 0.002, 1.0].min * (1.0 - part) * square(GIFT_NOTES[note] * time)
  end
end

draw_atlas
draw_icon
make_beep
make_effects
