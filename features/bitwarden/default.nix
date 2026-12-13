# System-level Bitwarden package so polkitd picks up com.bitwarden.Bitwarden.policy
# for biometric unlock via fprintd.
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.bitwarden-desktop ];
}
