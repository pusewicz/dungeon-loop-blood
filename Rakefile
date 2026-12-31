# frozen_string_literal: true

require "digest"
require "open3"
require "rake/clean"
require "rbconfig"
require_relative "game"
require_relative "rakelib/layouts"

Encoding.default_external = Encoding::UTF_8

HOST_OS = case RbConfig::CONFIG["host_os"]
          when /darwin/ then :macos
          when /linux/ then :linux
          when /mingw|mswin/ then :windows
          else abort "This system is not supported"
          end
HOST_CPU = RbConfig::CONFIG["host_cpu"].match?(/arm64|aarch64/) ? "aarch64" : "x86_64"
HOST_MACHINE = "#{HOST_OS}-#{HOST_CPU}".freeze
HOST_PLATFORM = ENV.fetch("HOST_PLATFORM", HOST_MACHINE).freeze
EXECUTABLE_SUFFIX = HOST_OS == :windows ? ".exe" : ""

%w[CPATH C_INCLUDE_PATH LIBRARY_PATH].each { |name| ENV.delete(name) }
ENV["ASAN_OPTIONS"]  ||= "detect_stack_use_after_return=1:strict_string_checks=1"
ENV["UBSAN_OPTIONS"] ||= "print_stacktrace=1"

BUILD_DIR = "build"
HOST_BUILD_DIR = "#{BUILD_DIR}/#{HOST_PLATFORM}".freeze
TOOLS_DIR = ENV.fetch("TOOLS_DIR", ".tools")

CLOBBER.include(BUILD_DIR)

verbose(false) unless ENV["V"]

task default: %i[lint test build]

desc "Check the Blood compiler, install the pinned SDL, miniaudio and slangc in #{TOOLS_DIR}, and use the commit hook"
task setup: %w[blood:check slang:install sdl:install hooks:install]
