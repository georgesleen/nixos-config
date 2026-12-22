# llama-cpp

## Overview

Local LLMs via `llama-server` in router mode, for offline work. One server on `gs.ports.llama-cpp` serves every model in `models.nix` through the OpenAI API (`/v1/chat/completions`, `/v1/models`); a request names its model by preset name, and the router loads it on demand. Consumers: Open WebUI, `claude-local` (via claude-proxy) and `photo-name`.

Sized for the Framework: 32 GB shared RAM, about 8 GB of it taken by the desktop. `models-max = 1` keeps one model resident; loading another evicts it. `sleep-idle-seconds` unloads an idle model. `POST /models/unload` with `{"model": "<name>"}` unloads one at once.

`llama-cpp.service` and `llama-models-fetch.service` run at `Nice = 19`, `CPUWeight = 10`, `IOWeight = 10` and `IOSchedulingClass = "idle"`, and the server uses 12 threads, so model loads yield CPU and NVMe I/O to sway and Firefox. The module's `DynamicUser` is replaced by a static `llama-cpp` user so the fetch unit and the server share `/var/lib/llama-cpp`.

## Models

`models.nix` pins each model to a Hugging Face commit; a `mirrorOnly` model is mirrored on gs-pi4 but not fetched here. `llama-models-fetch.service` downloads missing files to `/var/lib/llama-cpp/models/<repo>/<file>` after a switch, trying the gs-pi4 model mirror (`https://models.media.georgesleen.com`, see `features/model-mirror`) before Hugging Face. `fetch.nix` builds the manifest and the fetch program for both hosts; `models-fetch.sh` decides what is missing and is unit tested. A partial download stays at `<file>.part` and resumes. Removing a model from `models.nix` does not delete its file.

- `gemma-4-26b-a4b-qat`: Google's quantization-aware-trained Q4_0, better than plain Q4 at the same size, with vision. The default for `photo-name`.
- `gemma-4-26b-a4b-abliterated`: huihui-ai's abliterated QAT build (Q4_K), text only.
- `gemma-4-e4b-qat`: a light fallback (about 5 GB) with vision.
- `qwen3.8-27b`: the dense reasoning model. Its GGUF carries the MTP head (`blk.64.nextn.*`), which `spec-type = draft-mtp` uses to draft tokens.
- `mistral-5-nano`: mirror only until this laptop has about 64 GB of RAM. UD-Q4_K_XL (53 GB), with its Q8_0 MTP drafter as `model-draft`.
- `qwen4-35b-a3b`: UD-IQ4_XS. The second split file is only `per_layer_token_embd.weight`, the Engram n-gram table (11.5 GB). `override-tensor = per_layer_token_embd=CPU` keeps it memory-mapped on the CPU side, so the kernel pages in the rows a token needs and can drop them under memory pressure; the 20.5 GB main file goes to the GPU. The main file carries the MTP head (`blk.40.nextn.*`). Ollama 0.40.22 had no such placement: it loaded 33 GB, split 42% CPU / 58% GPU, and pushed the desktop into swap.

`ctx-size = 131072` with a `q8_0` KV cache costs about 1 GiB over 32K on Gemma 4 26B, because Gemma 4 and Qwen 4 use hybrid attention.
