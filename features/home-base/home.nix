# Identity of the home-manager user every host carries.
{ user, ... }:

{
  home.homeDirectory = "/home/${user}";
  # Release this home's state was created under; changing it is a migration.
  home.stateVersion = "25.11";
  home.username = user;

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks."*" = {
      addKeysToAgent = "yes";
      identityFile = [
        "~/.ssh/id_mldsa44_ed25519"
        "~/.ssh/id_ed25519"
      ];
    };
  };
}
