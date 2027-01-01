# frozen_string_literal: true

require "json"
require "openssl"

if HOST_OS == :macos
  IOS_MINIMUM_VERSION = "17.4"
  IOS_TARGETS = {
    device: { sdk: "iphoneos", blood: "ios-arm64" },
    simulator: { sdk: "iphonesimulator", blood: "ios-sim-arm64" }
  }.freeze

  def ios_sdl_platform(kind)
    "ios-#{kind}-#{IOS_MINIMUM_VERSION}"
  end

  IOS_METAL_SOURCE = "src/gpu/metal/SDL_gpu_metal.m"
  IOS_METAL_CHECK = "supportsFamily:MTLGPUFamilyApple3"

  def ios_sdl_source(kind)
    return SDL_SOURCE_DIR if kind == :device

    copy = "#{BUILD_DIR}/work/sdl-#{SDL_VERSION}-simulator-source"
    rm_rf copy, verbose: false
    mkdir_p File.dirname(copy), verbose: false
    cp_r SDL_SOURCE_DIR, copy, verbose: false
    source = File.read("#{copy}/#{IOS_METAL_SOURCE}")
    abort "SDL has changed its check of the GPU: see IOS_METAL_CHECK" unless source.scan(IOS_METAL_CHECK).one?
    File.write("#{copy}/#{IOS_METAL_SOURCE}", source.sub(IOS_METAL_CHECK, "supportsFamily:MTLGPUFamilyApple2"))
    copy
  end

  def build_ios_sdl(kind)
    platform = ios_sdl_platform(kind)
    target = sdl_directory(platform)
    return if File.exist?("#{target}/lib/libSDL3.a")

    install_archive SDL_URL, SDL_CHECKSUM, SDL_SOURCE_DIR, "--strip-components=1"
    work = "#{BUILD_DIR}/work/sdl-#{platform}"
    sh "cmake", "-S", ios_sdl_source(kind), "-B", work, "-G", "Ninja", *SDL_CMAKE_FLAGS, "-DCMAKE_SYSTEM_NAME=iOS",
       "-DCMAKE_OSX_SYSROOT=#{IOS_TARGETS.fetch(kind).fetch(:sdk)}", "-DCMAKE_OSX_ARCHITECTURES=arm64",
       "-DCMAKE_OSX_DEPLOYMENT_TARGET=#{IOS_MINIMUM_VERSION}"
    sh "cmake", "--build", work
    sh "cmake", "--install", work, "--prefix", target
  end

  IOS_DIRECTORY = "#{BUILD_DIR}/ios".freeze
  IOS_PROJECT = "#{IOS_DIRECTORY}/#{GAME.fetch(:id)}.xcodeproj".freeze
  IOS_SIMULATOR = "iPhone 18 Pro"

  def build_ios_library(kind)
    abort "SDL for iOS is missing. Run `rake ios:setup`" unless File.exist?("#{sdl_directory(ios_sdl_platform(kind))}/lib/libSDL3.a")
    mkdir_p "#{IOS_DIRECTORY}/#{kind}", verbose: false
    blood "build", "ios.game_main", "--release", "--emit", "staticlib", "--target", IOS_TARGETS.fetch(kind).fetch(:blood),
          "--emit-header", "#{IOS_DIRECTORY}/game.h", "-o", "#{IOS_DIRECTORY}/#{kind}/libgame.a"
  end

  def make_ios_icon
    icons = "#{IOS_DIRECTORY}/Assets.xcassets/AppIcon.appiconset"
    mkdir_p icons, verbose: false
    cp "assets/icon.png", "#{icons}/icon.png", verbose: false
    image = { filename: "icon.png", idiom: "universal", platform: "ios", size: "1024x1024" }
    File.write("#{icons}/Contents.json", JSON.generate(images: [image], info: { author: "rake", version: 1 }))
  end

  def make_ios_project
    abort "xcodegen is missing. Run `brew install xcodegen`" unless system("which", "xcodegen", out: File::NULL)
    make_ios_icon
    copy_sound_files IOS_DIRECTORY
    render_template "packaging/ios/project.yml.erb", "#{IOS_DIRECTORY}/project.yml"
    sh "xcodegen", "--quiet", "--spec", "#{IOS_DIRECTORY}/project.yml", verbose: false
  end

  def ios_app(kind)
    "#{IOS_DIRECTORY}/products/Release-#{IOS_TARGETS.fetch(kind).fetch(:sdk)}/#{GAME.fetch(:id)}.app"
  end

  def build_ios_app(kind, *signing)
    build_ios_library kind
    make_ios_project
    log = "#{IOS_DIRECTORY}/#{kind}/xcodebuild.log"
    succeeded = system("xcodebuild", "-project", IOS_PROJECT, "-scheme", GAME.fetch(:id), "-configuration", "Release",
                       "-sdk", IOS_TARGETS.fetch(kind).fetch(:sdk), "-destination", "generic/platform=#{kind == :device ? "iOS" : "iOS Simulator"}",
                       "-derivedDataPath", "#{IOS_DIRECTORY}/derived", "SYMROOT=#{File.expand_path("#{IOS_DIRECTORY}/products")}",
                       *signing, "build", out: log, err: log)
    abort "#{File.readlines(log).grep(/error:/).uniq.join}xcodebuild failed. The log is #{log}" unless succeeded
    puts ios_app(kind)
  end

  def ios_team
    return ENV.fetch("IOS_TEAM") if ENV.key?("IOS_TEAM")

    certificates, = Open3.capture2("security", "find-certificate", "-a", "-c", "Apple Development", "-p")
    teams = certificates.scan(/-----BEGIN.*?END CERTIFICATE-----/m).map { |text| OpenSSL::X509::Certificate.new(text) }
                        .select { |certificate| certificate.not_after > Time.now }
                        .filter_map { |certificate| certificate.subject.to_a.assoc("OU")&.at(1) }.uniq
    abort "Set IOS_TEAM to your Apple team: #{teams.size} teams have a development certificate" unless teams.one?
    teams.first
  end

  def ios_devices
    list = "#{IOS_DIRECTORY}/devices.json"
    mkdir_p IOS_DIRECTORY, verbose: false
    sh "xcrun", "devicectl", "list", "devices", "--quiet", "--json-output", list, out: File::NULL, verbose: false
    found = JSON.parse(File.read(list)).dig("result", "devices").select do |device|
      device.dig("hardwareProperties", "platform") == "iOS" && device.dig("hardwareProperties", "reality") == "physical" &&
        device.dig("connectionProperties", "tunnelState") != "unavailable"
    end
    rm_f list, verbose: false
    wanted = ENV.fetch("DEVICE", "")
    found.select { |device| device.dig("hardwareProperties", "marketingName").to_s.include?(wanted) }
  end

  def ios_arguments
    ENV.fetch("ARGS", "").split
  end

  def devicectl(*command)
    sh "xcrun", "devicectl", "device", *command, out: File::NULL, verbose: false
  end

  namespace :ios do
    desc "Build the pinned SDL for iPhone, iPad and the Simulator"
    task setup: :setup do
      IOS_TARGETS.each_key { |kind| build_ios_sdl(kind) }
    end

    desc "Build and start the game in the iOS Simulator (DEVICE=\"#{IOS_SIMULATOR}\", ARGS)"
    task simulator: :generate do
      build_ios_app :simulator, "CODE_SIGNING_ALLOWED=NO"
      device = ENV.fetch("DEVICE", IOS_SIMULATOR)
      system("xcrun", "simctl", "boot", device, err: File::NULL)
      sh "xcrun", "simctl", "bootstatus", device, out: File::NULL, verbose: false
      sh "xcrun", "simctl", "install", device, ios_app(:simulator), verbose: false
      sh "xcrun", "simctl", "launch", "--terminate-running-process", device, GAME.fetch(:bundle_id), *ios_arguments, verbose: false
    end

    desc "Build for iPhone and iPad without a signature, to check the build"
    task check: :generate do
      build_ios_app :device, "CODE_SIGNING_ALLOWED=NO"
    end

    desc "Build and sign for your iPhone and iPad; the first time registers the app with your Apple account (IOS_TEAM)"
    task build: :generate do
      build_ios_app :device, "DEVELOPMENT_TEAM=#{ios_team}", "-allowProvisioningUpdates"
    end

    desc "Install and start the game on each connected iPhone and iPad (DEVICE=iPad selects one, ARGS)"
    task run: :build do
      devices = ios_devices
      abort "No iPhone or iPad is available. Connect it, unlock it, and turn on its developer mode" if devices.empty?
      devices.each do |device|
        id = device.fetch("identifier")
        devicectl "install", "app", "--device", id, ios_app(:device)
        devicectl "process", "launch", "--terminate-existing", "--device", id, GAME.fetch(:bundle_id), *ios_arguments
        puts "Started on #{device.dig("hardwareProperties", "marketingName")}"
      end
    end

    desc "Copy logs, crash reports and replays from each connected iPhone and iPad to #{IOS_DIRECTORY}/data (DEVICE)"
    task :logs do
      ios_devices.each do |device|
        target = "#{IOS_DIRECTORY}/data/#{device.dig("hardwareProperties", "productType")}"
        mkdir_p target, verbose: false
        devicectl "copy", "from", "--device", device.fetch("identifier"), "--domain-type", "appDataContainer",
                  "--domain-identifier", GAME.fetch(:bundle_id), "--source", "Library/Application Support/#{GAME.fetch(:id)}",
                  "--destination", target
        puts target
      end
    end
  end
end
