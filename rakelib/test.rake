# frozen_string_literal: true

SAVE_SAMPLES_DIR = "src/game/saves"

desc "Run all tests, and load the samples of the saves"
task test: %w[generate save:check] do
  blood "test"
end

desc "Let the bot play SEEDS games (default 100); each one must finish with valid states"
task playtest: "build:tools" do
  sh TOOLS_BINARY, "playtest", ENV.fetch("SEEDS", "100")
end

desc "Measure the rules and the building of a frame, and warn above the limits in game.rb"
task speed: "build:tools" do
  output, status = Open3.capture2(TOOLS_BINARY, "speed")
  abort "The measurement failed" unless status.success?
  SPEED_LIMITS.each do |name, limit|
    milliseconds = output[/^#{name}_ns (\d+)/, 1].to_i / 1_000_000.0
    note = milliseconds > limit ? "  WARNING: above #{limit} ms" : ""
    puts format("%-6s %10.6f ms%s", name, milliseconds, note)
  end
end

namespace :save do
  desc "Keep a sample of the current save version in #{SAVE_SAMPLES_DIR}"
  task sample: "build:tools" do
    mkdir_p SAVE_SAMPLES_DIR, verbose: false
    version = File.read("src/game/save.blood")[/SAVE_VERSION: u32 = (\d+)/, 1]
    sh TOOLS_BINARY, "save-sample", "#{SAVE_SAMPLES_DIR}/save_#{version}.dat"
  end

  desc "Fail if a save version has no sample, or a sample does not load"
  task check: "build:tools" do
    sh TOOLS_BINARY, "save-check", SAVE_SAMPLES_DIR
  end
end
