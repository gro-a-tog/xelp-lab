# Known graphics issues

| Issue | Evidence and classification | Local status and next check |
| --- | --- | --- |
| HDMI-A-1 hotplug detect (HPD) interrupt storm | Observed in the current boot journal on the laptop. The display driver logged a switch to polling. The [pinned mitigation](https://github.com/zen-kernel/zen-kernel/blob/27ec9933d051d2d3b6ce15ab5776f1c0495f5080/drivers/gpu/drm/i915/display/intel_hotplug.c#L228) implements that fallback. | The connector reported `connected` at inventory time. Cause and impact are unknown. Before using an external display in a benchmark, record whether a storm coincides with the run. If display symptoms recur, compare the connector state and filtered journal entries with a known-good display path. |
| i915 fence revocation failure in Alder Lake-P CI | Janusz Krzysztofik's June 2024 [upstream fix](https://github.com/torvalds/linux/commit/996c3412a06578e9d779a16b9e79ace18125ab50) reports an intermittent failure in the CI hangcheck selftest. The patch waits for active fence users before checking the fence state. Historical driver regression. | The [matching Zen tag](https://github.com/zen-kernel/zen-kernel/blob/27ec9933d051d2d3b6ce15ab5776f1c0495f5080/drivers/gpu/drm/i915/gt/intel_ggtt_fencing.c#L294) has the wait. No local reproduction attempted. Local `CONFIG_DRM_I915_SELFTEST` is unset. |
| GPU hang with asynchronous compute, Intel ADL051 | [Intel specification update](../errata/README.md) documents the condition for Alder Lake H/P. | Exact Linux triggers and local exposure are unknown. Record queue usage and kernel logs if a hang occurs during an ordinary workload. |
| Xe availability on Alder Lake-P | The [PCI descriptor](../source-map/linux.md) requires force probe in the checked source. The active kernel has Xe disabled at build time. | No local Xe correctness or performance data. Evaluate from a separate kernel batch only after the i915 baseline. |

Read filtered boot messages without privilege:

```sh
journalctl -kb --no-pager -g 'i915.*(HPD interrupt storm|GPU HANG|Resetting|GuC firmware|HuC firmware|DMC firmware)' -o cat
```
