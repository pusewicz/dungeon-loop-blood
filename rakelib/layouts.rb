# frozen_string_literal: true

require "digest"

class Layouts
  DECLARATION = /^\s*(?:@\w+(?:\([^)]*\))?\s*)*(?:pub |priv )?(?:linear )?(struct|enum)\s+(\w+)[^{]*\{/
  WORD = /[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*/
  DEPTH = { "{" => 1, "}" => -1 }.freeze

  def initialize(sources)
    @types = {}
    sources.each { |text| collect(text.gsub(%r{//[^\n]*}, "")) }
  end

  def hash(type)
    abort "The type #{type} is unknown" unless @types.key?(type)
    Digest::SHA256.hexdigest(describe(type, [type]))[0, 16]
  end

  private

  def collect(text)
    namespace = text[/^namespace\s+([\w.]+)/, 1] || abort("A source has no namespace")
    position = 0
    while (match = DECLARATION.match(text, position))
      finish = closing(text, match.end(0))
      @types["#{namespace}.#{match[2]}"] = [namespace, match[1], members(match[1], text[match.end(0)...finish])]
      position = finish
    end
  end

  def closing(text, start)
    depth = 1
    index = start
    while depth.positive?
      depth += DEPTH.fetch(text[index] || abort("A type has no end"), 0)
      index += 1
    end
    index - 1
  end

  def members(kind, body)
    lines = body.lines.map(&:strip).reject(&:empty?)
    return lines.map { |line| line.delete(" ").chomp(",") } if kind == "enum"

    lines.filter_map do |line|
      field = line.match(/\A(?:pub |priv )?(\w+):\s*(.+?)(?:\s+=\s+.*)?,?\z/)
      "#{field[1]}:#{field[2].delete(" ")}" if field
    end
  end

  def describe(type, seen)
    namespace, kind, members = @types.fetch(type)
    used = members.join(",").scan(WORD).uniq.filter_map do |name|
      known = [name, "#{namespace}.#{name}"].find { |candidate| @types.key?(candidate) }
      next if known.nil? || seen.include?(known)

      seen << known
      "#{known}=#{describe(known, seen)}"
    end
    "#{kind}{#{members.join(",")}};#{used.join(";")}"
  end
end

LAYOUT_SOURCES = %w[src/shared src/game src/view].freeze
LAYOUT_TYPES = { "GAME" => "game.State", "VIEW" => "view.State", "SAVE" => "game.Save", "INPUT" => "shared.Input" }.freeze

def layout_sources
  LAYOUT_SOURCES.flat_map { |directory| Dir["#{directory}/*.blood"] }
                .reject { |path| path.end_with?("_tests.blood", "/package.blood", "/embedded.blood") }.sort
end

def layouts_text
  layouts = Layouts.new(layout_sources.map { |path| File.read(path, encoding: "UTF-8") })
  lines = LAYOUT_TYPES.map { |name, type| "pub const LAYOUT_#{name}: u64 = 0x#{layouts.hash(type)}\n" }
  "namespace module\n\n#{lines.join}"
end
