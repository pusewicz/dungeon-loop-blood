# frozen_string_literal: true

SAVE_SAMPLES_DIR = "src/game/saves"
SYSTEM_LEAKS = "packaging/leaks.txt"

desc "Run all tests, and load the samples of the saves"
task test: %w[generate save:check] do
  blood "test"
end

desc "Let the bot play SEEDS games (default 100); each one must finish with valid states"
task playtest: "build:tools" do
  sh TOOLS_BINARY, "playtest", ENV.fetch("SEEDS", "100")
end

RUN_FIELDS = %i[loops rooms ticks kills gifts won seals stuck].freeze

def taste_runs(taste, seeds, kills, skill)
  output, status = Open3.capture2(TOOLS_BINARY, "balance", taste, seeds, kills, skill)
  abort "The bot with the taste #{taste} failed" unless status.success?
  output.lines.map { |line| RUN_FIELDS.zip(line.split.drop(2).map(&:to_i)).to_h }
end

def taste_line(taste, runs, wins)
  loops = runs.map { |run| run[:loops] }.sort
  seconds = runs.sum { |run| run[:ticks] } / 60 / runs.size
  kills = runs.sum { |run| run[:kills] } / runs.size
  middle = loops[loops.size / 2]
  best = loops[loops.size * 9 / 10]
  won = runs.sum { |run| run[:won] } * 100 / runs.size
  seals = (0..3).map { |count| runs.count { |run| run[:seals] >= count } * 100 / runs.size }.drop(1).join("/")
  "#{taste.ljust(8)} won #{won} %, seals #{seals} %, loop #{middle} of half the runs, #{best} of the best tenth, #{loops.count(1)} ends in loop 1, " \
    "#{seconds} s, #{kills} kills, #{runs.sum { |run| run[:stuck] }} stuck, the best on #{wins} seeds"
end

desc "Let the bot play SEEDS runs (default 200) with each taste in gifts, and compare them (KILLS before, SKILL=careful or greedy)"
task balance: "build:tools" do
  seeds = ENV.fetch("SEEDS", "200")
  tastes = Open3.capture2(TOOLS_BINARY, "tastes").first.split
  results = tastes.map { |taste| Thread.new { taste_runs(taste, seeds, ENV.fetch("KILLS", "0"), ENV.fetch("SKILL", "careful")) } }.map(&:value)
  winners = results.transpose.map { |runs| runs.each_index.max_by { |index| runs[index][:rooms] } }
  tastes.each_with_index { |taste, index| puts taste_line(taste, results[index], winners.count(index)) }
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
    sh TOOLS_BINARY, "save-sample", SAVE_SAMPLES_DIR
  end

  desc "Fail if a save version has no sample, or a sample does not load"
  task check: "build:tools" do
    sh TOOLS_BINARY, "save-check", SAVE_SAMPLES_DIR
  end
end

LAYOUT_BASE = <<~BLOOD
  namespace demo

  @derive(Copy, Eq)
  pub enum Kind {
    A
    B
  }

  pub struct Inner {
    pub health: f32 = 0.0
    pub speed: f32 = 0.0
  }

  struct Other {
    other: i32
  }

  pub struct Outer {
    pub inner: Inner
    pub list: [Inner; 3]
    pub kind: Kind = .A
    pub update: fn(Inner) -> bool
  }
