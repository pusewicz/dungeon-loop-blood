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
  output.scan(/^(\w+) (\d+) (\d+)$/).each do |name, middle, slow|
    limit = SPEED_LIMITS.fetch(name)
    puts "#{name}: #{middle.to_i / 1000.0} us, slowest 1 % above #{slow.to_i / 1000.0} us, limit #{limit} us"
    warn "WARNING: #{name} is slower than its limit" if middle.to_i / 1000.0 > limit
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

namespace :test do
  desc "Run the tests with the address sanitizer, which also finds leaks and faults in the C code of src/engine/sdl"
  task asan: :generate do
    blood "test", "--asan"
  end

  desc "Run the tests with the thread sanitizer"
  task tsan: :generate do
    blood "test", "--tsan"
  end

  desc "Run the tests with full optimization, as the release build has it"
  task release: :generate do
    blood "test", "--release"
  end
end

desc "Search for inputs that break the readers of files, FUZZ_SECONDS seconds for each test (default 30)"
task fuzz: :generate do
  blood "test", "--tag", "fuzz", "--fuzz", "#{ENV.fetch("FUZZ_SECONDS", "30")}s"
end

DOCTOR_CASES = {
  "--release" => { "bounds" => "bounds_check", "overflow" => "integer_overflow", "division" => "division_by_zero" },
  "--asan" => { "use after free" => "heap-use-after-free", "heap overflow" => "heap-buffer-overflow" },
  "--tsan" => { "data race" => "ThreadSanitizer: data race" }
}.freeze

desc "Prove that the checks of Blood and the sanitizers find the faults in doctor/"
task :doctor do
  missed = DOCTOR_CASES.flat_map do |flag, cases|
    output, = Open3.capture2e("blood", "test", flag, "--engine", "native", chdir: "doctor")
    results = output.split(/^doctor\./).to_h { |part| [part[/\A[a-z ]+?(?= \()/], part] }
    cases.reject { |name, expected| results[name].to_s.match?(/fail cases=.*#{Regexp.escape(expected)}/m) }
         .map { |name, expected| "#{flag}: `#{name}` does not stop with #{expected}" }
  end
  abort "The checks miss faults:\n  #{missed.join("\n  ")}" if missed.any?
  puts "The checks find #{DOCTOR_CASES.values.sum(&:size)} faults"
end

desc "Run all checks before a release: doctor, lint, tests with sanitizers, references"
task :check do
  %w[doctor lint lint:ruby test test:asan test:tsan test:release test:private playtest reference:check].each do |name|
    puts "== #{name}"
    Rake::Task[name].invoke
  end
  puts "== all checks passed"
end
