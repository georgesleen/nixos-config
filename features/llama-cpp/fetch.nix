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
  #
  # The url is the file's Hugging Face address, or `-` for a model for which
  # `upstream` returns false.
  manifest =
    {
      models,
      upstream ? (_: true),
    }:
    pkgs.writeText "models.tsv" (
      lib.concatMapStrings (
        m:
        lib.concatMapStrings (
          file:
          (if upstream m then "https://huggingface.co/${m.repo}/resolve/${m.rev}/${file}" else "-")
          + "\t${m.repo}/${file}\n"
        ) (filesOf m)
      ) (lib.attrValues models)
    );

  # A program that downloads the missing files of `models` into `dir`.
  #
  # Each file is tried at `<mirror>/<repo>/<file>` for every entry of `mirrors`
  # in order, with `mirrorCurlArgs`, and then at Hugging Face with
  # `upstreamCurlArgs` if `upstream` allows it. A file no source has is left
  # for the next run, and the program then exits 1. With `deferUpstream`, no
  # file comes from Hugging Face while a file without an upstream is missing.
  # With `statusFile`, each run ends by writing a JSON summary (present,
  # total, gib, last_run) there.
  fetcher =
    {
      name,
      models,
      dir,
      mirrors ? [ ],
      upstream ? (_: true),
      mirrorCurlArgs ? [ ],
      upstreamCurlArgs ? [ ],
      deferUpstream ? false,
      statusFile ? null,
    }:
    let
      list = manifest { inherit models upstream; };
      plan = pkgs.writeShellScript "models-fetch" (builtins.readFile ./models-fetch.sh);
      fromMirrors = lib.concatMapStrings (
        mirror:
        ''get "$dest" "${mirror}/$path" --connect-timeout 10 ${lib.escapeShellArgs mirrorCurlArgs} || ''
      ) mirrors;
    in
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.coreutils
        pkgs.curl
        pkgs.gawk
        pkgs.gnugrep
      ];
      text = ''
        get() { # <dest> <url> [curl args...]
          [ "$2" = - ] && return 1
          curl --fail --location --continue-at - "''${@:3}" --output "$1.part" "$2"
        }
        failed=0
        deferred=0
      ''
      + lib.optionalString deferUpstream ''
        waiting=$(MODELS_DIR=${dir} ${plan} <${list} | awk -F '\t' '$1 == "-"' | wc -l)
        if [ "$waiting" -gt 0 ]; then
          echo "deferring upstream downloads: $waiting files only the mirrors provide are missing"
          deferred=1
        fi
      ''
      + ''
        while IFS="$(printf '\t')" read -r url path; do
          dest="${dir}/$path"
          mkdir -p "$(dirname "$dest")"
          echo "fetching $path"
          [ "$deferred" = 1 ] && url=-
          if ${fromMirrors}get "$dest" "$url" --retry 5 ${lib.escapeShellArgs upstreamCurlArgs}; then
            mv "$dest.part" "$dest"
          else
            echo "not available yet: $path"
            failed=1
          fi
        done < <(MODELS_DIR=${dir} ${plan} <${list})
      ''
      + lib.optionalString (statusFile != null) ''
        total=$(grep -c . ${list})
        missing=$(MODELS_DIR=${dir} ${plan} <${list} | grep -c . || true)
        gib=$(( $(du -s --block-size=1G ${dir} | cut -f1) ))
        printf '{"present":%d,"total":%d,"gib":%d,"last_run":"%s"}\n' \
          $((total - missing)) "$total" "$gib" "$(date '+%Y-%m-%d %H:%M')" >${statusFile}.tmp
        mv ${statusFile}.tmp ${statusFile}
      ''
      + ''
        exit "$failed"
      '';
    };
}
