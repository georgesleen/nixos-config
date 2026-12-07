# photos

`photo-name PATH...` renames unnamed photos and videos under the given files or directories to `YYYY-MM-DD_description.ext`. The date is the EXIF or QuickTime capture date. Without one, it is a date in the old file name, then the first day of a `YYYY-MM` parent folder, then the modification time. Gemma 4 E4B (`gemma4:e4b`, with `num_ctx: 2048` and `keep_alive: 1m`) in Ollama writes the description from a 768 px preview (a frame one second in, for a video)—smaller than the 26B model so background imports do not push the 32 GB laptop into swap. A Live Photo's image and video share one name. Files whose names already start with a date are skipped. `--dry-run` prints the new names without renaming; `--into DIR` moves the files there. `PHOTO_NAME_MODEL` and `OLLAMA_HOST` override the model and the server.

The Taildrop service names every received file this way (see `features/taildrop/NOTES.md`). Without Ollama, received files keep their own names.

`rclip` searches photos by content with CLIP on the CPU: `cd ~/Media && rclip -p "oscilloscope ringing edge"`. The first search in a directory indexes it; later searches index only new files. `-p` previews the results in kitty.

## Workarounds

- `pkgs/photo-name/photo-name.py` `UNLOAD_EVERY`: photo-name unloads the model every 100 files. Ollama 0.40 (llama.cpp, Vulkan) with Gemma 4 keeps host memory for each distinct image until the model unloads, so a bulk run of about 1,000 photos fills 32 GB of RAM. Same leak as llama.cpp [#21497](https://github.com/ggml-org/llama.cpp/issues/21497). Remove the unload when an Ollama update frees image memory per request.
