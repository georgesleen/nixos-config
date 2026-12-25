# llama-cpp-vulkan 1.2.0 downloads shaderc during its build. This passes the
# same sources in, as nixpkgs PR 605331 does.
{
  fetchFromGitHub,
  llama-cpp-vulkan,
  runCommand,
}:
let
  # Revisions from ggml/src/ggml-vulkan/cmake/shaderc/sources.json.
  shaderc = fetchFromGitHub {
    owner = "google";
    repo = "shaderc";
    rev = "b64fd42c4a2a9d501c47aca5d3571f7673a5e9cc";
    hash = "sha256-T9+bpLgBQc3XmyMKL3l2Us6ZJ2d7LZJL/FpSCgA3OfE=";
  };
  glslang = fetchFromGitHub {
    owner = "KhronosGroup";
    repo = "glslang";
    rev = "e1b562a8bed273a02f30b59b66a5d499793cede5";
    hash = "sha256-Dg51nelPWj19Ug1Eo2NFerDoSxEB0mo8VWsRWkNgcn8=";
  };
  spirv-tools = fetchFromGitHub {
    owner = "KhronosGroup";
    repo = "SPIRV-Tools";
    rev = "ef96ed763b43b59b33b31b362f09a02b729fa1c9";
    hash = "sha256-EYMtZe3gcskWKgJ1VTS89poc/RyuzmcnJiOys5qfrwU=";
  };
  spirv-headers = fetchFromGitHub {
    owner = "KhronosGroup";
    repo = "SPIRV-Headers";
    rev = "04fd3caa1e8267e4d95c806cad901181728e1006";
    hash = "sha256-RFOwYoGsiGKwUWQqhq2cruLM5oZZPALShn2cR7aUwGw=";
  };
  sources = runCommand "llama-cpp-shaderc-sources" { } ''
    cp -r ${shaderc} $out
    chmod -R u+w $out
    mkdir -p $out/third_party
    ln -s ${glslang} $out/third_party/glslang
    ln -s ${spirv-tools} $out/third_party/spirv-tools
    ln -s ${spirv-headers} $out/third_party/spirv-headers
  '';
in
llama-cpp-vulkan.overrideAttrs (old: {
  cmakeFlags = old.cmakeFlags ++ [ "-DGGML_VULKAN_SHADERC_SOURCE_DIR=${sources}" ];
})
