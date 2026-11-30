{ mesa, experimentPatches ? [ ] }:
let
  intelMesa = (mesa.override {
    galliumDrivers = [ "iris" ];
    vulkanDrivers = [ "intel" ];
  }).overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ experimentPatches;
  });
in {
  experimental = intelMesa;
  debug = intelMesa.overrideAttrs (_: {
    mesonBuildType = "debugoptimized";
    separateDebugInfo = true;
  });
}
