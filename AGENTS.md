# XeLP Lab engineering instructions

Read STATUS.md and the relevant hardware notes, source map, and experiment records before starting work. Use ROADMAP.md to select the next investigation.

- Use primary sources. Record revision, scope, and exact code or document location.
- Mark claims as observed, measured, documented, inferred, hypothesized, or unknown. Distinguish a related platform from the target PCI ID and stepping.
- Keep the installed system read-only. Use per-process Mesa selection and verify the actual loaded driver. Obtain explicit approval for privileged, system-wide, or disruptive operations. Preserve a known-good boot entry. Never bypass workarounds, fabricate capabilities, or change firmware, clocks, voltages, thermal safeguards, or undocumented registers.
- Establish a baseline, state a falsifier, change one variable, check correctness, and quantify repeatability before claiming a speedup.
- Record source and patch revisions, build settings, workload, driver path, and conditions. Preserve negative results and update STATUS.md at session end.
- Keep raw host data, large documents, captures, build outputs, and upstream checkouts out of Git. Review samples before publishing. Do not submit patches or publish findings without approval.
