# Packed dot GPU timing baseline

Measured on 2026-11-30 UTC. The device was Alder Lake-P GT2 (8086:46a6, rev 0c), using i915 on 7.3.5-zen1. The runner selected the 64-bit system Intel ICD. A separate loader check verified the ANV 26.3.1 library under the pinned Mesa store output.

## Question

Does native packed signed dot code complete this dependent arithmetic workload faster than equivalent scalar code? If the compiler produces the same instruction sequence for both shaders, the experiment cannot isolate the arithmetic path.

## Method

Each dispatch runs 32,768 invocations in groups of 32. Each invocation loads two words, updates one word through 64 dependent steps, and writes one word. The packed and scalar variants compute the same integer recurrence. The minimal control replaces the dot product with a simple add while keeping the data layout and loop. The runner checks every output against a CPU reference.

Each sample uses a new process with one warm-up dispatch and one measured dispatch. Each block runs all three variants. The runner cycles through all six orders twice. It compiles and captures assembly separately from the timed runs. Timing uses compute-queue top and bottom timestamps with 36 valid bits and a period of about 52.08 ns. The elapsed interval includes dispatch overhead and memory traffic.

The packed loop used SIMD16 `dp4a`. The scalar loop used SIMD16 extraction, multiply and add instructions and had no `dp4a`. The control loop used a SIMD16 add. Host load and temperature snapshots were saved for the first run. Dynamic GPU clocks were not recorded during the dispatches.

## Results

Times are in microseconds. Each cell gives the median and full min–max range of 12 samples. All timed output checks passed.

| Run | Packed | Scalar | Add control |
| --- | ---: | ---: | ---: |
| First | 86.0 (82.0–177.3) | 267.9 (97.3–1832.4) | 86.3 (81.7–198.7) |
| Repeat | 85.3 (82.4–204.5) | 267.7 (266.6–268.6) | 85.4 (82.4–145.2) |

Packed finished faster than scalar in all 24 paired blocks. Both runs showed a median ratio of about 3.1×. Individual timings had large outliers. Packed and the add control were close at the median, so this workload does not resolve the incremental cost of the packed instruction. It measures a dependent dispatch on the active desktop. It does not measure peak instruction throughput or predict game or upscaler performance.

Keep the current lowering as the control. Pursue a compiler change when a representative shader shows a missed or inefficient path.

## Reproduce

Run in the pinned development shell. Use an ignored directory to keep raw timings and captures local.

```sh
out=benchmarks/experiments/local/packed-dot-timing
mkdir -p "$out"
benchmarks/workloads/packed-dot/time.sh \
  /run/opengl-driver/share/vulkan/icd.d/intel_icd.x86_64.json "$out"
```
