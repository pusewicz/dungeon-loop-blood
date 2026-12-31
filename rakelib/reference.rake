# frozen_string_literal: true

REFERENCE_DIR = "references"
REFERENCE_RESULTS = "#{REFERENCE_DIR}/results.txt".freeze
REFERENCE_WORK_DIR = "#{BUILD_DIR}/references".freeze
REFERENCE_SEEDS = "100"
REFERENCE_SIZE = %w[-width:320 -height:180].freeze

def tool_output(*arguments)
  output, status = Open3.capture2e(TOOLS_BINARY, *arguments)
  abort output unless status.success?
  output
end

def reference_results
  rm_rf REFERENCE_WORK_DIR, verbose: false
  bots = tool_output("playtest", REFERENCE_SEEDS)
  results = { "bot state" => bots[/states (\h+)/, 1] || abort("The output has no state hash:\n#{bots}") }
  REFERENCE_SCENES.each do |name, arguments|
    directory = "#{REFERENCE_WORK_DIR}/#{name}"
    output, status = Open3.capture2e(host_binary(:release), "-record:#{directory}", "-bot", *arguments, *REFERENCE_SIZE)
    abort output unless status.success?
    results["#{name} state"] = File.read("#{directory}/state.txt")[/^state (\h+)/, 1]
    results["#{name} sound"] = Digest::SHA256.file("#{directory}/sound.wav").hexdigest
  end
  results
end

def different_pictures
  REFERENCE_SCENES.keys.filter_map do |name|
    directory = "#{REFERENCE_WORK_DIR}/#{name}"
    output, status = Open3.capture2e(TOOLS_BINARY, "compare", "#{REFERENCE_DIR}/#{name}.png", "#{directory}/picture.png",
                                     "#{directory}/difference.png")
    "#{name} picture: #{output.strip}. See #{directory}" unless status.success?
  end
end

def check_references(results, expected, pictures)
  names = (expected.keys | results.keys).reject { |name| expected[name] == results[name] }
  differences = names.map { |name| "#{name}: #{results[name] || "missing"}, not #{expected[name] || "in the references"}" }
  differences += different_pictures if pictures
  if differences.any?
    abort "Different from the references:\n  #{differences.join("\n  ")}\n" \
          "Compare #{REFERENCE_WORK_DIR} with #{REFERENCE_DIR}. If this is intended, run `rake reference:update`"
  end
  puts "#{results.size + (pictures ? REFERENCE_SCENES.size : 0)} results are equal to the references"
end

def expected_references
  File.readlines(REFERENCE_RESULTS, chomp: true).to_h { |line| line.split(": ") }
end

namespace :reference do
  desc "Compare pictures, sound and states of the bot with #{REFERENCE_DIR}"
  task check: %w[build:tools build:release] do
    check_references reference_results, expected_references, true
  end

  desc "Compare only sound and states: pictures are different on another graphics card or driver"
  task results: %w[build:tools build:release] do
    check_references reference_results, expected_references, false
  end

  desc "Replace the references with the results of this version, after you looked at them"
  task update: %w[build:tools build:release] do
    results = reference_results
    rm_rf REFERENCE_DIR, verbose: false
    mkdir_p REFERENCE_DIR, verbose: false
    REFERENCE_SCENES.each_key do |name|
      cp "#{REFERENCE_WORK_DIR}/#{name}/picture.png", "#{REFERENCE_DIR}/#{name}.png", verbose: false
    end
    File.write(REFERENCE_RESULTS, results.map { |name, value| "#{name}: #{value}\n" }.join)
    puts "Look at the pictures in #{REFERENCE_DIR} before you commit them"
  end
end
