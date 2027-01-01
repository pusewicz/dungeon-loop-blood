# frozen_string_literal: true

GENERATED_DIR = "#{BUILD_DIR}/generated".freeze
EMBEDDED_ASSETS = "src/view/embedded.blood"
EMBEDDED_SHADERS = "src/passes/embedded.blood"
ATLAS_FILE = "assets/atlas.png"
EMBEDDED_PART_BYTES = 4096

def blood_bytes(path)
  "b\"#{File.binread(path).each_byte.map { |byte| format('\\x%02x', byte) }.join}\".to_vec()"
end

def blood_file(procedure, path)
  parts = File.binread(path).bytes.each_slice(EMBEDDED_PART_BYTES).map { |part| part.map { |byte| format('\\x%02x', byte) }.join }
  procedures = parts.each_with_index.map { |part, index| "priv fn #{procedure}_#{index}(mut file: Vec<u8>) { file.append_copy(b\"#{part}\") }\n\n" }
  calls = parts.each_index.map { |index| "  #{procedure}_#{index}(mut file)\n" }
  "#{procedures.join}pub fn #{procedure}() -> Vec<u8> {\n  let file: Vec<u8> = Vec.with_capacity(#{File.size(path)})\n#{calls.join}  file\n}\n\n"
end

def embedded_assets_text
  sounds = Dir["assets/sounds/*.wav"].sort.to_h { |path| [path.delete_prefix("assets/"), path] }
  procedures = sounds.keys.to_h { |name| [name, "sound_#{File.basename(name, ".*")}"] }
  files = sounds.map { |name, path| blood_file(procedures.fetch(name), path) }
  cases = procedures.map { |name, procedure| "    #{name.dump} => #{procedure}()\n" }
  "namespace view\n\n#{blood_file("atlas_file", ATLAS_FILE)}#{files.join}" \
    "pub fn sound_file(name: str) -> Vec<u8> {\n  match name {\n#{cases.join}    _ => []\n  }\n}\n"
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
