# frozen_string_literal: true

WINDOWS_MANIFEST = "packaging/windows/game.manifest"

def embed_windows_manifest(binary)
  sh "mt.exe", "-nologo", "-manifest", WINDOWS_MANIFEST, "-outputresource:#{binary};#1"
  count = File.binread(binary).scan("<assembly xmlns").size
  abort "#{binary} must have exactly the manifest #{WINDOWS_MANIFEST}, and it has #{count} manifests" unless count == 1
end

if HOST_OS == :windows
  namespace :package do
    desc "Pack the Windows version in #{PACKAGE_DIR}; run it on Windows, in the x64 Native Tools prompt of Visual Studio"
    task windows: "build:release" do
      directory = package_directory(:windows)
      cp host_binary(:release), directory, verbose: false
      copy_sound_files directory
      pack("windows.zip", directory) do |archive|
        cd(File.dirname(directory), verbose: false) { sh TAR, "-a", "-c", "-f", archive, GAME.fetch(:id) }
      end
    end
  end
end
