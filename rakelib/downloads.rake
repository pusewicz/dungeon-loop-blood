# frozen_string_literal: true

require "digest"
require "open-uri"

TAR = HOST_OS == :windows ? "#{ENV.fetch("SystemRoot")}/System32/tar.exe" : "tar"

def unpack_archive(archive, directory, *tar_flags)
  if archive.end_with?(".7z") && system("7z", "i", out: File::NULL, err: File::NULL)
    sh "7z", "x", "-y", "-bso0", "-o#{directory}", archive
  else
    sh TAR, "-xf", archive, "-C", directory, *tar_flags
  end
end

def install_archive(url, checksum, target, *tar_flags)
  return if File.directory?(target)

  archive = "#{target}#{url[/\.(tar\.gz|zip|7z)\z/]}"
  staged = "#{target}.staged"
  mkdir_p File.dirname(target), verbose: false
  puts "Downloading #{url}"
  URI(url).open("rb") { |response| IO.copy_stream(response, archive) }
  if Digest::SHA256.file(archive).hexdigest != checksum
    rm archive, verbose: false
    abort "The checksum of #{url} is wrong"
  end
  rm_rf staged, verbose: false
  mkdir_p staged, verbose: false
  unpack_archive archive, staged, *tar_flags
  mv staged, target, verbose: false
  rm archive, verbose: false
end
