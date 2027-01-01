# frozen_string_literal: true

LOOK_DIR = "#{BUILD_DIR}/look".freeze
LOOK_SEEDS = 200
LOOK_WORKERS = 4
LOOK_SHAPES = { "phone" => %w[-phone -touch], "wide" => %w[-width:1280 -height:720] }.freeze
LOOK_CELLS = { "phone" => [7, 300, 652], "wide" => [4, 640, 360] }.freeze
LOOK_LANGUAGES = %w[en de].freeze

def chosen(name, all)
  wanted = ENV.fetch(name, all.join(",")).split(",")
  unknown = wanted - all
  abort "#{name} has #{unknown.join(", ")}, but there are only: #{all.join(", ")}" if unknown.any? || wanted.empty?
  wanted
end

def look_moments
  output, status = Open3.capture2(TOOLS_BINARY, "moments", "#{LOOK_DIR}/replays", ENV.fetch("SEEDS", LOOK_SEEDS.to_s))
  abort output unless status.success?
  output.lines.to_h(&:split)
end

def look_picture(scene, shape, language)
  directory = "#{LOOK_DIR}/work/#{scene}-#{shape}-#{language}"
  replay = Dir["#{LOOK_DIR}/replays/#{scene}/*.dat"].first
  output, status = Open3.capture2e(host_binary(:release), "-record:#{directory}", "-data:#{directory}/data", "-replay:#{replay}",
                                   "-language:#{language}", *LOOK_SHAPES.fetch(shape))
  abort "No picture of #{scene}, #{shape}, #{language}:\n#{output}" unless status.success?
  mv "#{directory}/picture.png", "#{LOOK_DIR}/#{shape}-#{language}/#{scene}.png", verbose: false
end

def look_sheet(shape, language, scenes)
  columns, width, height = LOOK_CELLS.fetch(shape)
  columns = [columns, scenes.size].min
  inputs = scenes.flat_map { |scene| ["-i", "#{LOOK_DIR}/#{shape}-#{language}/#{scene}.png"] }
  scaled = scenes.each_index.map { |index| "[#{index}]scale=#{width}:#{height}:flags=area[s#{index}]" }
  joined = "#{scenes.each_index.map { |index| "[s#{index}]" }.join}concat=n=#{scenes.size}:v=1,tile=#{columns}x#{(scenes.size / columns.to_f).ceil}"
  sheet = "#{LOOK_DIR}/#{shape}-#{language}.png"
  sh "ffmpeg", "-loglevel", "error", "-y", *inputs, "-filter_complex", [*scaled, joined].join(";"), "-frames:v", "1", sheet, verbose: false
  sheet
end

desc "Save a picture of each named scene, in a phone and a wide window and in all languages; needs ffmpeg (SCENES, SHAPES, LANGUAGES, SEEDS)"
task look: %w[build:tools build:release] do
  rm_rf "#{LOOK_DIR}/replays", verbose: false
  seeds = look_moments
  scenes = chosen("SCENES", seeds.keys)
  views = chosen("SHAPES", LOOK_SHAPES.keys).product(chosen("LANGUAGES", LOOK_LANGUAGES))
  rm_rf FileList["#{LOOK_DIR}/*"].exclude("#{LOOK_DIR}/replays"), verbose: false
  views.each { |view| mkdir_p "#{LOOK_DIR}/#{view.join("-")}", verbose: false }
  jobs = Queue.new(scenes.product(views)).close
  Array.new(LOOK_WORKERS) do
    Thread.new do
      while (job = jobs.pop)
        look_picture(job.first, *job.last)
      end
    end
  end.each(&:join)
  rm_rf "#{LOOK_DIR}/work", verbose: false
  puts "From left to right, then down: #{scenes.map { |scene| "#{scene} (seed #{seeds[scene]})" }.join(", ")}"
  views.each { |view| puts look_sheet(*view, scenes) }
end
