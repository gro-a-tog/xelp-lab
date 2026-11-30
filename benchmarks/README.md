# Measurement protocol

The first baseline covers driver identity, reported capabilities, and compute pipeline compilation. Use that record to qualify later performance runs.

1. Record the exact kernel, firmware, output store path, Mesa revision and patches, app/runtime build, rendering settings, resolution, scene, and container identity. Verify the selected driver inside the workload for each configuration.
2. Use separate shader caches for cold and warm tests. For a warm test, replay the same scene before sampling. Keep power profile, AC state, background work, and measurement window fixed. Record starting temperature and GPU frequency.
3. Run repeated stock A, experimental B, then stock A measurements. Alternate order across blocks where possible. Treat each complete run as a sample. Compare between-run variation before reporting a change.
4. Save individual frame times. Report FPS as frame count divided by elapsed time. Report median, p95 and p99 frame times, and define the 1% low as 1000 divided by the mean duration in milliseconds of the slowest 1% of frames. Report per-run metrics and spread.
5. Save correctness checks, errors, and render comparisons. Include pipeline creation time, instruction count, register usage and spills where available. Record CPU/GPU utilization, clocks, temperature, memory pressure, and energy when the counters are accessible.
6. Exclude tracing and capture overhead from timed results unless overhead is itself the subject. Keep telemetry sampling identical across runs. Document missing fields.

| Workload | Planned tool or capture | Question |
| --- | --- | --- |
| Packed dot compute | SPIR-V Tools, Vulkan executable properties, later timestamp queries and CPU reference | Does the compiler select the expected instruction and preserve results? |
| Native Vulkan and OpenGL | Small repeatable native scenes, targeted CTS and Piglit | Do correctness, state changes, and submission costs differ? |
| Pipeline and shader workload | Fossilize, shader-db, pipeline executable statistics | Which compiles regress, and do cache state or spills explain them? |
| Texture, fill, bandwidth, synchronization | Fixed-size microbenchmarks, timestamp queries, optional OA counters | Which resource patterns or barriers limit execution? |
| DirectX and upscalers | Repeatable Proton scene, application logs, MangoHud, optional RenderDoc or GFXReconstruct | What is the GPU cost of the upscaler and which driver and shader path ran? |
| Desktop and sustained load | Compositor workload, i915 PMU, frame times, sysfs telemetry | Do clocks, temperature, and variance change over time? |

Use IGT hardware tests only after reviewing the selected subtests for modesets, resets, or disruptive load. Use apitrace if reproducing an OpenGL issue requires call replay. Start with installed tools and add heavier tools when a concrete experiment needs them.
