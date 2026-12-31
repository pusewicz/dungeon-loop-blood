# frozen_string_literal: true

WORKSPACE_FILE = "workspace.blood"
BLOOD_VERSION = File.read(WORKSPACE_FILE)[/toolchain:\s*"([^"]+)"/, 1].freeze
BLOOD_INSTALL = "curl -fsSL https://blood-lang.org/install.sh | sh"
BLOOD_SOURCES = FileList["src/**/*.blood", WORKSPACE_FILE]
INFO_FILE = "src/host/info.blood"
COMMIT_FILE = "src/host/commit.blood"
LAYOUTS_FILE = "src/module/layouts.blood"

def blood_gap
  _, status = Open3.capture2e("blood", "--version")
  return "The compiler `blood` is missing. Install it: #{BLOOD_INSTALL}" unless status.success?

  nil
rescue Errno::ENOENT
  "The compiler `blood` is missing. Install it: #{BLOOD_INSTALL}"
end

def blood(*arguments)
  sh "blood", *arguments
end

def info_text
  names = { "GAME_ID" => :id, "GAME_NAME" => :name, "GAME_WINDOW_TITLE" => :window_title,
            "GAME_BUNDLE_ID" => :bundle_id, "GAME_VERSION" => :version }
  constants = names.map { |name, key| "pub const #{name}: str = #{GAME.fetch(key).dump}\n" }
  "namespace host\n\n#{constants.join}"
end

def game_commit
  return ENV.fetch("GAME_COMMIT") if ENV.key?("GAME_COMMIT")

  commit = git_output("rev-parse", "--short=12", "HEAD")
  commit = "unknown" if commit.empty?
  commit += "+changes" unless git_output("status", "--porcelain").empty?
  commit
end

def commit_text
  "namespace host\n\npub const GAME_COMMIT: str = #{game_commit.dump}\n"
end

def write_changed(path, text)
  File.write(path, text) unless File.exist?(path) && File.read(path) == text
end

desc "Write the names of game.rb, the commit and the hashes of the types for the Blood sources"
task :info do
  write_changed INFO_FILE, info_text
  write_changed COMMIT_FILE, commit_text
  write_changed LAYOUTS_FILE, layouts_text
end

namespace :blood do
  desc "Fail if the Blood compiler is missing; the workspace pins release #{BLOOD_VERSION}, and blood downloads it"
  task :check do
    gap = blood_gap
    abort gap if gap
    sh "blood", "--version"
  end
end
