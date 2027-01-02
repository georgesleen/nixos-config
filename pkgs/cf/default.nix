# Cloudflare CLI (cf): official beta CLI for the Cloudflare API and Workers.
{
  autoPatchelfHook,
  buildNpmPackage,
  lib,
  libsecret,
  makeWrapper,
  nodejs,
  stdenv,
  xdg-utils,
}:

buildNpmPackage {
  pname = "cf";
  version = "1.4.0";

  src = ./.;

  npmDepsHash = "sha256-Yzxrph96V0U8DnSzGe5MKDtXTj9VUu/wzZivm60zy10=";
  dontNpmBuild = true;

  # workerd links libstdc++ and dynamic loader paths that need patchelf on NixOS.
  buildInputs = [ stdenv.cc.cc.lib ];
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/cf $out/bin
    cp -r package.json node_modules $out/lib/cf/
    makeWrapper ${lib.getExe nodejs} $out/bin/cf \
      --add-flags $out/lib/cf/node_modules/cf/bin/cf \
      --prefix PATH : ${
        lib.makeBinPath [
          libsecret
          xdg-utils
        ]
      }
    ln -s cf $out/bin/cloudflare
    runHook postInstall
  '';

  meta = {
    description = "Official Cloudflare CLI for the Cloudflare API and Workers";
    homepage = "https://github.com/cloudflare/cf";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "cf";
    platforms = lib.platforms.linux;
  };
}
