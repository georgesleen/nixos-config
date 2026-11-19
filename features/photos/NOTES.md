# photos

`photo-name PATH...` renames unnamed photos and videos under the given files or directories to `YYYY-MM-DD_description.ext`. The date is the EXIF or QuickTime capture date, or the modification time when there is none. Gemma 4 26B in Ollama writes the description from a 768 px preview (a frame one second in, for a video). A Live Photo's image and video share one name. Files whose names already start with a date are skipped. `--dry-run` prints the new names without renaming; `--into DIR` moves the files there. `PHOTO_NAME_MODEL` and `OLLAMA_HOST` override the model and the server.

The Taildrop service names every received file this way (see `features/taildrop/NOTES.md`). Without Ollama, received files keep their own names.

`rclip` searches photos by content with CLIP on the CPU: `cd ~/Media && rclip -p "oscilloscope ringing edge"`. The first search in a directory indexes it; later searches index only new files. `-p` previews the results in kitty.
