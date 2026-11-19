# Rename photos and videos to YYYY-MM-DD_description.ext. See NOTES.md.

{
  exiftool,
  ffmpeg-headless,
  imagemagick,
  lib,
  python3,
  writeShellApplication,
}:

writeShellApplication {
  meta = {
    description = "Rename photos and videos by date and a vision model's description";
    mainProgram = "photo-name";
    platforms = lib.platforms.linux;
  };
  name = "photo-name";
  runtimeInputs = [
    exiftool
    ffmpeg-headless
    imagemagick
  ];
  text = ''exec ${python3}/bin/python3 -I ${./photo-name.py} "$@"'';
}