BLOOD
LAYOUT_CHANGES = {
  "swapped fields" => ["pub health: f32 = 0.0\n  pub speed: f32 = 0.0", "pub speed: f32 = 0.0\n  pub health: f32 = 0.0"],
  "another type" => ["health: f32", "health: i32"],
  "another name" => ["health: f32", "life: f32"],
  "another array size" => ["[Inner; 3]", "[Inner; 4]"],
  "another enum order" => ["A\n  B", "B\n  A"],
  "a new enum value" => ["  B\n", "  B\n  C\n"],
  "a new field" => ["pub kind: Kind = .A", "pub kind: Kind = .A\n  pub extra: u8"],
  "another parameter" => ["fn(Inner)", "fn(Other)"]
}.freeze
LAYOUT_SAME = {
  "a comment" => ["pub struct Inner {", "// moved\n\npub struct Inner {\n  // the life"],
  "a change of a type that is not used" => ["other: i32", "other: i64"],
  "another default value" => ["pub speed: f32 = 0.0", "pub speed: f32 = 2.5"],
  "another visibility" => ["pub health", "health"]
}.freeze

namespace :test do
  desc "Prove that the hash of a type changes with its fields and with the types that it uses"
  task :layouts do
    hash = ->(text) { Layouts.new([text]).hash("demo.Outer") }
    changed = lambda do |from, to|
      abort "The test of the hashes does not find #{from.inspect}" unless LAYOUT_BASE.include?(from)
      hash.call(LAYOUT_BASE.sub(from) { to }) != hash.call(LAYOUT_BASE)
    end
    missed = LAYOUT_CHANGES.reject { |_, (from, to)| changed.call(from, to) }.keys
    wrong = LAYOUT_SAME.select { |_, (from, to)| changed.call(from, to) }.keys
    abort "The hash misses: #{missed.join(", ")}" if missed.any?
    abort "The hash changes after: #{wrong.join(", ")}" if wrong.any?
    LAYOUT_TYPES.each_value { |type| Layouts.new(layout_sources.map { |path| File.read(path, encoding: "UTF-8") }).hash(type) }
    puts "The hash of a type finds #{LAYOUT_CHANGES.size} changes"
  end
end

LAYER_TEST_DIR = "#{BUILD_DIR}/layer_test".freeze
REFUSED_BY_COMPILER = {
  "src/game" => ["pub fn added() -> f32 { view.GLYPH_ADVANCE }", "pub fn added() -> i32 { engine.platform.KEY_LIMIT }",
                 "pub fn added() -> u64 { host.SESSIONS_KEPT }"],
  "src/shared" => ["pub fn added() -> u32 { game.SAVE_VERSION }"],
  "src/view" => ["pub fn added() -> u32 { module.SAVE_VERSION }", "pub fn added() -> u64 { engine.audio.CHANNELS }"],
  "src/passes" => ["pub fn added() -> u32 { game.SAVE_VERSION }", "pub fn added() -> f32 { view.GLYPH_ADVANCE }"],
  "src/engine/renderer" => ["pub fn added() -> f32 { view.GLYPH_ADVANCE }"]
}.freeze
REFUSED_BY_LINT = [
  'pub fn added() -> bool needs { std.sys.Fs } { std.sys.Fs.exists("a") ?? false }',
  "pub fn added() -> u64 needs { std.sys.Clock } { std.sys.Clock.now() }",
  'pub fn added() needs { std.sys.Stdio } { std.sys.Stdio.eprintln("a") }',
  "pub fn added() -> Vec<str> { std.os.args() }"
].freeze
REFUSED_MATH = ["pub fn added(x: f64) -> f64 { x.sin() }", "pub fn added(x: f32) -> f32 { x.pow(1.5) }",
                "pub fn added(x: f32) -> f32 { x.ln() }"].freeze
PERMITTED_CODE = ["pub fn added(x: f32) -> f32 { shared.real_sin(x).abs().sqrt() }",
                  "// std.sys.Fs is only in this comment\npub fn added(x: u64) -> u64 { shared.hash_number(x, 1) }"].freeze

