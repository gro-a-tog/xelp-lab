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

Steam pressure-vessel, 32-bit application loads, EGL, wider execution correctness, performance, memory speed and interleave, and game-specific shader paths remain open.

## Packed-dot execution check

- Both local ANV builds passed 48 output comparisons against a scalar CPU reference. The test covers signed, unsigned, and mixed inputs with and without saturating accumulation. The GPU ran one dispatch of eight single-invocation workgroups per driver.
- This closes the initial execution check for the selected cases. It does not replace CTS or establish throughput. See [correctness results](benchmarks/experiments/packed-dot-correctness.md).

## Packed-dot timing baseline

M1 is complete. The signed packed recurrence took about 85–86 µs at the median. The equivalent scalar recurrence took about 268 µs. All output checks passed. The packed shader ran faster in all 24 paired blocks. Assembly confirmed distinct arithmetic paths. This result supports native lowering for this workload. It does not establish peak instruction throughput. See the [timing report](benchmarks/experiments/packed-dot-timing.md).

## Vulkan driver provenance

M2 is complete. The native i386 probe and both Sniper probes selected the matching system ANV 26.3.1 libraries for PCI 8086:46a6. Sniper's i386 device draw check passed. These results cover the probes and selected runtime. Verify actual driver and device selection for each game. See the [provenance report](benchmarks/experiments/vulkan-driver-provenance.md).

## Intel-only Mesa control

M3 is complete. The 64-bit lab package built from the pinned Mesa 26.3.1 source with the ANV and Iris drivers. The package disables the Gallium VA frontend because the selected drivers do not support it. The loader checks and all 48 packed-dot output checks passed. Use the ignored `result-mesa-control` link for a patch comparison. See the [build report](reports/mesa-intel-control.md).

## Native scenes and Steam capture

M4 is in progress. The native Vulkan cube and GLX gears baselines each ran three times per Mesa output with 800×600 requested windows. The actual processes loaded the intended libraries. Both scenes held about 60 FPS, and their per-run p99 ranges overlapped. See the [native baseline](benchmarks/baselines/native-scenes.md).

A separate Sniper cube run verified the [game capture wrapper](benchmarks/workloads/proton-scene/) with 180 frame intervals and the system ANV adapter. PAYDAY 3 is a candidate, but no unattended game replay was confirmed. The game scene and fresh versus reused game-run cache comparison are still open.

## Headless pipeline cache

M5 is complete. Both ANV 26.3.1 builds reported hits for every reused application-cache pipeline and no hits for the fresh batches. The median paired reduction in creation time was about 56–57× across the 48-call ascending batches. The first call remained the slowest with the variants reversed. The sample dispatches passed the CPU checks. See the [headless cache baseline](benchmarks/experiments/pipeline-cache.md).

## ANV first shader allocation

The first pipeline cache hit maps an ANV shader buffer on the lab's i915 system. An isolated Mesa patch reduced its first chunk from 2 MiB to 256 KiB. First-hit medians fell from 363.8 to 58.8 µs and from 299.3 to 58.1 µs with driver order reversed. All 1,536 variants passed output checks in the growth test, and median paired fresh batch time changed by +0.2%. The patch remains experimental. Use the [experiment report](benchmarks/experiments/anv-first-shader-buffer.md) for scope and reproduction.

## Offscreen ANV baseline

M6 is complete. Both headless GPU timing runs measured about 0.098 ms at 720p with no shader iterations and 1.200 ms with 128 dependent iterations. The resolution sweep confirmed a separate per-pixel cost. All pixel checks and the separate Vulkan synchronization validation run passed. A three-scene VKMark pilot also ran on the same verified ANV output. See the [graphics baselines](benchmarks/experiments/anv-offscreen-baseline.md).

## ANV render traffic

M7 is complete. At 720p, eight texture fetches took 0.300 ms with a 2048-square texture and 0.179 ms with a 256-square texture. At 1080p, the 16-byte target took about 2.47 ms with or without a clear. A 16-byte 720p draw remained fast even inside the same 1080p allocation. All pixel checks and separate Vulkan synchronization validation passed. See the [traffic results](benchmarks/experiments/anv-render-traffic.md).

## Battery synchronization probe

M8 is in progress. Narrowing attachment synchronization and grouping four draws reduced emitted stall and render-target flush commands. The 1080p medians still ranged from 2.46 to 2.71 ms per draw with overlapping block ranges. All pixel and synchronization checks passed. The unprivileged memory-controller counter open returned EACCES. See the [battery results](benchmarks/experiments/anv-render-sync-battery.md).

## Next work

Use a paired idle and GPU-workload counter capture on AC to investigate memory traffic. No ANV patch is justified by the synchronization data. U1 remains deferred for wider validation. M4 remains open for a repeatable Proton game scene.
