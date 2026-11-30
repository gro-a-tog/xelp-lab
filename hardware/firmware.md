# Firmware and power management

The running kernel reported the following at boot:

| Component | Loaded image | Version or state |
| --- | --- | --- |
| GuC | i915/adlp_guc_70.bin | 70.49.4. Submission, RC, and SLPC enabled. |
| HuC | i915/tgl_huc.bin | 7.9.3. Authenticated for all workloads. |
| DMC | i915/adlp_dmc.bin | 2.20 loaded. |

The i915 GT exposes RC6 residency, frequency limits, and throttle-reason flags. The sample used the balanced platform profile. A single sample cannot establish a limit or explain frame-time variance.
