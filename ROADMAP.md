# Roadmap

The lab targets Alder Lake-P GT2 (`8086:46a6`, rev `0c`). Use the installed i915 and Mesa 26.3.1 as the system reference. The shell may select a different ANV build. Verify the loaded driver for each workload. See the [hardware profile](hardware/capabilities.md) and [baseline](benchmarks/baselines/initial.md).

## Work queue

Start with the first ready item. Run driver provenance checks independently when they do not interfere with timing. Update [STATUS.md](STATUS.md) after each work session. If a step is blocked, record the blocker and start the next independent step.

| ID | Status | Work | Completion evidence |
| --- | --- | --- | --- |
| F1 | Done | Inventory hardware, pin dependencies and sources, and verify native 64-bit ANV and GLX. | [Hardware profile](hardware/capabilities.md), [reference index](research/references/index.md), and [Nix workflow](nix/README.md). |
| F2 | Done | Verify packed signed dot lowering and sample execution correctness. | Both Mesa builds emitted SIMD8 `dp4a` in the compile-only case. Both passed 48 output comparisons in the separate [execution check](benchmarks/experiments/packed-dot-correctness.md). |
| M1 | Done | Establish a GPU timestamp baseline for packed dot and scalar arithmetic. Extend the [packed-dot workload](benchmarks/workloads/packed-dot/) with a separate timed case. | [Timing baseline](benchmarks/experiments/packed-dot-timing.md). CPU-checked outputs, separate assembly paths, and 24 paired blocks across two runs. |
| M2 | Done | Verify driver selection for a native 32-bit Vulkan probe. Then repeat inside one installed Steam runtime. Reuse [the native verifier](scripts/verify-mesa) where it applies. | [Driver provenance report](benchmarks/experiments/vulkan-driver-provenance.md). Native i686 and Sniper i686 and x86-64 matched system ANV. An individual game remains untested. |
| M3 | Done | Build the unpatched Intel-only 64-bit Mesa output with bounded concurrency. Verify ANV and Iris through the native launchers. | [Build and smoke-check record](reports/mesa-intel-control.md). The isolated 64-bit ANV, Iris, and packed-dot checks passed. Use the retained output as the patch control. |
| M4 | In progress | Select one repeatable native Vulkan scene and one available Proton scene. Record cold and warm frame times, render settings, and usable telemetry. Add a native OpenGL scene for Iris. | [Native baseline](benchmarks/baselines/native-scenes.md) and Sniper capture pilot are complete. A repeatable in-game Proton scene and fresh versus reused cache runs remain open. |
| M5 | Done | Measure fresh and reused application pipeline caches on a headless Vulkan workload. | [Compute pipeline cache baseline](benchmarks/experiments/pipeline-cache.md). Reversed order confirmed that the slowest call was first in both orders. |
| M6 | Done | Build an offscreen Vulkan graphics benchmark. Vary shader arithmetic and resolution in separate tests. Use GPU timestamps and check the rendered pixels. | [Offscreen ANV baseline](benchmarks/experiments/anv-offscreen-baseline.md). Two repeatable sweeps separated shader work and resolution. Vulkan validation and every pixel check passed. |
| M7 | Done | Isolate texture reads and render-target traffic in the offscreen workload before optimizing a sustained rendering path. | [Render-traffic measurements](benchmarks/experiments/anv-render-traffic.md). Texture working set and active target area changed GPU time. Clear, CCS and fixed-allocation controls isolated the main effect. |
| M8 | In progress | Identify the cause of the wide-target scaling by comparing render-cache flushes and available memory-traffic counters. | [Battery synchronization probe](benchmarks/experiments/anv-render-sync-battery.md). Fewer emitted flush commands did not resolve the slowdown. [AC counters](benchmarks/experiments/anv-imc-ac.md) show a sharp increase in estimated writes per draw. [Target reuse sweep](benchmarks/experiments/anv-target-reuse.md) found a large 720p cost from rotation. [Fixed-allocation test](benchmarks/experiments/anv-target-reuse-controlled.md) reproduced the gap. [Region tests](benchmarks/experiments/anv-target-regions.md) reproduced it without image switches. Grouping independent draws lowered average GPU time. |
| U1 | Patch validation | Validate the first shader buffer allocation prototype across graphics, Vulkan CTS, and shader capture/replay before considering adoption. | [Shader buffer experiment](benchmarks/experiments/anv-first-shader-buffer.md). First-use latency fell in both driver orders. Large batches and output checks passed. [Graphics confirmation](benchmarks/experiments/anv-graphics-cache-first-use.md) passed. See the [patch gates](reports/mesa-adl-development-plan.md). |
| U2 | Patch design | Reduce repeated i915 execbuffer memory-object traversal while preserving the submitted BO set. | [Submission scaling](benchmarks/experiments/anv-i915-submit-allocations.md) and [U2 patch gates](reports/mesa-adl-development-plan.md). |
| W1 | After M4 | Attribute one upscaler slowdown to its actual SDK and shader path. Compare off/on at fixed output resolution. Record input resolution, upscaler GPU cost, and total frame time. | Reproducible scene and driver provenance. Show whether upscaling cost exceeds render savings. Keep frame generation separate. If the shader path is unavailable, record that gap. |
| W2 | After M4 | Compare cold and warm pipeline creation and inspect frame spikes. Try Fossilize when a repeatable Vulkan capture exists. | Pipeline creation evidence aligned to frame times. If spikes persist without observable pipeline work, lower the priority of pipeline compilation for that scene. |
| W3 | After M4 | Compare bandwidth and sustained clocks at two render scales. Sample GPU frequency, utilization and temperatures. | Repeated time series under matched power settings. If counters are unavailable or render scale changes several costs at once, report the attribution limit. |
| K1 | Deferred | Trace the observed HDMI hotplug fallback and compare the active i915 path with the pinned Xe source. Prepare a separate kernel evaluation if a workload justifies it. | Passive logs and source comparison first. An actual Xe run requires a separate build, a reviewed [recovery plan](reports/kernel-recovery.md), and approval before activation. |
| I1 | After U1 | Package validated patches and prepare an upstream-ready record. | Patch series, change rationale, reproducible builds, regression checks, measured results, and known limits. Publishing requires approval. |

