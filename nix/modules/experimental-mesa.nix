{ config, lib, pkgs, ... }:
let
  cfg = config.xelpLab.mesa;
in {
  options.xelpLab.mesa.enable = lib.mkEnableOption "the Xe-LP lab Intel-only Mesa build";
  config = lib.mkIf cfg.enable {
    hardware.graphics = {
      enable = true;
      package = (import ../packages/mesa.nix { inherit (pkgs) mesa; }).experimental;
      package32 = (import ../packages/mesa.nix { inherit (pkgs.pkgsi686Linux) mesa; }).experimental;
    };
  };
}
