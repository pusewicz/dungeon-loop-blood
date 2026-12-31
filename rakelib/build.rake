# frozen_string_literal: true

CONFIGS = { dev: "--dev", release: "--release" }.freeze
ASSET_FILES = FileList["assets/atlas.png", "assets/sounds/*.wav"]
TOOLS_BINARY = "#{HOST_BUILD_DIR}/tools#{".exe" if HOST_OS == :windows}".freeze

def host_binary(config)
  "#{HOST_BUILD_DIR}/#{config}/#{GAME.fetch(:id)}#{".exe" if HOST_OS == :windows}"
end

def copy_assets(directory)
  ASSET_FILES.each do |path|
    target = "#{directory}/#{path}"
    mkdir_p File.dirname(target), verbose: false
    cp path, target, verbose: false unless File.exist?(target) && File.binread(target) == File.binread(path)
  end
end

def build_game(config)
  abort "SDL is missing. Run `rake setup`" unless sdl_installed?
  binary = host_binary(config)
  mkdir_p File.dirname(binary), verbose: false
  blood "build", "app.main", CONFIGS.fetch(config), "-o", binary
  copy_assets File.dirname(binary)
  binary
end

desc "Build the release version of the game for this system"
task build: "build:release"

namespace :build do
  desc "Build the game with checks and without optimization"
  task dev: :info do
    build_game :dev
  end

  desc "Build the game at full speed"
  task release: :info do
    build_game :release
  end

  desc "Build the tools that play without a window; they do not need SDL"
  task tools: :info do
    mkdir_p HOST_BUILD_DIR, verbose: false
    blood "build", "tools.main", "--release", "-o", TOOLS_BINARY
  end
end
