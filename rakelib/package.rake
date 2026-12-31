# frozen_string_literal: true

require "cgi"
require "erb"
require "rubygems/package"

APP_BUNDLE = "#{BUILD_DIR}/#{GAME.fetch(:name)}.app".freeze
PACKAGE_DIR = "#{BUILD_DIR}/packages".freeze
ICON_SIZES = [16, 32, 128, 256, 512].freeze
BLOOD_MACOS_MINIMUM_VERSION = "15.0"
LINUX_PLATFORM = "linux-x86_64-steam"
LINUX_IMAGE = "#{GAME.fetch(:id)}-blood-linux".freeze

def render_template(path, output)
  mkdir_p File.dirname(output), verbose: false
  File.write(output, ERB.new(File.read(path)).result(binding))
end

def package_path(suffix)
  mkdir_p PACKAGE_DIR, verbose: false
  path = File.expand_path("#{PACKAGE_DIR}/#{GAME.fetch(:id)}-#{GAME.fetch(:version)}-#{suffix}")
  rm_f path, verbose: false
  path
end

def package_directory(system)
  directory = "#{BUILD_DIR}/work/package-#{system}/#{GAME.fetch(:id)}"
  rm_rf directory, verbose: false
  mkdir_p directory, verbose: false
  directory
end

def make_macos_icon(output)
  icons = "#{BUILD_DIR}/work/icon.iconset"
  mkdir_p icons, verbose: false
  ICON_SIZES.product([1, 2]).each do |size, scale|
    suffix = scale == 2 ? "@2x" : ""
    sh "sips", "-z", (size * scale).to_s, (size * scale).to_s, "assets/icon.png",
       "--out", "#{icons}/icon_#{size}x#{size}#{suffix}.png", out: File::NULL, verbose: false
  end
  sh "iconutil", "-c", "icns", "-o", output, icons
end

def pack(suffix, contents)
  check_private_paths contents
  archive = package_path(suffix)
  yield archive
  check_private_paths archive
  puts archive.delete_prefix("#{Dir.pwd}/")
end

def pack_macos_app
  pack("macos.zip", APP_BUNDLE) { |archive| sh "ditto", "-c", "-k", "--keepParent", APP_BUNDLE, archive }
end

def write_tar(archive, directory)
  Zlib::GzipWriter.open(archive) do |compressed|
    Gem::Package::TarWriter.new(compressed) do |tar|
      tar.mkdir File.basename(directory), 0o755
      Dir["#{directory}/**/*"].sort.each do |path|
        name = path.delete_prefix("#{File.dirname(directory)}/")
        next tar.mkdir(name, 0o755) if File.directory?(path)

        contents = File.binread(path)
        mode = File.executable?(path) ? 0o755 : 0o644
        tar.add_file_simple(name, mode, contents.bytesize) { |file| file.write(contents) }
      end
    end
  end
end

def setting(name, meaning)
  abort "Set #{name} to #{meaning}" if ENV.fetch(name, "").empty?
end

def linux_container(*command)
  user = HOST_OS == :linux ? ["--user", "#{Process.uid}:#{Process.gid}"] : []
  processor = ENV.key?("BLOOD_CPU") ? ["--env", "BLOOD_CPU=#{ENV.fetch("BLOOD_CPU")}"] : []
  sh "docker", "run", "--rm", "--init", "--platform", "linux/amd64", *user, "--volume", "#{Dir.pwd}:/game",
     "--env", "HOST_PLATFORM=#{LINUX_PLATFORM}", "--env", "GAME_COMMIT=#{game_commit}", "--env", "SDL_AUDIO_DRIVER=dummy",
     "--env", "SDL_VIDEO_DRIVER=offscreen", *processor, LINUX_IMAGE, *command
end

def linux_release_binary
  platform = ENV["NATIVE"] ? HOST_PLATFORM : LINUX_PLATFORM
  "#{BUILD_DIR}/#{platform}/release/#{GAME.fetch(:id)}"
