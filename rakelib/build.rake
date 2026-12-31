# frozen_string_literal: true

TOOLS_BINARY = "#{HOST_BUILD_DIR}/tools#{EXECUTABLE_SUFFIX}".freeze

def host_binary(config)
  "#{HOST_BUILD_DIR}/#{config}/#{GAME.fetch(:id)}#{EXECUTABLE_SUFFIX}"
end

def symbols_binary(config)
  "#{host_binary(config)}.symbols"
end

STRIP_FLAGS = { macos: %w[-S -x], linux: %w[--strip-all] }.freeze

def strip_binary(source, target)
  cp source, target, verbose: false
  sh "strip", *STRIP_FLAGS.fetch(HOST_OS), target, verbose: false if STRIP_FLAGS.key?(HOST_OS)
end

LIBRARY_EXTENSIONS = { macos: "dylib", linux: "so", windows: "dll" }.freeze
MODULE_LIBRARY = "#{HOST_BUILD_DIR}/dev/module.#{LIBRARY_EXTENSIONS.fetch(HOST_OS)}".freeze
SYSTEM_LIBRARY_PATHS = ["/usr/lib/", "/System/Library/"].freeze
WATCH_INTERVAL_SECONDS = 0.3

def require_setup
  abort "SDL, miniaudio or slangc is missing. Run `rake setup`" unless sdl_installed?
end

def copy_sound_files(directory)
  sounds = "#{directory}/sounds"
  rm_rf sounds, verbose: false
  mkdir_p sounds, verbose: false
  cp Dir["assets/sounds/*.mp3"], sounds, verbose: false
end

def build_release
  require_setup
  binary = host_binary(:release)
  mkdir_p File.dirname(binary), verbose: false
  blood "build", "app.main", "--release", "--symbols", "-o", symbols_binary(:release)
  strip_binary symbols_binary(:release), binary
  copy_sound_files File.dirname(binary)
  embed_windows_manifest binary if HOST_OS == :windows
  check_linked_libraries binary if HOST_OS == :macos
end

def build_dev_host
  require_setup
  mkdir_p File.dirname(host_binary(:dev)), verbose: false
  blood "build", "app.hot.main", "--dev", "--export-rt", "-o", host_binary(:dev)
end

def build_module
  Rake::Task[:generate].execute
  mkdir_p File.dirname(MODULE_LIBRARY), verbose: false
  following = "#{MODULE_LIBRARY}.next"
  blood "build", "module.module_call", "--dev", "--emit", "dylib", "-o", following
  copy_sound_files File.dirname(MODULE_LIBRARY)
  File.rename following, MODULE_LIBRARY
end

def check_linked_libraries(binary)
  output, status = Open3.capture2("otool", "-L", binary)
  abort "otool failed for #{binary}" unless status.success?
  libraries = output.scan(/^\t(.+) \(compatibility/).flatten
  abort "otool shows no libraries of #{binary}" if libraries.empty?
  outside = libraries.reject { |path| path.start_with?(*SYSTEM_LIBRARY_PATHS) }
  abort "#{binary} uses libraries that other computers do not have:\n  #{outside.join("\n  ")}" if outside.any?
end

def module_stamp
  Dir["src/{shared,game,view,module}/**/*.blood", "assets/**/*"].reject { |path| [EMBEDDED_ASSETS, EMBEDDED_ROOMS].include?(path) }.sort.filter_map do |path|
    [path, File.mtime(path)] if File.file?(path)
  rescue Errno::ENOENT
    nil
  end
end

def run_with_hot_reload(*command)
  stamp = module_stamp
  pid = Process.spawn(*command)
  until Process.wait(pid, Process::WNOHANG)
    sleep WATCH_INTERVAL_SECONDS
    current = module_stamp
    next if current == stamp

    stamp = current
    begin
      build_module
    rescue RuntimeError, SystemExit => error
      warn error.message
    end
  end
  abort "The game failed: #{$?}" unless $?.success?
rescue Interrupt
  Process.wait(pid)
end

desc "Build the game with checks, and its library for hot reload"
task build: "build:dev"

namespace :build do
  desc "Build only the library of game and view; a running `rake run` loads it"
  task module: :generate do
    build_module
  end

  task dev: :generate do
    build_dev_host
    build_module
  end

  desc "Build the game at full speed, as players get it"
  task release: :generate do
    build_release
  end

  desc "Build the tools that play without a window; they do not need SDL"
  task tools: :generate do
    mkdir_p HOST_BUILD_DIR, verbose: false
    blood "build", "tools.main", "--release", "-o", TOOLS_BINARY
  end
end