## M1 run plan

1. Query the compute queue for timestamp support. Record timestamp period and valid bits. Use elapsed GPU timestamps with wrap handling. Keep trace and assembly capture out of timed runs.
2. Use bounded packed and scalar-equivalent compute shaders with the same data, workgroup size, buffer traffic, and output checks. Use the CPU reference from F2 to validate both variants. Check final assembly. If the compiler emits `dp4a` for both variants, report that the control cannot isolate instruction choice.
3. Warm each variant. Alternate batches and measure each batch separately. Begin with short workloads and keep the workload size explicit. Record clocks and starting temperature when available. Use a launch-only or minimal-work control to identify dispatch cost. If dispatch cost dominates or run variation overlaps the apparent difference, record the result as inconclusive.
4. Save raw samples locally and record the driver identity, dispatch dimensions, work per invocation, assembly, correctness, median and spread in an experiment report. Follow the [measurement protocol](benchmarks/README.md). Advance to a game or compiler patch only when the relevant path shows a measurable problem.

## Decision rules

- Keep the installed system read-only. Use per-process driver selection. Obtain approval before privileged, system-wide, or disruptive work.
- Require correctness before timing a patch. Compare with an unpatched build that uses the same build options. Treat effects within normal run variation as inconclusive.
- Keep each experiment tied to a source revision, an observable problem, and a result that could disprove its hypothesis. Retain negative results and rank follow-up work by impact, evidence, regression risk, and validation cost.

## Autonomous measurement sequence

1. Confirm the M8 ordering result with complete timing cycles and a longer
   block. Sample GPU frequency and check whether the average benefit remains
   in the same range. Keep the alternating case as a negative control.
2. Check a repeatable native Vulkan workload for wide attachments and
   interleaved passes. Extend the baseline with a multi-pass workload if
   existing VKMark scenes do not exercise this pattern. Record correctness
   and GPU and CPU time separately. Keep work on this step game-free.
3. Compare the pinned ANV attachment, barrier and ISL paths with equivalent
   Iris or newer ANV code. Advance a patch only if the workload exposes
   redundant work and the change preserves visible ordering and output.
   Preserve the measured workload result if no driver change is justified.
4. Continue independent userspace investigations when one path needs a game,
   privileged counters, or system changes. Record that dependency in STATUS.
   Routine read-only research and isolated tests require no user checkpoint.
