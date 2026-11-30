{
  description = "Intel Xe-LP graphics research environment";

  inputs.nixpkgs.url = "https://releases.nixos.org/nixos/unstable/nixos-26.11pre1125864.2786a2a72088/nixexprs.tar.zst";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; overlays = [ self.overlays.default ]; };
    in {
      overlays.default = import ./nix/overlay.nix;
      devShells.${system}.default = pkgs.callPackage ./nix/devshell.nix { };
      packages.${system} = {
        mesa-baseline = pkgs.mesa;
        mesa-baseline32 = pkgs.pkgsi686Linux.mesa;
        mesa-experimental = pkgs.xelpMesa.experimental;
        mesa-experimental32 = pkgs.pkgsi686Linux.xelpMesa.experimental;
        mesa-adl-heap-experiment = (import ./nix/packages/mesa.nix {
          inherit (pkgs) mesa;
          experimentPatches = [ ./patches/experimental/anv-adl-smaller-first-shader-bo.patch ];
        }).experimental;
        mesa-debug = pkgs.xelpMesa.debug;
        kernel-experimental = pkgs.linuxPackages.kernel;
        inherit (pkgs) vulkan-tools mesa-demos intel-gpu-tools;
        vulkan-tools32 = pkgs.pkgsi686Linux.vulkan-tools;
      };
      nixosModules.experimental-mesa = import ./nix/modules/experimental-mesa.nix;
    };
}
