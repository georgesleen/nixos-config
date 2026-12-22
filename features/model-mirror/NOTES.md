# model-mirror

A second copy of every model in `features/llama-cpp/models.nix`, including the `mirrorOnly` ones, kept on gs-pi4 at `/srv/models/<repo>/<file>`. `model-mirror-fetch` runs daily and 30 minutes after boot, downloads only missing files from Hugging Face at `--limit-rate 4M` with idle CPU and I/O priority, and writes `status.json` (present, total, gib, last_run) to the status page on `gs.ports.model-mirror-status`. The web face (`https://models.media.georgesleen.com`) and the Homepage tile live in the private nixos-pi4 repo.

`/srv/models` is the `models` subvolume of the media drive, created by `btrfs-media-layout` and mounted as an automount outside the media quota. `ExecStartPre` creates the directory as root after `RequiresMountsFor` mounts it; a tmpfiles rule would touch the automount early in boot, before the drive is unlocked.

Removing a model from `models.nix` does not delete its files here.