def with_added(layer, code)
  rm_rf LAYER_TEST_DIR, verbose: false
  mkdir_p LAYER_TEST_DIR, verbose: false
  cp_r %w[src workspace.blood package.lock], LAYER_TEST_DIR, verbose: false
  File.write("#{LAYER_TEST_DIR}/#{layer}/added.blood", "namespace #{File.read("#{layer}/package.blood")[/name: "([^"]+)"/, 1]}\n\n#{code}\n")
  yield LAYER_TEST_DIR
end

def added_fault?(root)
  rules_faults(root).any? { |fault| fault.include?("/added.blood:3:") }
end

def compiler_refuses?(root)
  output, status = Open3.capture2e("blood", "check", "--all-errors", chdir: root)
  !status.success? && output.include?("undeclared_dep")
end

namespace :test do
  desc "Prove that the compiler and the layer check refuse forbidden packages, services of the system and system math"
  task layers: :generate do
    wrong = []
    REFUSED_BY_COMPILER.each do |layer, codes|
      codes.each { |code| with_added(layer, code) { |root| wrong << "The compiler accepts in #{layer}: #{code}" unless compiler_refuses?(root) } }
    end
    RULES_PACKAGES.product(REFUSED_BY_LINT).each do |layer, code|
      with_added(layer, code) { |root| wrong << "The layer check accepts in #{layer}: #{code}" unless added_fault?(root) }
    end
    MATH_PACKAGES.product(REFUSED_MATH).each do |layer, code|
      with_added(layer, code) { |root| wrong << "The layer check accepts in #{layer}: #{code}" unless added_fault?(root) }
    end
    RULES_PACKAGES.product(PERMITTED_CODE).each do |layer, code|
      with_added(layer, code) { |root| wrong << "The layer check refuses in #{layer}: #{code}" if layer_faults(root).any? }
    end
    with_added("src/game", PERMITTED_CODE.first) do |root|
      manifest = "#{root}/src/game/package.blood"
      File.write(manifest, File.read(manifest).sub("caps: []", "caps: [.Fs]"))
      wrong << "The layer check accepts `caps: [.Fs]` in src/game" unless layer_faults(root).any? { |fault| fault.include?("caps: []") }
      both = 'Dep { name: "shared" }, Dep { name: "view" }'
      File.write(manifest, File.read(manifest).sub("caps: [.Fs]", "caps: []").sub('Dep { name: "shared" }', both))
      wrong << "The layer check accepts the package view in src/game" unless layer_faults(root).any? { |fault| fault.include?("must not use view") }
    end
    abort wrong.join("\n") if wrong.any?
    count = REFUSED_BY_COMPILER.values.sum(&:size) + (RULES_PACKAGES.size * REFUSED_BY_LINT.size) + (MATH_PACKAGES.size * REFUSED_MATH.size) + 2
    puts "The compiler and the layer check refuse #{count} forbidden packages, services and functions"
  end
end

namespace :test do
  desc "Run the tests with the sanitizer for undefined behavior, which checks the C code of src/engine/sdl"
  task ubsan: :generate do
    blood "test", "--ubsan"
  end

  desc "Run the tests with the address sanitizer, which also finds leaks and faults in the C code of src/engine/sdl"
  task asan: :generate do
    sh({ "LSAN_OPTIONS" => "suppressions=#{File.expand_path(SYSTEM_LEAKS)}:print_suppressions=0" }, "blood", "test", "--asan")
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
    cases.reject { |name, expected| results[name].to_s.match?(/(?:fail|crash) cases=.*#{Regexp.escape(expected)}/m) }
         .map { |name, expected| "#{flag}: `#{name}` does not stop with #{expected}" }
  end
  abort "The checks miss faults:\n  #{missed.join("\n  ")}" if missed.any?
  puts "The checks find #{DOCTOR_CASES.values.sum(&:size)} faults"
end

desc "Run all checks before a release: doctor, lint, tests with sanitizers, references"
task :check do
  %w[doctor lint lint:ruby test test:layouts test:layers test:asan test:ubsan test:tsan test:release test:private playtest
     empty flashes reference:check].each do |name|
    puts "== #{name}"
    Rake::Task[name].invoke
  end
  puts "== all checks passed"
end
