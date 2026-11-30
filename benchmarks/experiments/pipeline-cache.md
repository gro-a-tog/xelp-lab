# Headless Vulkan compute pipeline cache

Measured on 2026-11-30 UTC on Alder Lake-P GT2 (8086:46a6, rev 0c), i915, and kernel 7.3.5-zen1. Separate loader traces verified Mesa 26.3.1 ANV from both the full system output and the Intel-only control. The active stack was unchanged.

## Method

The benchmark creates 48 distinct compute pipelines, one API call at a time. Each variant sets a specialization constant that changes one checked shader output. The fresh process starts with an empty application pipeline cache and writes the cache after the batch. A separate process loads that blob and creates the same pipelines. Mesa's disk shader cache is disabled in both processes.

The test records host elapsed time around each `vkCreateComputePipelines` call. It also records whether the driver returned valid application-cache-hit feedback. Cache file I/O, cache object creation, and correctness dispatch are outside the timed region. Each process dispatches its first and last pipelines and checks all 48 result values from each dispatch against the CPU reference. [Vulkan pipeline cache and feedback specification](https://docs.vulkan.org/spec/latest/chapters/pipelines.html)

Each run contains six fresh/reused pairs per driver. The driver order alternates by block. An initial unpinned pilot showed wider timing variation, so the reported runs pinned the process and its threads to performance core CPU 2. A second run reversed pipeline order to check whether the first variant itself explained the slowest call.

## Results

The table shows medians across six ascending-order trials per group. Per-call times are in microseconds. Total is the sum of the 48 creation calls, in milliseconds.

| ANV output | Cache | Valid calls with hits | Per-call p50 | Per-call p99 | Total |
| --- | --- | ---: | ---: | ---: | ---: |
| System | Fresh | 0 / 288 | 476.6 | 1353.1 | 24.472 |
| System | Reused | 288 / 288 | 2.168 | 318.3 | 0.415 |
| Intel-only | Fresh | 0 / 288 | 493.3 | 1349.6 | 25.687 |
| Intel-only | Reused | 288 / 288 | 2.225 | 332.2 | 0.443 |

All feedback was valid, the fresh cache blobs were 101,780 bytes, and all checked shader outputs matched. In the ascending run, the median paired reduction in total creation time was 56× on the system build and 57× on the Intel-only build. Fresh total ranges overlapped between builds, as did reused total ranges. The experiment establishes a cache effect for these shaders. It does not establish a performance difference between the two builds, full startup savings, or any game-level effect.

With 48 calls, nearest-rank p99 is the slowest call. The first creation was the slowest in every pinned batch, even when the first variant changed from 0 to 47. It cost about 0.29–0.33 ms at the median with a cache hit. Later reused calls were typically near 2 µs. This points to a cost associated with the first call under these conditions. The measurement does not identify its cause. The pinned source can deserialize raw cache entries on lookup, so cache-hit feedback does not imply that lookup is the only work left. [Mesa compute pipeline creation](https://gitlab.freedesktop.org/mesa/mesa/-/blob/fec8830e9c94b1d67f3d8469467d5529fb2978cd/src/vulkan/runtime/vk_pipeline.c#L2409-L2480) · [Mesa cache lookup](https://gitlab.freedesktop.org/mesa/mesa/-/blob/fec8830e9c94b1d67f3d8469467d5529fb2978cd/src/vulkan/runtime/vk_pipeline_cache.c#L336-L404)

Keep the first call separate when comparing future compiler or cache patches. A follow-up can measure cache loading and creation together and compare the first lookup against a second lookup of the same pipeline before changing the cache path.

## Reproduce

Use a performance core available to the process. CPU 2 was a performance core on the measured host. Create a separate output directory for each run. Add `--reverse` after the output path for descending variant order.

```sh
out=benchmarks/experiments/local/pipeline-cache-new
mkdir -p "$out"
nix develop -j 2 --cores 2 -c taskset -c 2 \
  benchmarks/workloads/pipeline-cache/run.sh /run/opengl-driver result-mesa-control "$out"
nix develop -j 2 --cores 2 -c python3 \
  benchmarks/workloads/pipeline-cache/summarize.py "$out"
```
