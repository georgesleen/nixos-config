# ttm module with the pool accounting fix that is not in the kernel yet.
{ config, pkgs, ... }:

let
  inherit (config.boot.kernelPackages) kernel kernelModuleMakeFlags;
  ttm = pkgs.stdenv.mkDerivation {
    pname = "ttm-fixed";
    inherit (kernel) version src;
    patches = [ ./ttm-pool-accounting.patch ];
    nativeBuildInputs = kernel.moduleBuildDependencies;
    hardeningDisable = [ "pic" ];
    postPatch = "sed -i '/KUNIT/d' drivers/gpu/drm/ttm/Makefile";
    makeFlags = kernelModuleMakeFlags ++ [
      "-C"
      "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
      "INSTALL_MOD_PATH=${placeholder "out"}"
      "INSTALL_MOD_DIR=updates"
    ];
    preBuild = ''makeFlagsArray+=("M=$PWD/drivers/gpu/drm/ttm")'';
    buildFlags = [ "modules" ];
    installTargets = [ "modules_install" ];
  };
in
{
  boot.extraModulePackages = [ ttm ];
}
