# dictation

Hold Escape (F13 in the sway keymap), speak, release. Sway runs `voxtype record start` and `stop`. Voxtype sends the recording to `whisper-npu`, pipes the transcript through `dictation-cleanup`, then pastes the text with Ctrl+Shift+V (kitty maps Shift+Insert to the primary selection) and restores the clipboard. Typing it with wtype would press Enter at each newline and send a chat message early. When cleanup fails or times out, Voxtype pastes the raw transcript. The server also rejects output that is mostly not the speaker's words (a copied example) or drops most of them, so Voxtype pastes the raw transcript then too.

The server keeps the last 3 cleaned dictations from the past 10 minutes, in memory only, and adds them to the system prompt so earlier words help it recognize mis-heard terms.

Ctrl+Escape is command mode: Voxtype's `command` profile sends the transcript to `/command`, which returns one shell command. It is pasted, never run, so the user reviews it before pressing Enter. The model drafts a command; when tldr has a page for its tool (`<tool>-<subcommand>` first, then `<tool>`, Linux before common), a second pass corrects the draft against that page's examples.

## whisper-npu

An OpenAI-compatible `/v1/audio/transcriptions` server (`whisper-npu.py`) that runs Whisper large-v3-turbo int8 through OpenVINO GenAI on the NPU. It keeps the model loaded. The model is pinned per file to one Hugging Face revision in `home.nix`.

OpenVINO compiles the model for the NPU on first load, which takes about three minutes; later loads read `~/.cache/whisper-npu` and take about one second.

Device choice: on this laptop, turbo transcribes 11 s of speech in about 0.4 s on the NPU, 0.2 s on the Arc B390 and 3 s on the CPU. The NPU leaves the GPU to Ollama and draws less power.

## dictation-cleanup

`dictation-cleanup.py` serves `POST /cleanup` (plain text in and out) with Qwen3-8B int4-cw on the NPU. A system prompt plus three worked examples makes it remove fillers, keep only self-corrected wording, fix technical terms and format spoken lists; with rules alone, small models left most fillers and jargon in place. Output much longer than the transcript is rejected (422), which catches the model answering a dictated question.

Only symmetric channel-wise ("-cw-ov") int4 builds run on the NPU; asymmetric Qwen3 builds fail to compile or emit garbage. `MAX_PROMPT_LEN` is 1024: the system prompt, examples and recent-dictation context take up to about 650 tokens and a 60 s recording about 250. A longer prompt fails in the pipeline and returns 500, and Voxtype pastes the raw transcript. A sentence takes about 1.5 s; Qwen3-4B on the GPU is about twice as fast with weaker cleanup (benchmark: `notes/dictation/cleanup-llm.md`).

## Workarounds

- `home.nix` `whisper.mode = "remote"`: Voxtype has an OpenVINO engine, but nixpkgs builds it without the `openvino-whisper` feature (its pinned openvino-genai fork cannot be vendored; see the cargoPatches comment in the voxtype package), and its OpenVINO model list has no large-v3-turbo. The local server stands in for that engine.
- `whisper-npu.py` ignores the `prompt` field: OpenVINO GenAI 2026.4 fails any NPU request with `initial_prompt` or `hotwords` (`Check '*roi_end <= *max_dim' failed`), so Voxtype has no `initial_prompt`.
- `whisper-npu.py` builds a fresh `WhisperGenerationConfig` per request: keyword options given to `generate()` persist in the pipeline, so one failed request broke every later one until a restart.
- `dictation-cleanup.py` does not count tokens: in OpenVINO GenAI 2026.4 from nixpkgs, `Tokenizer.encode()` returns an `ov::Tensor` that Python cannot receive (`Unregistered type : ov::Tensor`). The pipeline enforces `MAX_PROMPT_LEN` itself, and the response budget is estimated from characters.
- `home.nix` `services.voxtype.environment.PATH`: Voxtype runs `output.post_process.command` with `sh -c`, but the Home Manager module sets the service PATH to coreutils and which only, so the command failed to spawn and every transcript was typed uncleaned. The later `PATH=` assignment in the unit overrides the module's.
