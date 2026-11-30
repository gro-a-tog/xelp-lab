# Roadmap

1. Establish the host profile, pinned source map, and development environment.
2. Verify native and container driver selection. Establish correctness and repeatable performance baselines.
3. Test isolated changes in ANV, Iris, NIR, the Intel compiler, and ISL.
4. Trace app and translation-layer workloads, including UE5 and upscalers.
5. Compare kernel paths only after userspace measurement is stable. Treat Xe as an independent experimental target.
6. Prepare validated patches and optional system integration.

## Ranked investigations

| Order | Investigation and falsifier | Evidence and tradeoffs |
| --- | --- | --- |
| 1 | Check packed SPIR-V dot lowering. A validated packed signed shader that emits a scalar sequence instead of `dp4a` falsifies native selection for that shader. | Initial compile probe confirms native selection. Low cost and risk. Next test signed, unsigned, mixed, and saturating operations against CPU reference data. |
| 2 | Test driver provenance per app. If native and Proton traces show the same intended driver, hidden driver selection cannot explain their differences. | The current shell selected an older Mesa. High measurement value and low risk. Steam container and 32-bit validation need separate work. |
| 3 | Compare upscaling cost to rendering savings at fixed output resolution. GPU timestamps and a clean capture can disprove a compiler bottleneck. | Historical reports only. Potentially high practical value, moderate validation effort, workload-specific. No patch until shader and queue paths are identified. |
| 4 | Compare cold and warm pipeline construction on the same replay. If warm runs stutter similarly while pipeline work is absent, pipeline compilation is unlikely to explain those spikes. | Test Fossilize feasibility and then compare pipeline counts, CPU time, and frame times. Low regression risk before patches. |
| 5 | Trace GPU bandwidth and frequency through a repeatable long workload. Compare render scale and resource formats while tracking temperature. | UMA and power sharing are known context. Actual bottleneck unknown. Correctness risk rises if layout or synchronization changes are proposed. |
| 6 | Characterize the HDMI HPD event and test a separate Xe kernel only after recovery review. | Polling was observed on i915. Xe is absent from the active kernel and needs an independent boot test. High validation and operational cost. |

Record unsuccessful experiments alongside accepted ones. Add a source revision, observable symptom, comparison, raw data location, and decision to each experiment.
