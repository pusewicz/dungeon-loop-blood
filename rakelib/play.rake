# frozen_string_literal: true

RECORD_DIR = "#{BUILD_DIR}/record".freeze

def smoke_flags
  ["-mute", "-bot", "-data:#{HOST_BUILD_DIR}/smoke_data"]
end

def record_game(directory, *arguments)
  size = %w[WIDTH HEIGHT].filter_map { |name| "-#{name.downcase}:#{ENV[name]}" if ENV[name] }
  rm_rf directory, verbose: false
  sh host_binary(:release), "-record:#{directory}", "-bot", "-seed:#{ENV.fetch("SEED", "1")}",
     "-from:#{ENV.fetch("AT", "0")}", *arguments, *size
end

def join_video(directory)
  sh "ffmpeg", "-loglevel", "error", "-y", "-framerate", "60", "-i", "#{directory}/frame-%05d.png",
     "-i", "#{directory}/sound.wav", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "12",
     "-c:a", "aac", "-b:a", "192k", "-shortest", "#{directory}/video.mp4"
  puts "#{directory}/video.mp4"
end

desc "Build and run the game with checks"
task run: "build:dev" do
  sh host_binary(:dev), *ENV.fetch("ARGS", "").split
end

namespace :run do
  desc "Build and run the game at full speed"
  task release: "build:release" do
    sh host_binary(:release), *ENV.fetch("ARGS", "").split
  end
end

desc "Present FRAMES frames (default 120) in a window while the bot plays; needs a display"
task smoke: "build:dev" do
  sh host_binary(:dev), "-frames:#{ENV.fetch("FRAMES", "120")}", *smoke_flags
end

namespace :smoke do
  desc "Crash in three ways and check that each one names its place"
  task crash: "build:release" do
    %w[Assertion Bounds Overflow].each do |kind|
      output, status = Open3.capture2e(host_binary(:release), "-crash:#{kind}")
      abort "-crash:#{kind} gave no report:\n#{output}" unless status.exitstatus == 101 && output.match?(/blood trap: \w+ in host:host\.crash at/)
      puts "#{kind}: #{output.lines.first}"
    end
  end
end

desc "Save one picture of a bot game without a window (SEED, AT in seconds, WIDTH, HEIGHT, OUT)"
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
  desc "Play a session again without a window, and save the last picture or a video (FILE, AT, SECONDS, WIDTH, HEIGHT, OUT)"
  task record: "build:release" do
    seconds = ENV["SECONDS"] ? ["-seconds:#{ENV["SECONDS"]}"] : []
    directory = ENV.fetch("OUT", "#{RECORD_DIR}/replay")
    record_game directory, "-replay:#{replay_file}", *seconds
    join_video directory if ENV["SECONDS"]
  end
end

desc "Save a video with sound of a bot game without a window; needs ffmpeg (SEED, AT, SECONDS, WIDTH, HEIGHT, OUT)"
task record: "build:release" do
  directory = ENV.fetch("OUT", "#{RECORD_DIR}/video")
  record_game directory, "-seconds:#{ENV.fetch("SECONDS", "10")}"
  join_video directory
end
