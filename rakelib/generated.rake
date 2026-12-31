# frozen_string_literal: true

GENERATED_DIR = "#{BUILD_DIR}/generated".freeze
EMBEDDED_ASSETS = "src/view/embedded.blood"
EMBEDDED_SHADERS = "src/passes/embedded.blood"
ATLAS_FILE = "assets/atlas.png"
SOUND_FILES = FileList["assets/sounds/*.wav"]

def blood_bytes(path)
  "b\"#{File.binread(path).each_byte.map { |byte| format('\\x%02x', byte) }.join}\".to_vec()"
end

def embedded_assets_text
  sounds = SOUND_FILES.sort.map { |path| "    #{path.delete_prefix("assets/").dump} => #{blood_bytes(path)}\n" }
  "namespace view\n\n" \
    "pub fn atlas_file() -> Vec<u8> { #{blood_bytes(ATLAS_FILE)} }\n\n" \
    "pub fn sound_file(name: str) -> Vec<u8> {\n  match name {\n#{sounds.join}    _ => []\n  }\n}\n"
end

def embedded_shaders_text
  procedures = SHADER_SOURCES.sort.map do |source|
    "pub fn #{shader_procedure(source)}() -> Vec<u8> { #{blood_bytes(compile_shader(source))} }\n"
  end
  "namespace passes\n\n#{procedures.join("\n")}"
end

desc "Write the names, the commit, the assets and the shaders as Blood sources"
task generate: :info do
  write_changed EMBEDDED_ASSETS, embedded_assets_text
  write_changed EMBEDDED_SHADERS, embedded_shaders_text
end
