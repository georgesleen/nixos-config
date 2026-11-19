# Photo naming and search over ~/Media. See NOTES.md.

{ pkgs, ... }:

{
  environment.systemPackages = [
    pkgs.photo-name
    pkgs.rclip
  ];
}
