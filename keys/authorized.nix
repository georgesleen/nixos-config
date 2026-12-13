# George's SSH public keys, one per device, authorized on every host here.
#
# Single source of truth: gs-pi4 and gs-server read this list directly, and
# both OpenWrt images render it into /etc/dropbear/authorized_keys at build
# time. Adding a device is one line here; the literal used to be copy-pasted
# into four files, where forgetting one is a silent lockout discovered only
# when that host is the one you need.
#
# The NixOS hosts use standalone PQ age keys in /var/lib/sops-nix/key.txt for
# sops-nix (not derived from SSH keys). OpenWrt Dropbear images filter out
# ssh-mldsa* entries since Dropbear does not support ML-DSA yet.
#
# A new key reaches the NixOS hosts on their next `nixos-rebuild switch`, but
# the OpenWrt pair only on a clean reflash. Append it live to
# /etc/dropbear/authorized_keys there as well, or the repo and the running
# router disagree until the next flash.
[
  "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAaS+8G/27fkU28MHXfy5Is5Yd3dJbb/g8DVuY/rgZ4sN9rU1HLgDFzls8RYnmizfIQvcI41TPYk1UwXP1cJP1Fr8C0NibynsyjcERnPA0c/ubMds4uqW4Thfd+XjG2ByQTQXif8q89Z5IqnAdmsPAXgKUtgXAJFg6n4rdCn+AYu+YBGmZZH3cH+BsA37KK4TNob57RAXkqWCXE3on9bKbSPT0778wGxW9SZwbXffKf8toEggDZkI6sJeMQBnyZV/u9fi6ihG616AzOHyJP1ppiaAeHhG7opDnQi8xCs76QS8Td6G4PO/zFf5V1QMVolDktFxNLknSZPNhOMb9u2uTNR4iS3KxBdXxBN7OjJFe6zxX1yxSoOUUUvevaSiJaaTDLj96F2Lv5I2swi7c1uVTQrV1hGqqnaOo83y4VUNoJX3uAi01iHiTD1dusjjWmEzWSl4TA5mn+Q1zg9y7lIUfE5wBBhTuje5ANKmfSoZdtVK9+rM0G1G23/1ALqr2aGuSzjfNxhS1Vxe0R8HgJ2MwZ2drAGegYIGk6dsm4zhYYbUUl0djLVTEjDuqxI8z48RkVqRjM2wEqXkF6KZ4D8+4u2/E13US0fYjWKkELfrqoyTGuLRsBJXDIV+5L4Oh7I8/ZF7LwQPxWPXjogaeZ6i2GnrL0Vv4zuJt/Ck/QsFv3CBtY+XlQPGpT5wfNj0G1HPCCV2EKlz46bhgi15Xbi0QnK0zEX1DSDyDcMtBIqXjGy9cfyixi/vKMG9adKZtbH0HFgXFCkKl+YkcEKLxP5zNSCPnegwg1dKrPH41ew0HZuGW/1/4GiS2FxkTqx3/RHgyTOQx2p/x4EKydEOprcHr0wU3tvv9WjgfU7ZCC+Sz3Sno+K/viqMroFIzCO/rIZpupi3q0S2aQjF0DyjOgAzbdk2zM5+0p39L/C9XSoSgli2QGKBa/NEbDWzt3kFLyQ/3AVAHydTY8tFYQNmoZIkbgn/j+Hr9c3Zuaj6wXCR4kcmol3+OlUD1L+we3wnu4vEhDSWkmhx2G+qxxHB0ZwQoTKWxVqR14fjYofXmdCQUO/Dmp8/A8RJyelno/uI+UW79CyBm4HTLxFYdoPdfWU0Zu39JwGBQ5FgpDiwNfBVHzRMVKDbQJ2ga9Uvh3lzD+iw+ZWW6TbUlmDx+T4vapplmYQDJ7HPojC6BaJEH8S0zIvhEfMVyTmDCZYrbhjJI9fN20rmSE0mwABZJhuukH+/quRatKn8sXuaKaHuwy9Nyxmoo9YPLtGf9hGdqfcWMFJb8lXsyZbZOhBrZMWgvCZwyFA7o1j6o5KMpYJQmMwGR340g45DPR29WG3jgtTQZSEVkYONkhmq1DDmYhpnhF4/+5shWFHW4V5b6FycwkIiU8EUcp03cwjEpe0FrSw4BOKAkQLyRIybvRXE0QwgMKclpApjXGiQoLxa7NH1JDYZRYkLlI45X5lqd9hWe20JH+V/bQKEG/DuRyC0TApbrMCILDdptzioRI851JzfuYIRsbNS1qJd7xyvKl6ufw473B3TNcD6NO/UND2tDspbRLy+//b6LAppAK5z61FlnM/WnU9GnG29JF3rNnxqijKXFY+VqBOvTko5e011HIE8AT0A3Xe25i3PjgEtPslu42Nh0wiCnl8qi57EbNcQx45065DiXSjzb2FH4EuBtlFDsDkNLheUL2PnkW19mcm3Ik1CGhJ/Ax0/YWQ/otnyqJNYP0IKEsxw16BzQD9fS4gnOjVLdzUM7q/FVG78vDKzEjaWxEbXS8tiq1XTWJ4QkfCn0fudv george-sleen@gs-framework-13-pro"
  "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDS8y5OdyR6OIy91fTAzt2GHg+aqm9H5F2l+G9/aWFJF george-sleen@GS-ThinkPad-T480s"
]
