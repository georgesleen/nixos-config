# iphone-tether

USB tethering from an iPhone. The kernel `ipheth` driver carries the traffic.
The iPhone gives the link a carrier only after the host completes a lockdown
handshake with it through `usbmuxd`. A hung `usbmuxd` therefore leaves the
interface `NO-CARRIER` even though `ipheth` binds.

## Routing

The `iphone-usb` NetworkManager profile matches any `ipheth` interface and
connects automatically. Its route metric (700) is above Wi-Fi (600), so USB is
a fallback. NetworkManager's connectivity check demotes a Wi-Fi route that has
no internet, and then USB carries the traffic.

## usbmuxd hang

`usbmuxd` (1.1.1, git 2025-12-06) can wedge. In the wedged state:

- `idevice_id -l` prints "Unable to retrieve device list".
- Each plug-in logs `Could not connect to lockdownd ..., lockdown error -8`
  (`LOCKDOWN_E_MUX_ERROR`).
- The daemon uses CPU steadily and ignores SIGTERM. `KillMode=mixed` with
  `TimeoutStopSec=10s` lets systemd SIGKILL it.

The one recorded wedge started at a plug-in where the device disappeared in
the same second it connected. That plug-in logged `lockdown error -256` and
`Cannot find device entry while removing USB device`. This points to a race
in usbmuxd between device removal and the preflight worker. No fix is known
upstream; usbmuxd issue #233 shows the same removal message.

`usbmuxd-health` is the healer. udev starts it on each iPhone plug-in. If
`usbmuxd` does not list every attached iPhone within 30 s, the healer logs
the daemon's per-thread state, kernel stacks and `eu-stack` output, then
restarts it. Read that output with `journalctl -u usbmuxd-health` to find
where the daemon hangs (a futex wait means a deadlock; a running thread
means a spin).
