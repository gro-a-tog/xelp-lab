# Xe-LP architecture notes

## Compute and memory

**Documented architecture behavior.** Intel describes a Xe-LP execution unit
(EU) with seven hardware threads. Each thread has 128 general register file
(GRF) registers of 32 bytes each. The main arithmetic lanes support SIMD8.
The extended math unit supports SIMD2. A dual subslice (DSS) groups up to
16 EUs with an instruction cache, dispatcher, data port and shared local
memory (SLM). Pairs of EUs can execute SIMD16. These are architecture
parameters. Record the enabled hardware topology separately.
[Intel oneAPI 2024.2, Xe-LP Execution Units and Dual Subslices](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/2024-2/intel-xe-gpu-architecture.html)

**Documented architecture behavior.** Intel lists arithmetic throughput of
8 FP32, 16 FP16, 8 INT32, 16 INT16, and 32 DP4A INT8 operations per
clock per EU. These are theoretical rates. Benchmark the emitted instruction
mix, neighboring conversions, and frequency under load. Register spills or
shared memory traffic can change the end-to-end result.
[Intel oneAPI 2024.2, Xe-LP Compute Throughput Rates](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/2024-2/intel-xe-gpu-architecture.html)

**Documented Tiger Lake behavior.** The Tiger Lake render PRM lists DP4A
at opcode 0x58. Its table lists three sources and one destination.
Cross-check the Alder Lake compiler device gate and disassembly before
attributing a shader result to this instruction.
[Intel Tiger Lake PRM volume 9, pp. 488 and 508](https://cdrdv2-public.intel.com/703063/intel-gfx-prm-osrc-tgl-vol-09-render-engine.pdf)

**Documented Tiger Lake behavior.** The GPU L3 cache is banked. The
programming guide describes separate rules for context state and producer
and consumer data ordering. Compare command-stream rules against the
actual platform and stepping in Mesa and the kernel before considering
a cache or synchronization change.
[Intel Tiger Lake PRM volume 7, pp. 1–9](https://cdrdv2-public.intel.com/703061/intel-gfx-prm-osrc-tgl-vol-07-memory-cache.pdf)
[Intel Tiger Lake PRM volume 8, pp. 43–55](https://cdrdv2-public.intel.com/703062/intel-gfx-prm-osrc-tgl-vol-08-command-stream-programming.pdf)

## First checks for graphics workloads

- **Source comparison.** Trace a shader operation from Vulkan or OpenGL
  to NIR, Intel instruction selection, and disassembly. Compare ISA
  selection with Intel Graphics Compiler only when both paths target the
  same graphics IP and operation.
- **Unverified hypothesis.** An upscaler can emit native DP4A but still
  lose performance if extra compute, memory traffic and synchronization
  cost more than the lower input resolution saves. Measure upscaler GPU
  time and the change in render GPU time at fixed output resolution.
- **Unknown.** The historical game reports do not establish the selected
  XeSS path or whether super resolution and frame generation ran. Check
  the runtime version and capture the actual dispatch before tuning
  compiler code. [Intel XeSS-SR developer guide](https://github.com/intel/xess/blob/main/doc/xess_sr_developer_guide_english.md)

## Transfer limits

Tiger Lake, Rocket Lake and DG1 provide public implementation references.
Keep their engine, memory and display configuration separate from Alder
Lake. In particular, DG1 is a discrete GPU. Newer Xe designs have different
compute organization. Use documented hardware differences and device gates
to scope any proposal. See the [reference index](../references/index.md).
