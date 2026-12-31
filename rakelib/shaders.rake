# frozen_string_literal: true

SLANG_VERSION = "2026.24.2"
SLANG_CHECKSUMS = {
  "linux-aarch64" => "baed51d976d78514d89d1715cc5a6420ac1b4374d909c3f4326558cd5dd3d830",
  "linux-x86_64" => "3f44ec49175057f46ec4391d632c0ee32088e44c84b621694f744684cf39bafc",
  "macos-aarch64" => "e32ec16326f23a1fe707d8006c185497f74e85075645ecf87c628d7d7b1f362f",
  "windows-x86_64" => "fb138ece3d9d67ecd34006a19cd08e60e089e3bbe2fab6949f6ae7f09bada757"
}.freeze
SLANG_ARCHIVE = HOST_OS == :windows ? "zip" : "tar.gz"
SLANG_DIR = "#{TOOLS_DIR}/slang-#{SLANG_VERSION}-#{HOST_PLATFORM}".freeze
SLANG_COMPILER = "#{SLANG_DIR}/bin/slangc#{EXECUTABLE_SUFFIX}".freeze

SHADER_SOURCE_DIR = "src/passes/shaders"
SHADER_SOURCES = FileList["#{SHADER_SOURCE_DIR}/*.{vert,frag}.slang"]
SHADER_STAGES = {
  ".vert" => ["vertex", %w[-stage vertex -entry vertex_main]],
  ".frag" => ["fragment", %w[-stage fragment -entry fragment_main]]
}.freeze
SHADER_TARGETS = {
  "msl" => %w[-target metal],
  "spv" => %w[-target spirv -profile spirv_1_3]
}.freeze
SHADER_EXTENSION = HOST_OS == :macos ? "msl" : "spv"
SHADER_FLAGS = %w[-fvk-use-entrypoint-name -matrix-layout-column-major -warnings-as-errors all].freeze

def compile_shader(source)
  stage = SHADER_STAGES.fetch(source.pathmap("%n").pathmap("%x")).last
  needed = [*SHADER_SOURCES, *FileList["#{SHADER_SOURCE_DIR}/*.slang"], SLANG_COMPILER, "rakelib/shaders.rake"].uniq
  SHADER_TARGETS.each do |extension, target|
    output = source.pathmap("#{GENERATED_DIR}/%n.#{extension}")
    next if uptodate?(output, needed)

    abort "The shader compiler is missing. Run `rake setup`" unless File.exist?(SLANG_COMPILER)
    mkdir_p GENERATED_DIR, verbose: false
    sh SLANG_COMPILER, source, "-o", output, *stage, *target, *SHADER_FLAGS
  end
  source.pathmap("#{GENERATED_DIR}/%n.#{SHADER_EXTENSION}")
end

def shader_procedure(source)
  name = source.pathmap("%n")
  "#{name.pathmap("%n")}_#{SHADER_STAGES.fetch(name.pathmap("%x")).first}_shader"
end

namespace :slang do
  desc "Install the pinned slangc #{SLANG_VERSION}"
  task :install do
    checksum = SLANG_CHECKSUMS.fetch(HOST_MACHINE) { abort "Slang has no pinned release for #{HOST_MACHINE}" }
    name = "slang-#{SLANG_VERSION}-#{HOST_MACHINE}.#{SLANG_ARCHIVE}"
    install_archive "https://github.com/shader-slang/slang/releases/download/v#{SLANG_VERSION}/#{name}",
                    checksum, SLANG_DIR
  end
end
