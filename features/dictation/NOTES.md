# dictation

Hold Escape (F13 in the sway keymap), speak, release. Sway runs `voxtype record start` and `stop`. Voxtype sends the recording to `whisper-npu` and pastes the transcript with Ctrl+Shift+V (kitty maps Shift+Insert to the primary selection), then restores the clipboard. Typing it with wtype would press Enter at each newline and send a chat message early.

There is no LLM cleanup pass. Whisper already punctuates and capitalizes; a Qwen3 cleanup on the NPU fixed few mis-heard terms, sometimes dropped or replaced the speaker's words, and added 1 to 3 s and several GB of resident memory. It is in git history before its removal.

## whisper-npu

An OpenAI-compatible `/v1/audio/transcriptions` server (`whisper-npu.py`) that runs Whisper large-v3-turbo int8 through OpenVINO GenAI on the NPU. It is socket-activated by `whisper-npu.socket` on first dictation and exits after `WHISPER_IDLE_SECONDS` (5 minutes) of inactivity so the process releases all RAM and NPU buffers when unused. The model is pinned per file to one Hugging Face revision in `home.nix`.

OpenVINO compiles the model for the NPU on first load, which takes about three minutes; later loads read `~/.cache/whisper-npu` and take about one second.

Device choice: on this laptop, turbo transcribes 11 s of speech in about 0.4 s on the NPU, 0.2 s on the Arc B390 and 3 s on the CPU. The NPU leaves the GPU to Ollama and draws less power.

## Workarounds

- `home.nix` `whisper.mode = "remote"`: Voxtype has an OpenVINO engine, but nixpkgs builds it without the `openvino-whisper` feature (its pinned openvino-genai fork cannot be vendored; see the cargoPatches comment in the voxtype package), and its OpenVINO model list has no large-v3-turbo. The local server stands in for that engine.
- `whisper-npu.py` ignores the `prompt` field: OpenVINO GenAI 2026.4 fails any NPU request with `initial_prompt` or `hotwords` (`Check '*roi_end <= *max_dim' failed`), so Voxtype has no `initial_prompt`.
- `whisper-npu.py` builds a fresh `WhisperGenerationConfig` per request: keyword options given to `generate()` persist in the pipeline, so one failed request broke every later one until a restart.
- `home.nix` `HOME=%C/whisper-npu`: OpenVINO creates `~/intel` (`openvino_ga_cid`, `stats`) on load. Pinning `HOME` on `whisper-npu.service` confines it to `~/.cache/whisper-npu/intel` so it never clutters `~/`.
