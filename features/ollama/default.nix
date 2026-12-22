# Local LLMs via Ollama, for offline work. See NOTES.md.

{ ... }:

{
  services.ollama = {
    enable = true;
    environmentVariables = {
      # Ollama's own default num_ctx is far too small for an agent's system
      # prompt; Gemma 4 and Qwen 4 hybrid attention keep 128K cheap in RAM.
      OLLAMA_CONTEXT_LENGTH = "131072";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KEEP_ALIVE = "30m";
      # Roughly halves KV-cache memory at a negligible quality cost.
      OLLAMA_KV_CACHE_TYPE = "q8_0";
      OLLAMA_MAX_LOADED_MODELS = "1";
      # Leave CPU threads free for sway/Wayland input during model load and inference.
      OLLAMA_NUM_THREAD = "12";
    };
    # Hosts select the inference backend; the default package is CPU-only.
    loadModels = [
      "gemma4:26b-a4b-it-qat"
      "gemma4:e4b"
      "huihui_ai/gemma-4-abliterated:26b"
      "qwen3.8:27b-mtp-q4_K_M"
      "qwen4:35b-a3b"
    ];
  };
  # Yield CPU and NVMe I/O to interactive desktop apps (sway, Firefox) during
  # big model loads and swap activity.
  systemd.services.ollama.serviceConfig = {
    CPUWeight = 10;
    IOSchedulingClass = "idle";
    IOWeight = 10;
    Nice = 19;
  };
}
