# ollama

## Overview

Local LLMs via Ollama, for offline work.

Sized for the Framework: 32 GB shared RAM, about 8 GB of it taken by the desktop. The 26B-A4B MoE (4B active) fits; the dense 31B is too slow.

`OLLAMA_CONTEXT_LENGTH` is `131072` (measured ~14 GB, 100% GPU, +1 GiB over 32K on Gemma 4 26B with `q8_0` KV cache). `ollama.service` runs at `Nice = 10` / `IOSchedulingClass = "idle"` so big model loads yield CPU and NVMe I/O to sway and Firefox.

## loadModels

Hosts select the inference backend; the default package is CPU-only. QAT: Google's quantization-aware-trained Q4, better than plain Q4 at the same size. `gemma4:e4b` (~5.5 GB) is used by `photo-name` with `num_ctx: 2048` and `keep_alive: 1m`. The abliterated build is a plain Q4_K (18 GB); only one model is resident at a time (OLLAMA_MAX_LOADED_MODELS).
