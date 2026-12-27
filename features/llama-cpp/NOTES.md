# llama-cpp

## Overview

Local LLMs via `llama-server` in router mode, for offline work. One server on `gs.ports.llama-cpp` serves every model in `models.nix` through the OpenAI API (`/v1/chat/completions`, `/v1/models`); a request names its model by preset name, and the router loads it on demand. Consumers: Open WebUI and `photo-name`.

Sized for the Framework: 32 GB shared between the CPU and the Arc iGPU, about 4 GB of it taken by the desktop. Every layer runs on the GPU (`n-gpu-layers = all`); a layer on the CPU still takes the same RAM, and runs slower. `models-max = 1` keeps one model resident; loading another evicts it. `sleep-idle-seconds` unloads an idle model. `POST /models/unload` with `{"model": "<name>"}` unloads one at once.

`llama-cpp.service` and `llama-models-fetch.service` run at `Nice = 19`, `CPUWeight = 10`, `IOWeight = 10` and `IOSchedulingClass = "idle"`, and the server uses 12 threads, so model loads yield CPU and NVMe I/O to sway and Firefox.

Memory: GPU buffers (weights, KV cache) are not charged to the service's cgroup; only host RAM and page cache are. `MemoryHigh = "8G"` therefore bounds only the page cache of a model load, so the load reclaims its own pages before the desktop's. A model that does not fit drives MemAvailable to about 100 MB, and the desktop stalls for minutes before the kernel OOM killer acts; `OOMScoreAdjust = 1000` makes llama-server the victim. A model should fit with about 4 GB to spare; `qwen4-35b-a3b` is the exception. earlyoom 1.9 cannot guard this: it measures against "user mem total", which excludes GPU buffers and shrinks as the GPU allocates, so its threshold is never reached. `MemoryLow = "6G"` on `user.slice` protects the desktop: without it, a large model pushes sway and Firefox to swap, and keyboard input freezes for up to half a second. `cache-ram = 2048` caps the host-RAM prompt cache (default 8 GiB). The module's `DynamicUser` is replaced by a static `llama-cpp` user so the fetch unit and the server share `/var/lib/llama-cpp`.

The NPU is not used. llama.cpp's OpenVINO backend runs Gemma 4 E4B on it, but in the battery power profile it is slower than the GPU and uses more energy per token.

## Models

`models.nix` pins each model to a Hugging Face commit; a `mirrorOnly` model is mirrored on gs-pi4 but not fetched here. `llama-models-fetch.service` downloads missing files to `/var/lib/llama-cpp/models/<repo>/<file>` after a switch, trying the gs-pi4 model mirror (`https://models.media.georgesleen.com`, see `features/model-mirror`) before Hugging Face. `fetch.nix` builds the manifest and the fetch program for both hosts; `models-fetch.sh` decides what is missing and is unit tested. A partial download stays at `<file>.part` and resumes. Removing a model from `models.nix` does not delete its file.

- `gemma-4-26b-a4b-qat`: Google's quantization-aware-trained Q4_0, better than plain Q4 at the same size, with vision. The default for `photo-name`. At its native 262144 context with `f16` KV cache it uses about 27 GB system-wide (about 3 GB free beside the desktop).
- `gemma-4-26b-a4b-abliterated`: huihui-ai's abliterated QAT build (Q4_K), text only.
- `gemma-4-e4b-qat`: a light fallback (about 5 GB) with vision.
- `mistral-5-nano`: mirror only until this laptop has about 64 GB of RAM. UD-Q4_K_XL (53 GB), with its Q8_0 MTP drafter as `model-draft`.
- `qwen4-35b-a3b`: UD-IQ3_XXS, with vision (`mmproj-BF16.gguf`, 861 MiB). The second split file is only `per_layer_token_embd.weight`, the Engram n-gram table (11.5 GB). `load-mode = mmap` and `lazy-mode = on` keep it on the SSD. With the default load mode, llama.cpp copies the table to RAM on this GPU, and the model does not fit. At 196608 context (offsetting `mmproj-BF16.gguf`) with the MTP head (`blk.40.nextn.*`) it leaves 1.5 to 3 GB of RAM beside the desktop, and `ctx-checkpoints = 4` keeps a long session from using it. To free memory, first remove `spec-type` (2.4 GB), then drop `ctx-size` to 131072 (about 1 GB). The next larger file, UD-IQ4_XS, needs 3.3 GB more.

The default `ctx-size` is 131072 with a `q8_0` KV cache, `parallel = 2`, and `kv-unified = true`. Two slots keep one spare slot for short requests such as session titles without 4-way GPU contention or extra SWA buffers, and `kv-unified` lets one session use the full `ctx-size`. Gemma 4 presets override the KV cache to `f16` because `ggml-vulkan`'s Xe cooperative-matrix Flash Attention prefill shader (`xe_fa_prefill`) supports only `f16`; `q8_0` falls back to a scalar path on Gemma 4's `head_dim = 512` global layers. `qwen4-35b-a3b` keeps `q8_0`, where it stays faster and uses half the KV memory. Hybrid attention keeps the KV cache small: per token, Gemma 4 26B caches only its 5 global layers (about 20 KB in `f16`, 5 GiB at 262144 context) and Qwen 4 only its 10 full-attention layers (about 13 KB in `q8_0`); the sliding-window and recurrent layers have a fixed size.
