# Push-to-talk dictation transcribed on the Intel NPU. See NOTES.md.

{ ... }:

{
  # Level Zero driver for the NPU, which OpenVINO loads at run time.
  hardware.cpu.intel.npu.enable = true;
  gs.ports.dictation-cleanup = 8179;
  gs.ports.whisper-npu = 8178;
}
