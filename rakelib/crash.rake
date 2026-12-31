# frozen_string_literal: true

CRASH_KINDS = {
  "Assertion" => /blood trap: assertion_failed in host:host\.crash at src\/host\/run\.blood:\d+/,
  "Bounds" => /blood trap: bounds_check in host:host\.crash/,
  "Overflow" => /blood trap: integer_overflow in host:host\.crash/,
  "Memory" => /Signal SIG(SEGV|BUS)/,
  "Stack" => /Signal SIG(SEGV|BUS)/
}.freeze
CRASH_TEST_EXIT_CODE = 86
REPORT_FACTS = %w[Commit GPU System Display].freeze
CRASH_BASES = { "macOS" => 0x100000000, "Linux" => 0 }.freeze

def check_crash_reports(binary, kinds = CRASH_KINDS)
  data = "#{File.dirname(binary)}/crash_data"
  kinds.each do |kind, message|
    rm_rf data, verbose: false
    _, status = Open3.capture2e(binary, "-crash:#{kind}", "-data:#{data}", "-mute", "-frames:1")
    abort "#{kind}: the exit code is #{status.exitstatus.inspect}, not #{CRASH_TEST_EXIT_CODE}" unless status.exitstatus == CRASH_TEST_EXIT_CODE

    path = "#{data}/crash.txt"
    abort "#{kind}: the game wrote no report" unless File.exist?(path)

    report = File.read(path, encoding: "UTF-8")
    abort "#{kind}: the report has no message:\n#{report}" unless report.match?(message)
    abort "#{kind}: the report has no commit, GPU, system or display" unless REPORT_FACTS.all? { |fact| report.include?("#{fact}: ") }
    abort "#{kind}: the report has no call stack:\n#{report}" unless report.scan(/\+0x\h+/).size >= 3
    abort "#{kind}: the report has a private path:\n#{report}" if report.include?(Dir.home) || report.include?(Dir.pwd)
    named = name_procedures(report, symbols_binary(:release))
    abort "#{kind}: `rake crash` does not find the procedure:\n#{named}" unless named.match?(/host\.crash|gc_test|use_stack/)
    Open3.capture2e(binary, "-data:#{data}", "-mute", "-frames:1")
    log = FileList["#{data}/log*.txt"].map { |file| File.read(file, encoding: "UTF-8") }.join
    abort "#{kind}: the next start does not tell about the report" unless log.include?("The last run crashed")
  end
  puts "The reports of #{kinds.size} crashes are correct"
end

def procedure_table(path)
  output, status = Open3.capture2("nm", path)
  abort "nm cannot read #{path}. Build the release that made the report" unless status.success?
  output.scan(/^(\h+) [Tt] (.*)$/).map { |address, name| [address.hex, procedure_name(name)] }.sort_by(&:first)
end

def procedure_name(symbol)
  symbol.delete_prefix("_")[/\Ablood\$[^_]+_(.+)_\h{16,}\$\h+\z/, 1] || symbol.delete_prefix("_")
end

def name_procedures(report, symbols)
  base = CRASH_BASES.fetch(report[/^System: (\w+)/, 1]) { abort "The report does not name its system" }
  table = procedure_table(symbols)
  report.gsub(/^(#{Regexp.escape(GAME.fetch(:id))}(?:\.exe)?\+0x(\h+)).*$/) do
    address = base + Regexp.last_match(2).hex
    following = table.bsearch_index { |start, _| start > address } || table.size
    "#{Regexp.last_match(1)} #{table[[following - 1, 0].max].last}"
  end
end

desc "Show a crash report (REPORT) of a release binary, with the procedures from its copy with names in #{BUILD_DIR}"
task :crash do
  report = File.read(ENV.fetch("REPORT") { abort "Set REPORT to a crash.txt" }, encoding: "UTF-8")
  puts name_procedures(report, ENV.fetch("SYMBOLS", symbols_binary(:release)))
end

namespace :smoke do
  desc "Crash in #{CRASH_KINDS.size} ways and check the reports; needs a display, or SDL_VIDEO_DRIVER=offscreen"
  task crash: "build:release" do
    check_crash_reports host_binary(:release)
  end
end
