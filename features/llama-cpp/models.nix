# GGUF models served by the llama-server router, one preset each.
#
# `repo` and `rev` pin a Hugging Face commit. `model` is the main GGUF (the
# first part of a split), `files` lists further parts, and `settings` holds
# llama-server flags for this model only. A `mirrorOnly` model is kept on the
# gs-pi4 model mirror but not on this host.
let
  gemmaSettings = {
    # Vulkan xe_fa_prefill supports only f16 KV; q8_0 falls back to a slow scalar path on head_dim=512.
    cache-type-k = "f16";
    cache-type-v = "f16";
    temp = 1.0;
    top-k = 64;
    top-p = 0.95;
  };
in
{
  "gemma-4-26b-a4b-qat" = {
    repo = "google/gemma-4-26B-A4B-it-qat-q4_0-gguf";
    rev = "d1c082be9cf3c8a514acf63b8761f4b41935842e";
    model = "gemma-4-26B_q4_0-it.gguf";
    mmproj = "gemma-4-26B-it-mmproj.gguf";
    settings = gemmaSettings // {
      ctx-size = 262144;
    };
  };
  "gemma-4-26b-a4b-abliterated" = {
    repo = "huihui-ai/Huihui-gemma-4-26B-A4B-it-qat-q4_0-unquantized-abliterated-GGUF";
    rev = "6cd6fd4d423acb18e05f1f808958d14db5226ac1";
    model = "Huihui-gemma-4-26B-A4B-it-qat-q4_0-unquantized-abliterated-Q4_K.gguf";
    settings = gemmaSettings // {
      ctx-size = 262144;
    };
  };
  "gemma-4-e4b-qat" = {
    repo = "google/gemma-4-E4B-it-qat-q4_0-gguf";
    rev = "4b4a2c1d584be7264f87aac328a1bc739ce81b6c";
    model = "gemma-4-E4B_q4_0-it.gguf";
    mmproj = "gemma-4-E4B-it-mmproj.gguf";
    settings = gemmaSettings // {
      ctx-size = 131072;
    };
  };
  "mistral-5-nano" = {
    repo = "unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF";
    rev = "230bd63684ec5070de38c6feecec8ce2767de429";
    model = "UD-Q4_K_XL/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00001-of-00002.gguf";
    files = [ "UD-Q4_K_XL/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00002-of-00002.gguf" ];
    mmproj = "mmproj-F16.gguf";
    draft = "mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf";
    # Needs about 64 GB of RAM.
    mirrorOnly = true;
    settings.spec-type = "draft-mtp";
  };
  "muse-glimmer-1.5-30b" = {
    repo = "unsloth/Muse-Glimmer-1.5-30B-GGUF";
    rev = "3fd47b689ebdc2e160b537717cae869a85e1811a";
    model = "Muse-Glimmer-1.5-30B-UD-Q4_K_XL.gguf";
    mmproj = "mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf";
    draft = "dflash-Muse-Glimmer-1.5-30B-Q4_K_M.gguf";
    settings = {
      ctx-size = 131072;
      spec-draft-n-max = 15;
      spec-type = "draft-dflash2";
      temp = 1.0;
      top-k = 64;
      top-p = 0.95;
    };
  };
  "qwen4-35b-a3b" = {
    repo = "unsloth/Qwen4-35B-A3B-GGUF";
    rev = "3260a77d6f04ad2a5b227b1915b6a1d148140fad";
    model = "UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf";
    files = [ "UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00002-of-00002.gguf" ];
    mmproj = "mmproj-BF16.gguf";
    settings = {
      ctx-size = 196608;
      # The Engram table stays on the SSD: read a few rows per token.
      lazy-mode = "on";
      load-mode = "mmap";
      override-tensor = "per_layer_token_embd=CPU";
      # Each extra slot takes about 0.6 GB.
      parallel = 1;
      spec-type = "draft-mtp";
      temp = 0.6;
      top-k = 20;
      top-p = 0.95;
    };
  };
}
