# frozen_string_literal: true

RECORD_DIR = "#{BUILD_DIR}/record".freeze

def smoke_flags
  ["-mute", "-bot", "-data:#{HOST_BUILD_DIR}/smoke_data"]
end

GPU_VALIDATION = {
  "MTL_DEBUG_LAYER" => "1",
  "MTL_DEBUG_LAYER_ERROR_MODE" => "assert",
  "MTL_SHADER_VALIDATION" => "1"
}.freeze
SMOKE_FAILURE = /\[ERROR|\[WARN|blood trap|validation (error|warning)|VUID-|runtime error|Sanitizer/i

def record_game(directory, *arguments)
  size = %w[WIDTH HEIGHT].filter_map { |name| "-#{name.downcase}:#{ENV[name]}" if ENV[name] }
  size.unshift("-phone") if ENV["PHONE"]
  rm_rf directory, verbose: false
  sh host_binary(:release), "-record:#{directory}", "-bot", "-seed:#{ENV.fetch("SEED", "1")}",
     "-from:#{ENV.fetch("AT", "0")}", *arguments, *size
end

def join_video(directory)
  sh "ffmpeg", "-loglevel", "error", "-y", "-i", "#{directory}/picture.mp4", "-i", "#{directory}/sound.wav",
     "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-shortest", "#{directory}/video.mp4"
  puts "#{directory}/video.mp4"
end

desc "Run the game with checks, and reload game, view and assets when their files change"
task run: "build:dev" do
  run_with_hot_reload host_binary(:dev), *ENV.fetch("ARGS", "").split
end

namespace :run do
  desc "Build and run the game at full speed"
  task release: "build:release" do
    sh host_binary(:release), *ENV.fetch("ARGS", "").split
  end

  desc "Build and run the game at full speed in a window with the size of an iPhone"
  task phone: "build:release" do
    sh host_binary(:release), "-phone", *ENV.fetch("ARGS", "").split
  end
end

desc "Present FRAMES frames (default 120) with GPU validation while the bot plays; needs a display"
task smoke: "build:dev" do
  output, status = Open3.capture2e(GPU_VALIDATION, host_binary(:dev), "-frames:#{ENV.fetch("FRAMES", "120")}", *smoke_flags)
  puts output
  abort "The game failed" if !status.success? || output.match?(SMOKE_FAILURE)
end

desc "Save one picture of a bot game without a window (SEED, AT in seconds, WIDTH, HEIGHT, PHONE, OUT)"
task shot: "build:release" do
  directory = ENV.fetch("OUT", "#{RECORD_DIR}/shot")
  record_game directory
  puts "#{directory}/picture.png"
end

def replay_file
  File.expand_path(ENV.fetch("FILE") { abort "Set FILE to a replay-*.dat from the folder of the player" })
end

desc "Play a session of a player again in a window (FILE)"
task replay: "build:release" do
  sh host_binary(:release), "-replay:#{replay_file}"
end

namespace :replay do
  desc "Play a session again without a window, and save the last picture or a video (FILE, AT, SECONDS, WIDTH, HEIGHT, PHONE, OUT)"
  task record: "build:release" do
    seconds = ENV["SECONDS"] ? ["-seconds:#{ENV["SECONDS"]}"] : []
    directory = ENV.fetch("OUT", "#{RECORD_DIR}/replay")
    record_game directory, "-replay:#{replay_file}", *seconds
    join_video directory if ENV["SECONDS"]
  end
end

desc "Save a video with sound of a bot game without a window; needs ffmpeg (SEED, AT, SECONDS, WIDTH, HEIGHT, PHONE, OUT)"
task record: "build:release" do
  directory = ENV.fetch("OUT", "#{RECORD_DIR}/video")
  record_game directory, "-seconds:#{ENV.fetch("SECONDS", "10")}"
  join_video directory
end

FLASH_SIDE = 44
FLASH_JUMP = 0.1
FLASH_FRAMES = 4
FLASH_AREA = 0.25
FLASHES_PER_SECOND = 3

def world_brightness(video)
  filter = "crop=ih:ih:0:0,scale=#{FLASH_SIDE}:#{FLASH_SIDE}:flags=area,format=gray"
  output, status = Open3.capture2("ffmpeg", "-loglevel", "error", "-i", video, "-vf", filter, "-f", "rawvideo", "-", binmode: true)
  abort "ffmpeg cannot read #{video}" unless status.success?
  output.bytes.each_slice(FLASH_SIDE * FLASH_SIDE).map { |frame| frame.map { |value| (value / 255.0)**2.2 } }
end

def flash_frames(frames)
  flashes = []
  frames.each_cons(FLASH_FRAMES).with_index do |group, index|
    changed = group.first.zip(group.last).count { |before, after| (after - before).abs >= FLASH_JUMP }
    next if changed < FLASH_AREA * FLASH_SIDE * FLASH_SIDE

    flashes << index if flashes.empty? || index - flashes.last >= FLASH_FRAMES
  end
  flashes
end

desc "Fail if a bot game flashes a large part of the picture too often; needs ffmpeg (SEED, SECONDS)"
task flashes: "build:release" do
  directory = "#{RECORD_DIR}/flashes"
  record_game directory, "-seconds:#{ENV.fetch("SECONDS", "20")}"
  flashes = flash_frames(world_brightness("#{directory}/picture.mp4"))
  worst = flashes.map { |first| flashes.count { |other| (first...(first + 60)).cover?(other) } }.max || 0
  puts "#{flashes.size} large changes of brightness, at most #{worst} in a second"
  abort "The picture flashes more than #{FLASHES_PER_SECOND} times in a second" if worst > FLASHES_PER_SECOND
end
