# frozen_string_literal: true

MINIAUDIO_VERSION = "0.11.26"
MINIAUDIO_CHECKSUM = "838ba55a21c9142adf7b76bdc4351e5cd8b7ae128f46b25ec25f94ae9969c600"
MINIAUDIO_URL = "https://github.com/mackron/miniaudio/archive/refs/tags/#{MINIAUDIO_VERSION}.tar.gz".freeze
MINIAUDIO_SOURCE_DIR = "#{TOOLS_DIR}/miniaudio-#{MINIAUDIO_VERSION}-source".freeze

namespace :miniaudio do
  desc "Download the pinned miniaudio #{MINIAUDIO_VERSION}; Blood compiles it with src/engine/sdl"
  task :install do
    install_archive MINIAUDIO_URL, MINIAUDIO_CHECKSUM, MINIAUDIO_SOURCE_DIR, "--strip-components=1"
  end
end
