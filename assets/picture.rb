# frozen_string_literal: true

require "zlib"

class Picture
  SIGNATURE = "\x89PNG\r\n\x1A\n".b
  PALETTE = 3

  attr_reader :width, :height, :pixels

  def initialize(path)
    data = File.binread(path)
    raise "#{path} is not a PNG picture" unless data.start_with?(SIGNATURE)

    chunks = read_chunks(data)
    @width, @height, @depth, kind, _, _, interlace = chunks.fetch("IHDR").unpack("NNC5")
    raise "#{path} must have a palette and no interlace" unless kind == PALETTE && interlace.zero?

    alphas = chunks.fetch("tRNS", "").bytes
    @colors = chunks.fetch("PLTE").bytes.each_slice(3).each_with_index.map { |color, index| [*color, alphas.fetch(index, 255)] }
    @pixels = rows(Zlib.inflate(chunks.fetch("IDAT"))).flat_map { |row| colors_of(row) }
  end

  private

  def read_chunks(data)
    chunks = Hash.new { |hash, type| hash[type] = +"".b }
    place = SIGNATURE.bytesize
    while place < data.bytesize
      size, type = data.unpack("Na4", offset: place)
      chunks[type] << data.byteslice(place + 8, size)
      place += size + 12
    end
    chunks.default = nil
    chunks
  end

  def rows(bytes)
    size = ((@width * @depth) + 7) / 8
    before = Array.new(size, 0)
    Array.new(@height) do |index|
      filter, *row = bytes.byteslice(index * (size + 1), size + 1).bytes
      before = restore(filter, row, before)
    end
  end

  def restore(filter, row, before)
    left = 0
    corner = 0
    row.each_with_index.map do |value, index|
      above = before[index]
      left = (value + guess(filter, left, above, corner)) & 0xff
      corner = above
      left
    end
  end

  def guess(filter, left, above, corner)
    case filter
    when 0 then 0
    when 1 then left
    when 2 then above
    when 3 then (left + above) / 2
    when 4 then [left, above, corner].min_by { |value| (left + above - corner - value).abs }
    else raise "The picture has an unknown filter"
    end
  end

  def colors_of(row)
    places = 8 / @depth
    Array.new(@width) do |x|
      byte, place = x.divmod(places)
      @colors.fetch((row[byte] >> (8 - (@depth * (place + 1)))) & ((1 << @depth) - 1))
    end
  end
end
