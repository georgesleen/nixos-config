# Memory pressure handling: compressed swap in RAM and systemd-oomd watching the user session.
{ ... }:
{
  # Higher priority than any disk swap, so pages go to zram first.
  zramSwap.enable = true;
  systemd.oomd = {
    enable = true;
    enableRootSlice = true;
    enableUserSlices = true;
  };
}
