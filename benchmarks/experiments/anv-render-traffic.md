# ANV texture and color target traffic

Measured on 2026-11-30 UTC on Alder Lake-P GT2 (8086:46a6 rev 0c), i915, kernel 7.3.5-zen1, and the unpatched Intel-only Mesa 26.3.1 control. The loader verified ANV from `result-mesa-control`. Tests ran on AC power with the balanced power profile. Sampled CPU package temperatures for the initial diagnostic series ranged from 67 to 75 °C. Active GPU clocks and memory-controller traffic were not measured.

Each offscreen trial uses 96 warm-up draws and 20 GPU timestamp intervals. It times the color attachment barrier, load operation, and full-screen draw. Texture upload occurs before warm-up. Final readback occurs after timing. All stored integer channels must match a CPU reference. Separate Khronos synchronization validation passed for sampled images, wide color targets and a clipped render area on a larger image.

## Texture reads at fixed resolution

The shader uses integer `texelFetch` with shifted coordinates for each tap. Each case writes a 4-byte target at 1280×720. The shader and fetch count stay the same when changing texture size. The 2048×2048 texture uses 16 MiB of logical storage. The 256×256 texture uses 256 KiB.

| Source texture | Fetches per pixel | Median GPU time |
| --- | ---: | ---: |
| 2048×2048 | 1 | 0.089 ms |
| 2048×2048 | 4 | 0.147 ms |
| 2048×2048 | 8 | 0.300 ms |
| 256×256 | 8 | 0.179 ms |

The smaller texture reduced the eight-fetch median by 41%. The block median ranges did not overlap. Repeated pilot runs reproduced the separation. This shows sensitivity to the working set in this access pattern. Fetch count also changes loop and address work. These timings do not identify a specific cache level or measure filtering throughput.

## Render-target writes with zero texture fetches

The same fragment shader exports unsigned integer channels. The target format selects one, two, or four 32-bit channels. A wider format changes both the store size and the render-target format used by the backend. All rows below render at 1920×1080. The timing summaries use the median of eight block medians.

| Target bytes per pixel | Clear | Discard old contents | Clear with CCS disabled | Discard with CCS disabled |
| --- | ---: | ---: | ---: | ---: |
| 4 | 0.191 ms | 0.165 ms | 0.248 ms | 0.165 ms |
| 8 | 0.213 ms | 0.394 ms | 0.343 ms | 0.191 ms |
| 16 | 2.462 ms | 2.469 ms | 4.914 ms | 2.310 ms |

The 8-byte target had wide, overlapping block ranges. Avoid drawing a clear-versus-discard conclusion from its medians. The 16-byte target remained slow with the clear removed. With the clear enabled, disabling color compression support (CCS) increased its median to 4.914 ms. With discard enabled, the block ranges with and without CCS overlapped. This diagnostic uses Mesa's process-local `INTEL_DEBUG=noccs` option. It changes auxiliary-surface eligibility and may also change the clear path. It does not change installed settings. [Pinned ISL compression checks](https://gitlab.freedesktop.org/mesa/mesa/-/blob/fec8830e9c94b1d67f3d8469467d5529fb2978cd/src/intel/isl/isl.c#L4230-L4310) · [Pinned ANV clear selection](https://gitlab.freedesktop.org/mesa/mesa/-/blob/fec8830e9c94b1d67f3d8469467d5529fb2978cd/src/intel/vulkan/anv_image.c#L4142-L4215)

## Active area test

The 16-byte target uses discard in both runs. One run matches the image to the drawn rectangle. The other always allocates a 1920×1080 image and draws and verifies only a smaller rectangle. The fixed image also holds the row pitch constant. The table shows representative points from both seven-case sweeps.

| Active area | Logical bytes written | Matching image | Fixed 1080p image |
| --- | ---: | ---: | ---: |
| 1280×720 | 14.06 MiB | 0.148 ms | 0.154 ms |
| 1440×810 | 17.80 MiB | 0.451 ms | 0.560 ms |
| 1536×864 | 20.25 MiB | 0.954 ms | 0.941 ms |
| 1792×1008 | 27.56 MiB | 1.943 ms | 1.986 ms |
| 1920×1080 | 31.64 MiB | 2.498 ms | 2.346 ms |

The slowdown followed the area touched. A 1080p allocation alone was insufficient to reproduce it. Linux reports 18 MiB of CPU L3, which provides context for a cache-capacity hypothesis. The effective cache capacity available to the GPU remains unknown. Logical writes exclude traffic from compression, auxiliary state, cache transactions, and padding. Check memory-controller traffic and ANV render-cache flush behavior before selecting a driver patch.

## Reproduce

Run each mode in a new local directory. These commands use the existing Intel-only Mesa control and pinned development shell.

```sh
base=benchmarks/experiments/local/traffic-new
for mode in traffic traffic-discard traffic-sweep traffic-sweep-fixed; do
  mkdir -p "$base/$mode"
  nix develop -j 2 --cores 2 -c benchmarks/workloads/offscreen/run.sh \
    result-mesa-control "$base/$mode" "--$mode"
  nix develop -j 2 --cores 2 -c python3 benchmarks/workloads/offscreen/summarize.py \
    "$base/$mode/frames.csv"
done
```

Keep `setup.txt` with each CSV so the summarizer can identify the sweep. Repeat `--traffic` and `--traffic-discard` with `INTEL_DEBUG=noccs` for the diagnostic runs. Use `--validate-traffic` with the Khronos layer manifest on `VK_LAYER_PATH` for a separate correctness check.
