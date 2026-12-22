# model-mirror

A second copy of every model in `features/llama-cpp/models.nix`, including the `mirrorOnly` ones, kept on gs-pi4 at `/srv/models/<repo>/<file>`. `model-mirror-fetch` runs every 6 hours and 30 minutes after boot with idle CPU and I/O priority. It copies the models the laptop runs from the laptop's `llama-models-share` over the tailnet at `--limit-rate 20M` and never from Hugging Face, so each file crosses the internet once; only `mirrorOnly` models come from Hugging Face, at `--limit-rate 2M`, and only once every laptop model is present (`deferUpstream`), so the mirror never competes with the laptop for the internet link. A file no source has yet fails the run (exit 1) and is retried next time. Each run writes `status.json` (present, total, gib, last_run) to the status page on `gs.ports.model-mirror-status`. The web face (`https://models.media.georgesleen.com`) and the Homepage tile live in the private nixos-pi4 repo.

`/srv/models` is the `models` subvolume of the media drive, created by `btrfs-media-layout` and mounted as an automount outside the media quota. `ExecStartPre` creates the directory as root after `RequiresMountsFor` mounts it; a tmpfiles rule would touch the automount early in boot, before the drive is unlocked.

Removing a model from `models.nix` does not delete its files here.
