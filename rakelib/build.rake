# frozen_string_literal: true

CONFIGS = { dev: "--dev", release: "--release" }.freeze
TOOLS_BINARY = "#{HOST_BUILD_DIR}/tools#{".exe" if HOST_OS == :windows}".freeze

def host_binary(config)
  "#{HOST_BUILD_DIR}/#{config}/#{GAME.fetch(:id)}#{".exe" if HOST_OS == :windows}"
end

def symbols_binary(config)
  "#{host_binary(config)}.symbols"
end

def strip_binary(source, target)
  cp source, target, verbose: false
  sh "strip", "--strip-all", target, verbose: false if HOST_OS == :linux
end

def build_game(config)
  abort "SDL, miniaudio or slangc is missing. Run `rake setup`" unless sdl_installed?
  binary = host_binary(config)
  mkdir_p File.dirname(binary), verbose: false
  blood "build", "app.main", CONFIGS.fetch(config), "--symbols", "-o", symbols_binary(config)
  strip_binary symbols_binary(config), binary
  binary
end

desc "Build the release version of the game for this system"
task build: "build:release"

namespace :build do
  desc "Build the game with checks and without optimization"
  task dev: :generate do
    build_game :dev
  end

  desc "Build the game at full speed"
  task release: :generate do
    build_game :release
  end

  desc "Build the tools that play without a window; they do not need SDL"
  task tools: :generate do
    mkdir_p HOST_BUILD_DIR, verbose: false
    blood "build", "tools.main", "--release", "-o", TOOLS_BINARY
  end
end
