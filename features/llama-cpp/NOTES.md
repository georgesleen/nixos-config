# llama-cpp

## Overview

Local LLMs via `llama-server` in router mode, for offline work. One server on `gs.ports.llama-cpp` serves every model in `models.nix` through the OpenAI API (`/v1/chat/completions`, `/v1/models`); a request names its model by preset name, and the router loads it on demand. Consumers: Open WebUI and `photo-name`.

Sized for the Framework: 32 GB shared between the CPU and the Arc iGPU, about 4 GB of it taken by the desktop. Every layer runs on the GPU (`n-gpu-layers = all`); a layer on the CPU still takes the same RAM, and runs slower. `models-max = 1` keeps one model resident; loading another evicts it. `sleep-idle-seconds` unloads an idle model. `POST /models/unload` with `{"model": "<name>"}` unloads one at once.

`llama-cpp.service` and `llama-models-fetch.service` run at `Nice = 19`, `CPUWeight = 10`, `IOWeight = 10` and `IOSchedulingClass = "idle"`, and the server uses 12 threads, so model loads yield CPU and NVMe I/O to sway and Firefox.

Memory: GPU buffers (weights, KV cache) are not charged to the service's cgroup; only host RAM and page cache are. `MemoryHigh = "8G"` therefore bounds only the page cache of a model load, so the load reclaims its own pages before the desktop's. A model that does not fit drives MemAvailable to about 100 MB, and the desktop stalls for minutes before the kernel OOM killer acts; `OOMScoreAdjust = 1000` makes llama-server the victim. A model must fit with about 4 GB to spare. earlyoom 1.9 cannot guard this: it measures against "user mem total", which excludes GPU buffers and shrinks as the GPU allocates, so its threshold is never reached. `cache-ram = 2048` caps the host-RAM prompt cache (default 8 GiB). The module's `DynamicUser` is replaced by a static `llama-cpp` user so the fetch unit and the server share `/var/lib/llama-cpp`.

The NPU is not used. llama.cpp's OpenVINO backend runs Gemma 4 E4B on it, but in the battery power profile it is slower than the GPU and uses more energy per token.

## Models

`models.nix` pins each model to a Hugging Face commit; a `mirrorOnly` model is mirrored on gs-pi4 but not fetched here. `llama-models-fetch.service` downloads missing files to `/var/lib/llama-cpp/models/<repo>/<file>` after a switch, trying the gs-pi4 model mirror (`https://models.media.georgesleen.com`, see `features/model-mirror`) before Hugging Face. `fetch.nix` builds the manifest and the fetch program for both hosts; `models-fetch.sh` decides what is missing and is unit tested. A partial download stays at `<file>.part` and resumes. Removing a model from `models.nix` does not delete its file.

- `gemma-4-26b-a4b-qat`: Google's quantization-aware-trained Q4_0, better than plain Q4 at the same size, with vision. The default for `photo-name`. At its native 262144 context it peaks at about 24 GB used system-wide.
- `gemma-4-26b-a4b-abliterated`: huihui-ai's abliterated QAT build (Q4_K), text only.
- `gemma-4-e4b-qat`: a light fallback (about 5 GB) with vision.
- `qwen3.8-27b`: the dense reasoning model. Generation is bound by memory bandwidth (about 3 tok/s). At 131072 context it left 2 GB of RAM, so it runs at 65536. Its GGUF carries the MTP head (`blk.64.nextn.*`), which `spec-type = draft-mtp` uses to draft tokens.
- `mistral-5-nano`: mirror only until this laptop has about 64 GB of RAM. UD-Q4_K_XL (53 GB), with its Q8_0 MTP drafter as `model-draft`.
- `qwen4-35b-a3b`: mirror only: the GPU part needs about 28 GB with the desktop, and loading it froze the desktop until the OOM killer. UD-IQ4_XS. The second split file is only `per_layer_token_embd.weight`, the Engram n-gram table (11.5 GB). `override-tensor = per_layer_token_embd=CPU` keeps it memory-mapped on the CPU side, so the kernel pages in the rows a token needs and can drop them under memory pressure; the 20.5 GB main file goes to the GPU. The main file carries the MTP head (`blk.40.nextn.*`). Ollama 0.40.22 had no such placement: it loaded 33 GB, split 42% CPU / 58% GPU, and pushed the desktop into swap.

The default `ctx-size` is 131072 with a `q8_0` KV cache. Hybrid attention keeps the KV cache small: per token, Gemma 4 26B caches only its 5 global layers (about 11 KB) and Qwen 4 only its 11 full-attention layers (about 12 KB); the sliding-window and recurrent layers have a fixed size. Qwen 3.8 27B caches 16 layers (about 35 KB per token).
