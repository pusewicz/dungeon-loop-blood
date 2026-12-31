# frozen_string_literal: true

SDL_VERSION = "3.4.22"
SDL_CHECKSUM = "60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427"
SDL_URL = "https://github.com/libsdl-org/SDL/releases/download/release-#{SDL_VERSION}/SDL3-#{SDL_VERSION}.tar.gz".freeze
SDL_SOURCE_DIR = "#{TOOLS_DIR}/sdl-#{SDL_VERSION}-source".freeze
SDL_PACKAGE_DIR = "src/engine/sdl"
SDL_VENDOR_LINK = "#{SDL_PACKAGE_DIR}/vendor".freeze
MACOS_MINIMUM_VERSION = "11.0"
SDL_CMAKE_FLAGS = %w[
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_LIBDIR=lib -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF
  -DSDL_CAMERA=OFF -DSDL_SENSOR=OFF -DSDL_RENDER=OFF
].freeze
SDL_PLATFORM_FLAGS = {
  macos: ["-DCMAKE_OSX_DEPLOYMENT_TARGET=#{MACOS_MINIMUM_VERSION}"],
  linux: [],
  windows: %w[-DCMAKE_C_COMPILER=clang -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreadedDLL]
}.freeze

SDL_BUILT_LIBRARY = HOST_OS == :windows ? "SDL3-static.lib" : "libSDL3.a"
SDL_LINKED_LIBRARY = HOST_OS == :windows ? "SDL3.lib" : "libSDL3.a"

def sdl_directory(platform)
  "#{TOOLS_DIR}/sdl-#{SDL_VERSION}-#{platform}"
end

def sdl_installed?
  File.exist?("#{sdl_directory(HOST_PLATFORM)}/lib/#{SDL_BUILT_LIBRARY}") && File.exist?("#{SDL_VENDOR_LINK}/lib/#{SDL_LINKED_LIBRARY}") &&
    File.exist?("#{SDL_VENDOR_LINK}/include/miniaudio.h") && File.exist?(SLANG_COMPILER)
end

def sdl_system_libraries(platform)
  File.read("#{sdl_directory(platform)}/lib/pkgconfig/sdl3.pc")[/^Libs:.*?-lSDL3(?:-static)?(.*)$/, 1].to_s.split
end

def sdl_manifest_libraries
  section = File.read("#{SDL_PACKAGE_DIR}/package.blood")[/#{HOST_OS}: Link \{.*?\n        \}|#{HOST_OS}: Link \{[^\n]*\}/mo].to_s
  libraries = section[/libs: \[(.*?)\]/m, 1].to_s.scan(/"([^"]+)"/).flatten.map { |name| "-l#{name}" }
  frameworks = section[/frameworks: \[(.*?)\]/m, 1].to_s.scan(/"([^"]+)"/).flatten.map { |name| "-Wl,-framework,#{name}" }
  libraries + frameworks
end

def sdl_missing_libraries
  wanted = sdl_system_libraries(HOST_PLATFORM).grep(/\A-l|framework/).reject { |flag| flag.include?("weak_framework") }
  wanted.uniq - sdl_manifest_libraries
end

namespace :sdl do
  desc "Build the pinned static SDL #{SDL_VERSION} and give it to the package #{SDL_PACKAGE_DIR}"
  task install: "miniaudio:install" do
    target = sdl_directory(HOST_PLATFORM)
    unless File.exist?("#{target}/lib/#{SDL_BUILT_LIBRARY}")
      install_archive SDL_URL, SDL_CHECKSUM, SDL_SOURCE_DIR, "--strip-components=1"
      work = "#{BUILD_DIR}/work/sdl-#{HOST_PLATFORM}"
      extra = ENV.fetch("SDL_FLAGS", "").split
      sh "cmake", "-S", SDL_SOURCE_DIR, "-B", work, "-G", "Ninja", *SDL_CMAKE_FLAGS, *SDL_PLATFORM_FLAGS.fetch(HOST_OS), *extra
      sh "cmake", "--build", work
      sh "cmake", "--install", work, "--prefix", target
    end
    rm_rf SDL_VENDOR_LINK, verbose: false
    mkdir_p SDL_VENDOR_LINK, verbose: false
    cp_r "#{target}/include", SDL_VENDOR_LINK, verbose: false
    mkdir_p "#{SDL_VENDOR_LINK}/lib", verbose: false
    cp "#{target}/lib/#{SDL_BUILT_LIBRARY}", "#{SDL_VENDOR_LINK}/lib/#{SDL_LINKED_LIBRARY}", verbose: false
    cp "#{MINIAUDIO_SOURCE_DIR}/miniaudio.h", "#{SDL_VENDOR_LINK}/include", verbose: false
    Rake::Task["sdl:check"].invoke
  end

  desc "Fail if SDL needs a system library that #{SDL_PACKAGE_DIR}/package.blood does not link"
  task :check do
    missing = sdl_missing_libraries
    abort "Add these to `#{HOST_OS}: Link` in #{SDL_PACKAGE_DIR}/package.blood: #{missing.join(" ")}" if missing.any?
  end
end
