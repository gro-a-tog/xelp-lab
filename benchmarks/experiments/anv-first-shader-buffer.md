# ANV first shader buffer on Alder Lake and i915

## Locate the first-hit delay

The headless [compute pipeline cache benchmark](pipeline-cache.md) found a slow first call even with a loaded application cache. The import probe loads a saved 48-pipeline cache into a new Vulkan device. It measures the file read, cache import, first cached pipeline, same pipeline again, and a second cached variant. It then imports the same bytes into another cache on the same device and repeats those requests. The probe requires valid application-cache-hit feedback for every creation and checks two dispatches against the CPU reference.

The first probe pinned each process to performance core CPU 2. Both unmodified ANV 26.3.1 builds took about 269 µs for the first pipeline at the median. The first cache import took about 30–36 µs, and the first pipeline after the second import took about 1.4–1.5 µs. This places the large delay on first use of the device in this workload, after cache import.

Separate diagnostic traces on both builds showed one `I915_GEM_CREATE_EXT`, one `I915_GEM_MMAP_OFFSET`, a 2 MiB shared render-node mapping, and one minor fault during the first cached pipeline. Later requests and the second cache import did not repeat the mapping. The trace identifies when the buffer is mapped. It does not measure the cost of backing or zeroing its pages.
The pinned Zen kernel source pins the object pages and maps the scatter-gather list in `vm_fault_cpu`. This gives a mechanism for work after the mapping call returns. The benchmark measures whole pipeline calls and does not attribute elapsed time to individual fault-handler functions. [Pinned Zen i915 mmap code](https://github.com/zen-kernel/zen-kernel/blob/27ec9933d051d2d3b6ce15ab5776f1c0495f5080/drivers/gpu/drm/i915/gem/i915_gem_mman.c#L252-L293)

```mermaid
flowchart LR
  Blob[Serialized application cache] -->|Import cache records| Cache[Vulkan pipeline cache]
  Call[First cached pipeline request] -->|Look up shader key| Cache
  Cache -->|Deserialize shader object| ANV[ANV shader creation]
  ANV -->|Allocate and map backing buffer| GEM[i915 GEM]
```

Read left to right. The cache import and first shader allocation occur in different calls.

## Patch hypothesis

The [experimental patch](../../patches/experimental/anv-adl-smaller-first-shader-bo.patch) starts the shader heap at 256 KiB when ANV selects the Alder Lake platform and i915. The 64 MiB base chunk, virtual range, allocation flags, instruction overfetch padding, and upload rules stay the same. The heap grows across additional buffers as needed. A smaller first backing buffer may reduce first-use cost. Extra buffers at growth points may add overhead when an application uses many shaders.

Mesa added the dedicated VMA allocation path in the 26.0 series. Related fixed-address pools have used 2 MiB growth on platforms that benefited from it. Those pools do not establish the best shader chunk size for this device. The tested source already uses the correct source offset when an upload spans buffers. Boundary coverage is important when smaller chunks increase the chance of a span. [Mesa 26.0 history](https://docs.mesa3d.org/relnotes/26.0.0.html) · [Mesa 25.2 history](https://docs.mesa3d.org/relnotes/25.2.0.html) · [Pinned ANV shader heap](https://gitlab.freedesktop.org/mesa/mesa/-/blob/fec8830e9c94b1d67f3d8469467d5529fb2978cd/src/intel/vulkan/anv_shader_heap.c)

Use the same Intel-only Mesa build options for control and candidate. Use separate serialized caches per build and pin both to the same core. The patch can be useful if the initial mapping shrinks and first-hit latency drops. If 1,536-pipeline batches get slower beyond normal variation or shader outputs differ, keep the configuration experimental. The probe does not measure shader throughput.

## Measured comparison

The unmodified Intel-only control and the candidate used identical Mesa 26.3.1 sources, dependencies, and Meson flags. Only the candidate adds the lab patch. The first build was interrupted without an OOM or thermal shutdown entry. A retry completed. The candidate store output is `/nix/store/l7sk41r8dl35i503v5pg8qgzrzx5p2hd-mesa-26.3.1`. The local `result-mesa-adl-heap` link retains it.

| First-use test | Control median | Candidate median |
| --- | ---: | ---: |
| First cached pipeline, six pairs | 363.8 µs | 58.8 µs |
| First cached pipeline, driver order reversed, six pairs | 299.3 µs | 58.1 µs |
| First pipeline after second import, original order | 1.71 µs | 1.49 µs |
| First backing mapping | 2,097,152 bytes | 262,144 bytes |

The candidate reduced first-hit latency in every pair in both runs. In the first run, the median paired reduction was 85.3%. The control range was 284.8–884.1 µs and the candidate range was 51.6–74.2 µs. CPU package temperature snapshots ranged from 73 to 92 °C across the comparison runs. Driver order alternated and was reversed in the second run. Both traces still recorded one minor fault during first use. Mapped bytes do not measure total physical residency.

### Growth and correctness

The candidate mapped 256 KiB, another 256 KiB, then 512 KiB in the traced 1,536-pipeline batch. The control mapped one 2 MiB buffer in the same code region. The paired median difference in fresh batch creation time was +0.2% for the candidate, with differences from −0.7% to +1.8%. Reused batch times overlapped, with individual pairs having mixed results. Warm and fresh feedback accounted for every pipeline on both builds.

A separate run dispatched **every** reused variant and checked 73,728 output values per build. All matched. Candidate ANV and Iris smoke tests, a bounded Vulkan cube run, and the packed-dot timestamp workload also passed. The packed compute median was 84.7 µs on the control and 84.3 µs on the candidate. The scalar variant was 267.8 µs and 278.0 µs respectively, with overlapping run ranges. Those timestamp samples do not establish a steady-state throughput change. Flake evaluation passed.

Keep this patch experimental. It reduced the measured one-time shader allocation latency on the lab's Alder Lake-P GT2. Vulkan CTS, shader capture/replay, other Alder Lake systems, and sustained graphics throughput remain untested. Keep the control for future comparisons. No installed driver or kernel setting changed.

## Reproduce

Run the isolated build and compare it with the existing Intel-only control. Create new output directories below the ignored path.

```sh
nix build -j 1 --cores 2 -o result-mesa-adl-heap .#mesa-adl-heap-experiment
base=benchmarks/experiments/local/adl-heap-repeat
mkdir -p "$base"/{probe,stress}
for mode in probe stress; do
  nix develop -j 1 --cores 2 -c taskset -c 2 \
    benchmarks/workloads/pipeline-cache/run.sh result-mesa-control \
    result-mesa-adl-heap "$base/$mode" "--$mode"
  nix develop -j 1 --cores 2 -c python3 \
    benchmarks/workloads/pipeline-cache/summarize.py "$base/$mode"
done
```