end

if HOST_OS == :macos
  desc "Build #{APP_BUNDLE} with a local signature"
  task app: "build:release" do
    contents = "#{APP_BUNDLE}/Contents"
    rm_rf APP_BUNDLE, verbose: false
    mkdir_p ["#{contents}/MacOS", "#{contents}/Resources"], verbose: false
    cp host_binary(:release), "#{contents}/MacOS/#{GAME.fetch(:id)}", verbose: false
    copy_sound_files "#{contents}/Resources"
    make_macos_icon "#{contents}/Resources/icon.icns"
    render_template "packaging/macos/Info.plist.erb", "#{contents}/Info.plist"
    sh "codesign", "--force", "--sign", "-", APP_BUNDLE
    check_private_paths APP_BUNDLE
  end

  namespace :app do
    task :signing_settings do
      setting "SIGN_IDENTITY", "the name of your Developer ID Application certificate"
    end

    task :notary_settings do
      setting "NOTARY_PROFILE", "the keychain profile that `xcrun notarytool store-credentials` made"
    end

    desc "Sign the app for a release with the hardened runtime (SIGN_IDENTITY)"
    task sign: %i[signing_settings app] do
      sh "codesign", "--force", "--options", "runtime", "--timestamp", "--sign", ENV.fetch("SIGN_IDENTITY"), APP_BUNDLE
      sh "codesign", "--verify", "--strict", "--verbose=2", APP_BUNDLE
    end

    desc "Sign, notarize and staple the app, and pack it (SIGN_IDENTITY, NOTARY_PROFILE)"
    task release: %w[app:signing_settings app:notary_settings save:check app:sign] do
      upload = "#{BUILD_DIR}/work/notarize.zip"
      sh "ditto", "-c", "-k", "--keepParent", APP_BUNDLE, upload
      sh "xcrun", "notarytool", "submit", upload, "--keychain-profile", ENV.fetch("NOTARY_PROFILE"), "--wait"
      sh "xcrun", "stapler", "staple", APP_BUNDLE
      sh "spctl", "--assess", "--type", "execute", "--verbose", APP_BUNDLE
      pack_macos_app
    end
  end
end

namespace :container do
  task :linux do
    sh "docker", "build", "--quiet", "--platform", "linux/amd64", "--build-arg", "BLOOD_VERSION=#{BLOOD_VERSION}",
       "--tag", LINUX_IMAGE, "packaging/linux"
  end
end

namespace :build do
  desc "Build the Linux version for the Steam Linux Runtime 4.0; needs Docker. NATIVE=1 builds on this Linux system"
  task :linux do
    if ENV["NATIVE"]
      abort "NATIVE=1 needs a Linux system" unless HOST_OS == :linux
      Rake::Task["build:release"].invoke
    else
      Rake::Task["container:linux"].invoke
      linux_container "rake", "blood:check", "slang:install", "sdl:install", "build:release"
    end
  end
end

namespace :smoke do
  desc "Test the Linux version in the Steam Linux Runtime, and check its crash reports; needs Docker"
  task linux: "container:linux" do
    linux_container "rake", "blood:check", "slang:install", "sdl:install", "test", "reference:check", "smoke", "smoke:crash"
  end
end

namespace :package do
  if HOST_OS == :macos
    desc "Pack the macOS app in #{PACKAGE_DIR}"
    task macos: :app do
      pack_macos_app
    end
  end

  desc "Pack the Linux version in #{PACKAGE_DIR}; needs Docker, or NATIVE=1 on Linux"
  task linux: "build:linux" do
    id = GAME.fetch(:id)
    directory = package_directory(:linux)
    cp linux_release_binary, directory, verbose: false
    copy_sound_files directory
    cp "assets/icon.png", "#{directory}/#{id}.png", verbose: false
    render_template "packaging/linux/game.desktop.erb", "#{directory}/#{id}.desktop"
    pack("linux.tar.gz", directory) { |archive| write_tar(archive, directory) }
  end
end
