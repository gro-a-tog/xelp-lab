# Mesa development plan for Alder Lake GT2

## Evidence and priorities

1. **Patch ANV shader-heap startup, priority U1.** On PCI 8086:46a6 with
   i915, the first cached graphics pipeline call fell from 362 to 64 µs
   in the confirmation run. A separate trace showed a 2 MiB shader backing
   map on the control and a 256 KiB map with the candidate. The
   [compute experiment](../benchmarks/experiments/anv-first-shader-buffer.md)
   measured the same mechanism and checked heap growth. This is a driver
   cost on the first upload in a device lifetime. It is not a recurring
   frame-time or FPS gain.
2. **Investigate render locality in ANV or a translation layer, priority
   M8.** [Fixed-area testing](../benchmarks/experiments/anv-target-regions.md)
   showed a 2.7× reduction in average draw time when the workload groups
   independent writes. The original penalty remained with the same image
   and with CCS disabled. Earlier [synchronization tests](../benchmarks/experiments/anv-render-sync-battery.md)
   reduced flush commands without resolving the wide-target slowdown.
   Use production pass dependencies to decide whether any equivalent
   request can benefit. Do not change draw order in the driver based on
   this microbenchmark.
3. **Keep the kernel as a diagnostic branch.** The i915 ioctl and mmap
   calls in the graphics trace return much faster than first-pipeline
   creation. The wall-time gap can include page faults, shader upload,
   cache deserialization and other work in the call. The results justify
   testing a Mesa allocation policy. They do not identify an i915 defect.

## U1 patch sequence

1. **Pin the baseline.** Use Mesa 26.3.1 at
   `fec8830e9c94b1d67f3d8469467d5529fb2978cd`, the lab's Nixpkgs pin,
   and the same Meson flags for every build. Confirm the loaded ANV
   library before timing. Keep result links local. Compare the existing
   256 KiB patch with 512 KiB and the 2 MiB control before selecting a
   value. Keep conditions and run order matched across drivers.
2. **Isolate the implementation.** Start at `anv_state_pools_init` in
   `anv_device.c`. Keep the size adjustment scoped to Alder Lake on i915
   in the prototype. Preserve shader virtual addresses, allocation flags,
   instruction overfetch padding and the 64 MiB growth limit. Inspect
   `anv_shader_heap_alloc` and `anv_shader_heap_upload` for crossings and
   failure cleanup. If a kernel-dependent condition explains the effect
   better than the platform name, test it before changing the gate.
3. **Exercise graphics and compute growth.** Compare first and subsequent
   cache hits using separate serialized caches. Add graphics cases with
   multiple pipeline layouts and varying shader sizes. Construct cases
   just below and across the first allocation boundary. Confirm with a
   separate trace that a sample really spans the intended boundary. Run
   output checks on every graphics and compute variant. Include fresh
   creation, cache import and reuse, and concurrent pipeline creation.
4. **Check regressions.** Run the pinned Vulkan CTS pipeline cache,
   pipeline creation and graphics/compute execution cases. Replay a
   deterministic Vulkan capture with the control and candidate. Compare
   rendering results, BO count, first-hit and warm p50/p95 latency,
   batch time and repeated GPU throughput. Run fallback coverage on
   another Alder Lake device and a non-target platform or backend when
   available. Label absent coverage explicitly.
5. **Decide from the evidence.** Keep the candidate only if first-hit
   time improves in both driver orders and growth-heavy cases stay
   within measured variation. Prefer the larger chunk if it preserves
   the startup benefit and avoids extra growth. Stop on incorrect
   output, synchronization errors, hangs or unexplained regression.
   Prepare an upstream rationale for the scope before proposing adoption.

## M8 and kernel follow-ups

- Recheck locality with cycle-aligned batches and per-window frequency.
  Use a repeatable native Vulkan multipass workload to find wide targets
  or interleaved independent passes. If the workload does not enter the
  measured regime, test a different workload before proposing a patch.
- For an ANV candidate, trace attachment lifetime and auxiliary
  transitions through `genX_cmd_buffer.c`, `anv_image.c` and ISL. Trace
  application barriers separately. Change one cause only if command
  traces show redundant work and the equivalent Vulkan dependency
  semantics remain intact. A translation-layer candidate must likewise
  preserve API ordering, queries, barriers and resource hazards.
- Revisit i915 only if fault-time measurements attribute a repeatable
  cost to its backing-page path after controlling for bytes touched.
  The starting points are ANV's `i915_gem_mmap_offset` and the i915
  GEM fault handling for the actual mapping type. Do not change kernel
  configuration while testing this hypothesis.

## U2: Reuse the i915 submission's unique memory-object list

The [submission experiment](../benchmarks/experiments/anv-i915-submit-allocations.md)
found a 27.76 to 55.32 µs rise in CPU-side wall time for eight separate
submits after adding 512 unused Vulkan allocations. The ioctl trace
showed only 16 extra kernel BOs. This gives a source-backed second
Mesa candidate independent of the shader heap and render locality.

1. **Measure the cost inside ANV.** In the pinned
   `src/intel/vulkan/i915/anv_batch_chain.c`, time the traversal of
   `device->memory_objects` separately from the rest of execbuffer
   assembly and the ioctl. Count Vulkan memory entries, unique real
   BOs, execbuffer allocations and kernel submissions. Measure outside
   strace. Include allocation churn as well as stable allocation sets.
   If traversal is a small part of the difference, do not advance
   the cache prototype on this evidence.
2. **Cache only the stable input set.** Prototype a device-owned list of
   unique real BO pointers in first-seen order, valid only while the
   memory-object list is unchanged. Invalidate it in
   `anv_AllocateMemory` and `anv_FreeMemory` while holding
   `device->mutex`. Invalidate before a BO can be released or reused.
   Rebuild and consume it under the same mutex as execbuffer assembly.
   Preserve the uncached walk when rebuilding fails or when caching
   does not pay off under allocation churn. Do not keep additional BO
   references or reuse stale pointers. Limit the change to i915.
3. **Preserve submit semantics.** Still pass each cached real BO through
   the normal execbuffer builder so current per-submit indices and flags
   remain valid. Keep synchronization, sparse and private-image handling,
   command buffer dependencies, global state pools and the batch BO's
   final position as before. Check that a BO with multiple live slab
   allocations stays in the list until the last relevant entry is freed.
   Do not combine this change with execbuffer array reuse.
4. **Verify and decide.** Compare complete execbuffer entries and flags
   with a diagnostic build, then time separate uninstrumented builds.
   Exercise slab siblings, dedicated and imported memory, descriptor
   updates after binding, sparse binding, allocation/free churn and
   multi-queue submission. Run Vulkan CTS for descriptor indexing,
   sparse resources and synchronization. Keep the candidate only if the
   stable high-allocation case improves and steady low-allocation and
   churn cases show no regression beyond measured variation. Verify a
   representative native or replay workload before proposing adoption.
