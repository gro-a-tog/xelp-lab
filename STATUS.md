# Project status

## 2026-11-30 UTC · Foundation and first compiler probe

- Created the repository, read-only inventory, pinned Nix environment, 64-bit and 32-bit Mesa outputs, opt-in Mesa module, and per-process driver verification.
- Recorded the Alder Lake-P GT2 PCI revision, i915 topology, active firmware, graphics packages, and available telemetry. Read graphics and kernel module wiring in the local NixOS config.
- Found a Vulkan environment override that selected Mesa 26.2.6. Verified native system Vulkan and GLX under Mesa 26.3.1. The pinned full Mesa packages match the system store paths for both widths.
- Indexed Intel reference manuals, Linux and Mesa sources, and other upstream projects. Saved five targeted Tiger Lake PRM volumes and the Alder Lake errata PDF with text extracts in ignored local directories. Mapped Mesa paths and the i915/Xe probe and scheduling paths.
- Compiled the validated signed packed dot shader on both ANV builds and captured a SIMD8 `dp4a`. This verified instruction selection for the test. No driver patch, GPU dispatch, or performance comparison was required for this question.
- Traced one historical i915 fence regression and verified its fix in the matching upstream Zen tag. Recorded a local HDMI hotplug polling event and the Intel ADL051 erratum separately. The active kernel does not include Xe.

## Verification scope

Flake evaluation, opt-in module evaluation, pinned dev shell, baseline package realization, native driver loader checks, i915 topology query, and the SPIR-V compiler probe ran locally. The Intel-only Mesa packages, debug build, and separate kernel are development outputs. The experimental Mesa dry run required custom compilation. No experimental build or boot was used for these baseline results.

Steam pressure-vessel, 32-bit application loads, EGL, hardware execution correctness, performance, memory speed and interleave, and game-specific shader paths remain open.

## Next investigation

1. Run small signed, unsigned, mixed, and saturating packed-dot correctness cases against a CPU reference. Save one controlled GPU timestamp baseline after reviewing workload size.
2. Verify the 32-bit native and pressure-vessel driver paths with a bounded probe. Then select one reproducible real game or captured frame.
3. Build the unpatched Intel-only 64-bit Mesa package before comparing any patch. Keep driver build options and shader-cache conditions identical in A/B runs.
