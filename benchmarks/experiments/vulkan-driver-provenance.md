# Vulkan driver selection by process

Measured on 2026-11-30 UTC on Alder Lake-P GT2 (8086:46a6, rev 0c). The system Vulkan ICD manifests refer to separate Mesa 26.3.1 outputs for x86-64 and i686.

| Probe | Result |
| --- | --- |
| Native i386 vulkaninfo | The ELF32 Scout executable ran directly on the host with the pinned i686 loader and libraries. It reported Mesa 26.3.1 on 8086:46a6. The native verifier matched initialization of the system i686 ANV library. |
| Sniper 64-bit vulkaninfo | Vulkan selected the same ANV library named by the system x86-64 manifest. It reported Mesa 26.3.1 on 8086:46a6. |
| Sniper i386 check-vulkan | The executable was ELF32. The linker initialized the ANV library named by the system i686 manifest. Vulkan selected it for 8086:46a6 and reported Mesa 26.3.1. The draw check passed. |

Sniper depot 3.0.20261021.266025 used pressure-vessel 0.20261007.0. These probes launched Sniper through the installed NixOS Steam FHS wrapper. The inherited Vulkan ICD override was removed before launching the runtime. Both probes also saw llvmpipe. The Intel result identifies the driver chosen for the Intel physical device. It does not establish device selection by a specific game.

The 64-bit probe reported a graphics-provider warning. The 32-bit dynamic-linker trace logged failed symbol lookups during enumeration. Both exited successfully. Inspect a real game separately if it shows a loader or rendering failure.

## Reproduce inside Sniper

Run from the repository root. Set the runtime variable directory to a local path. Compare the path after `with driver:` for the Intel device to the library named by the host ICD manifest of the same width.

```sh
runtime="$HOME/.steam/root/steamapps/common/SteamLinuxRuntime_sniper"
mkdir -p local/sniper-var
env -u VK_DRIVER_FILES -u VK_ICD_FILENAMES -u VK_ADD_DRIVER_FILES \
  PRESSURE_VESSEL_VARIABLE_DIR="$PWD/local/sniper-var" \
  steam-run "$runtime/run" -- sh -c \
  'VK_LOADER_DEBUG=driver LD_DEBUG=files /usr/libexec/steam-runtime-tools-0/i386-linux-gnu-check-vulkan'
```

For the 64-bit check, replace the quoted command with `VK_LOADER_DEBUG=driver vulkaninfo --summary`.

## Reproduce the native i386 check

Use the installed Scout i386 executable directly with the i686 Nix interpreter. This avoids starting pressure-vessel. The following paths identify the pinned interpreter and Vulkan loader used in the run.

```sh
scout="$HOME/.steam/root/steamapps/common/SteamLinuxRuntime/steam-runtime"
probe="$scout/i386/usr/bin/i386-linux-gnu-vulkaninfo"
interp=/nix/store/hd6qrzgv3g0079rb7xgkc58q17hxjygd-glibc-2.44-57/lib/ld-linux.so.2
loader=/nix/store/2k428c73q9hrzlafbxjia4b1cib7gxkq-vulkan-loader-1.4.363.0
mesa32=$(readlink -f /run/opengl-driver-32/lib/libvulkan_intel.so)
closure=$(nix-store -qR "$loader" "${mesa32%/lib/*}")
deps=$(printf '%s\n' "$closure" |
  awk '/-libxcb-|-gcc-.*-lib$|-libx11-|-libxau-|-libxdmcp-/{printf ":%s/lib", $0}')
file "$probe"
scripts/verify-mesa /run/opengl-driver-32 vulkan 32 -- \
  "$interp" --library-path "${interp%/*}:$loader/lib$deps" "$probe" --summary
```

The Scout executable emitted loader and surface diagnostics but returned success. The separate build of the newer i686 vulkaninfo was stopped after this probe met the native provenance criterion.
