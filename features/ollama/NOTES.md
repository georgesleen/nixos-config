# ollama

## Overview

Local LLMs via Ollama, for offline work.

Sized for the Framework: 32 GB shared RAM, about 8 GB of it taken by the desktop. The 26B-A4B MoE (4B active) fits; the dense 31B is too slow.

`OLLAMA_CONTEXT_LENGTH` is `131072` (measured ~14 GB, 100% GPU, +1 GiB over 32K on Gemma 4 26B with `q8_0` KV cache). `ollama.service` runs at `Nice = 19` / `CPUWeight = 10` / `IOWeight = 10` / `IOSchedulingClass = "idle"` with `OLLAMA_NUM_THREAD = 12` so big model loads and background `photo-name` runs yield CPU and NVMe I/O to sway and Firefox.

## loadModels

Hosts select the inference backend; the default package is CPU-only. QAT: Google's quantization-aware-trained Q4, better than plain Q4 at the same size (`gemma4:26b-a4b-it-qat` is also used by `photo-name` with `num_ctx: 2048` and `keep_alive: 1m`). `gemma4:e4b` (~5.5 GB) is kept as a lighter fallback. `qwen3.8:27b-mtp-q4_K_M` (18 GB) is the dense reasoning model; its multi-token-prediction head drafts tokens to offset the dense decode cost. `qwen4:35b-a3b` (Q4_K_M, 36 GB download) includes an Engram per-layer token-embedding table that is read sparsely, so the resident set is smaller than the file. The abliterated build is a plain Q4_K (18 GB); only one model is resident at a time (OLLAMA_MAX_LOADED_MODELS).
