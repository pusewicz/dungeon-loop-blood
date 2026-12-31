# frozen_string_literal: true

TEXT_SOURCES = FileList["*.{rb,md,blood,json}", "Rakefile", "{src,rakelib,assets,.claude,.githooks,.github}/**/*"]
               .exclude("src/engine/sdl/vendor/**/*", ".claude/skills/blood/**/*", "**/*.{png,wav,ttf,dat}")
               .select { |path| File.file?(path) }
PURE_PACKAGES = %w[
  src/shared src/game src/view src/module src/passes src/engine/audio src/engine/codec src/engine/platform
  src/engine/renderer
].freeze
LAYER_DEPS = {
  "src/shared" => [],
  "src/game" => %w[shared],
  "src/view" => %w[shared game],
  "src/module" => %w[shared game view],
  "src/host" => %w[shared module passes engine.audio engine.renderer engine.codec engine.platform],
  "src/passes" => %w[shared engine.renderer],
  "src/engine/audio" => %w[shared],
  "src/engine/codec" => %w[shared image],
  "src/engine/platform" => %w[shared],
  "src/engine/renderer" => %w[shared],
  "src/engine/sdl" => %w[shared engine.platform engine.audio engine.renderer],
  "src/tools" => %w[shared module engine.platform engine.codec view host],
  "src/app" => %w[shared module host engine.platform engine.audio engine.renderer engine.sdl]
}.freeze

def layer_faults(root = ".")
  faults = LAYER_DEPS.filter_map do |directory, permitted|
    extra = manifest_deps("#{root}/#{directory}") - permitted
    "#{directory}/package.blood must not use #{extra.join(", ")}" if extra.any?
  end
  faults += PURE_PACKAGES.reject { |directory| File.read("#{root}/#{directory}/package.blood").match?(/^\s*caps: \[\]$/) }
                         .map { |directory| "#{directory}/package.blood must have `caps: []`" }
  faults + FileList["#{root}/src/host/*.blood"].exclude("#{root}/src/host/*_tests.blood")
                                               .select { |path| File.read(path).match?(/\bmodule\./) }
                                               .map { |path| "#{path.delete_prefix("#{root}/")} must use `shared.Api`, not the module" }
end

def manifest_deps(directory)
  File.read("#{directory}/package.blood").scan(/Dep \{ name: "([^"]+)"/).flatten
end

def format_faults(path)
  File.readlines(path, encoding: "UTF-8").each_with_index.filter_map do |line, index|
    fault = if line.include?("\t") then "a tab"
            elsif line.match?(/[ \t]+$/) then "a space at the end"
            elsif path.end_with?(".blood") && line[/\A */].size.odd? then "an indent that is not a multiple of two spaces"
            end
    "#{path}:#{index + 1}: #{fault}" if fault
  end
end

desc "Check the types, the layers, the names and the format"
task lint: %w[lint:format lint:names lint:layers lint:check lint:blood]

namespace :lint do
  desc "Fail for tabs, spaces at the end of a line and odd indents"
  task :format do
    faults = TEXT_SOURCES.exclude("**/*.c").flat_map { |path| format_faults(path) }
    abort faults.join("\n") if faults.any?
  end

  desc "Fail if #{INFO_FILE} does not have the names of game.rb"
  task :names do
    abort "#{INFO_FILE} is old. Run `rake info` and commit it" unless File.exist?(INFO_FILE) && File.read(INFO_FILE) == info_text
  end

  desc "Fail if a package may use more packages or more of the system than its layer permits"
  task :layers do
    faults = layer_faults
    abort faults.join("\n") if faults.any?
  end

  desc "Check types and ownership of all packages with the compiler"
  task check: :generate do
    blood "check", "--all-errors"
  end

  desc "Run the lints of the compiler"
  task blood: :generate do
    blood "lint"
  end
end
