# The download manifest and fetch program for a set of GGUF models.
{ lib, pkgs }:
rec {
  # A model's files, relative to its repo.
  filesOf =
    m:
    [ m.model ]
    ++ m.files or [ ]
    ++ lib.optional (m ? mmproj) m.mmproj
    ++ lib.optional (m ? draft) m.draft;

  # `url<TAB>repo/file` lines for every file of `models`.
  manifest =
    models:
    pkgs.writeText "models.tsv" (
      lib.concatMapStrings (
        m:
        lib.concatMapStrings (
          file: "https://huggingface.co/${m.repo}/resolve/${m.rev}/${file}\t${m.repo}/${file}\n"
        ) (filesOf m)
      ) (lib.attrValues models)
    );

  # A program that downloads the missing files of `models` into `dir`.
  #
  # With `mirror`, each file is tried at `<mirror>/<repo>/<file>` first and at
  # Hugging Face second. With `statusFile`, each run ends by writing a JSON
  # summary (present, total, gib, last_run) there.
  fetcher =
    {
      name,
      models,
      dir,
      mirror ? null,
      curlArgs ? [ ],
      statusFile ? null,
    }:
    let
      list = manifest models;
      plan = pkgs.writeShellScript "models-fetch" (builtins.readFile ./models-fetch.sh);
      args = lib.escapeShellArgs curlArgs;
    in
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.coreutils
        pkgs.curl
      ];
      text = ''
        get() { # <dest> <url> [curl args...]
          curl --fail --location --continue-at - ${args} "''${@:3}" --output "$1.part" "$2"
        }
        MODELS_DIR=${dir} ${plan} <${list} |
          while IFS="$(printf '\t')" read -r url path; do
            dest="${dir}/$path"
            mkdir -p "$(dirname "$dest")"
            echo "fetching $path"
            ${
              if mirror == null then
                ''get "$dest" "$url" --retry 5''
              else
                ''get "$dest" "${mirror}/$path" --connect-timeout 10 || get "$dest" "$url" --retry 5''
            }
            mv "$dest.part" "$dest"
          done
      ''
      + lib.optionalString (statusFile != null) ''
        total=$(grep -c . ${list})
        missing=$(MODELS_DIR=${dir} ${plan} <${list} | grep -c . || true)
        gib=$(( $(du -s --block-size=1G ${dir} | cut -f1) ))
        printf '{"present":%d,"total":%d,"gib":%d,"last_run":"%s"}\n' \
          $((total - missing)) "$total" "$gib" "$(date '+%Y-%m-%d %H:%M')" >${statusFile}.tmp
        mv ${statusFile}.tmp ${statusFile}
      '';
    };
}
