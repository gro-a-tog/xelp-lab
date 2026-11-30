{ mesa, experimentPatches ? [ ] }:
let
  intelMesa = (mesa.override {
    galliumDrivers = [ "iris" ];
    vulkanDrivers = [ "intel" ];
  }).overrideAttrs (old: {
    # Iris does not implement the Gallium VA frontend.
    mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dgallium-va=disabled" ];
    patches = (old.patches or [ ]) ++ experimentPatches;
  });
in {
  experimental = intelMesa;
  debug = intelMesa.overrideAttrs (_: {
    mesonBuildType = "debugoptimized";
    separateDebugInfo = true;
  });
}
