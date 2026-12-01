# ANV first cached graphics pipeline on Alder Lake

Follow-up to the [compute shader-heap experiment](anv-first-shader-buffer.md).
This test checks whether the same backing-allocation cost appears in
graphics with a vertex and fragment shader. The hypothesis fails if
the first graphics cache hit remains as slow with the smaller mapping.

## Method

Use the pinned Mesa 26.3.1 control and the same build with the
[256 KiB first-chunk patch](../../patches/experimental/anv-adl-smaller-first-shader-bo.patch).
The loader verified the two ANV library paths. Each build seeds its own
application pipeline cache. The timed process imports that cache and
creates the same graphics pipeline twice. Both calls must report valid
application-cache hits. Mesa's disk shader cache is disabled. The
confirmation process draws with the first pipeline and checks all 57,600
pixels. A pilot drew with the second pipeline. Twelve pairs alternate
driver order in each run. Both runs used AC and the balanced profile on
PCI 8086:46a6 with Linux 7.3.5-zen1. The pilot used CPU 0. Confirmation
used CPU 2.

## Results

| Run and call | Control median | Candidate median | Faster pairs |
| --- | ---: | ---: | ---: |
| Pilot, first | 328.1 µs | 65.9 µs | 12/12 |
| Confirmation, first | 361.7 µs | 64.4 µs | 12/12 |
| Confirmation, second | 3.48 µs | 2.40 µs | 10/12 |

The median paired first-call reduction was 81% in both runs. The
confirmation first-call ranges were 274.1–711.9 µs and 54.2–148.7 µs.
All 96 timed calls reported an application-cache hit. Both seed calls
in each run reported misses. Both seed and all timed processes passed
the pixel check.

Separate traces showed one `DRM_IOCTL_I915_GEM_CREATE_EXT` and one
`DRM_IOCTL_I915_GEM_MMAP_OFFSET` for the first call on each driver.
The subsequent mapping lengths were 2,097,152 and 262,144 bytes.
Neither trace showed a new DRM mapping in the second call. The trace
shows when and how much ANV maps. It does not assign the wall-time gap
to one kernel or userspace function, or measure physical memory use.

The graphics test supports advancing validation of the Mesa prototype.
It covers one pipeline and cannot establish game FPS, broad graphics
correctness or the optimal chunk size. See the
[development plan](../../reports/mesa-adl-development-plan.md).

## Reproduce

```sh
out=benchmarks/experiments/local/graphics-cache-repro
mkdir -p "$out"
nix develop -j 1 --cores 2 -c taskset -c 2 \
  benchmarks/workloads/offscreen/graphics-cache.sh result-mesa-control result-mesa-adl-heap "$out"
```

Report medians per driver and call from `graphics-cache.csv`. To compute
a paired reduction, divide the candidate latency by the control latency
in the same block and subtract from one. Take the median across blocks.
The runner saves separate strace samples when strace is available.
