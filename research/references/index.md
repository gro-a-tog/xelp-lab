# Technical reference index

Access checks date from 2026-11-29. A publishing date describes the
reference, not the hardware or software installed in the lab.

## Intel primary sources

- [Intel Programmer's Reference Manual index](https://www.intel.com/content/www/us/en/docs/graphics-for-linux/developer-reference/1-0/overview.html)
  and [Intel support article 000101642](https://www.intel.com/content/www/us/en/support/articles/000101642/graphics.html).
  Start here for platform-specific programming documentation. The public index lists
  [Tiger Lake](https://www.intel.com/content/www/us/en/docs/graphics-for-linux/developer-reference/1-0/tiger-lake.html),
  Rocket Lake and [DG1](https://www.intel.com/content/www/us/en/docs/graphics-for-linux/developer-reference/1-0/discrete-gpu.html).
  No separate Alder Lake or Raptor Lake GPU PRM appeared in the inspected index.
  Treat related-platform PRMs as comparison material. Intel's DG1 volume 9 is also
  available from the [X.Org archive](https://www.x.org/docs/intel/DG1/intel-gfx-prm-osrc-dg1-vol09-renderengine.pdf).
- [Intel Xe-LP API Developer and Optimization Guide](https://www.intel.com/content/www/us/en/developer/articles/guide/lp-api-developer-optimization-guide.html).
  Read “Intel Xe-LP Architecture Highlights” and the linked API recommendations.
  Use the guide to choose tests for compression, state emission and memory traffic.
  The architecture-wide maximum EU count does not identify a laptop's active topology.
- [Intel oneAPI GPU Optimization Guide 2024.2, Intel Xe GPU Architecture](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/2024-2/intel-xe-gpu-architecture.html).
  See “Xe-LP Execution Units” and “Xe-LP Dual Subslices” for throughput,
  register-file size and shared local memory. Intel documents theoretical DP4A
  throughput here. The [2025.2 chapter](https://www.intel.com/content/www/us/en/docs/oneapi/optimization-guide-gpu/2025-2/intel-xe-gpu-architecture.html)
  also compares Xe-LP with later Xe generations.
- [Intel 12th Generation Core Specification Update](https://edc.intel.com/output/DownloadPdfDocument?id=11788),
  document 682436 rev. 041, October 2026. Begin with the stepping tables and
  the status column before using an erratum to interpret Alder Lake behavior.
  The download endpoint can serve future revisions. Record the observed revision
  and hash when using an entry in an experiment.
- [Intel 12th Generation Core Datasheet, Processor Graphics](https://edc.intel.com/content/www/xl/es/design/ipla/software-development-platforms/client/platforms/alder-lake-desktop/12th-generation-intel-core-processors-datasheet-volume-1-of-2/001/011/processor-graphics/),
  document 655258 rev. 011, May 2025. Direct platform evidence for graphics
  functional blocks. It gives less detail on instruction semantics than a PRM.
- [Intel graphics driver support update](https://www.intel.com/content/www/us/en/support/articles/000101986/graphics.html).
  Intel discusses Windows DCH driver maintenance here. This article alone
  provides no evidence about the maintenance status of Linux i915, Xe or Mesa.
- [Intel XeSS-SR developer guide](https://github.com/intel/xess/blob/main/doc/xess_sr_developer_guide_english.md),
  rolling. See “XeSS-SR Components” for the dispatcher, Intel implementation
  and cross-vendor implementation. The cross-vendor HLSL path recommends
  DP4A acceleration. Check the exact SDK and selected path per workload.
- [Intel Graphics Compiler](https://github.com/intel/intel-graphics-compiler) and
  [Intel Compute Runtime](https://github.com/intel/compute-runtime), rolling.
  Compare their implementation and platform selection with Mesa when a
  hardware behavior needs corroboration. These are separate stacks.
- [Intel discrete GPU documentation](https://dgpu-docs.intel.com/).
  A response was available without readable content in the browser tool.
  Use Intel's PRM index for the documents above.

## Local PRM extracts

The focused set below is by Intel, Tiger Lake, December 2021 rev. 1.0.
The [manifest](prm.tsv) records the original PDF URLs and SHA-256 hashes.
Confidence is high for the stated Tiger Lake scope. Treat Alder Lake applicability
as provisional until the relevant hardware, driver code, or Alder Lake documentation
corroborates it.

| Volume | Printed pages | Use |
| --- | --- | --- |
| 3, GPU Overview | 1–4 | Render/media/display split, command streamer, dispatch and execution units. Start here before tracing ANV and i915. |
| 4, Configurations | 1–9 | Product mapping, topology, device properties and device IDs. Use for Tiger Lake comparisons only. |
| 7, Memory Cache | 1–9 | L3 partitioning and coherency. Cross-check ISL and platform-specific memory object control state tables. |
| 8, Command Stream Programming | 2–13, 43–55 | Scheduling, preemption, context, memory and MMIO ordering. Cross-check actual i915 and Xe submission paths. |
| 9, Render Engine | 488, 508 | The instruction summary identifies DP4A at opcode 0x58. See PDF pages 492 and 512 respectively. Cross-check Intel compiler opcode tables and emitted machine code. |

Other relevant volumes in the Tiger Lake index include 2a for command records,
2c for registers, 2d for structures, 5 for memory data formats, 6 for memory
views and 12 for display. Start with the relevant volume after selecting an
experiment. The browser tool could not extract volume 2a due to its size.

Run this from the project root with Bash, curl, coreutils, Poppler and ripgrep.
Use the original PDF for tables, diagrams and register bit layouts. The text
cache preserves page breaks for navigation. Keep the PDFs and extracted
texts in the ignored cache.

```sh
research/references/fetch-prm.sh
rg --no-ignore -in 'dp4a|L3 Coherency' research .cache/references -g '*.md' -g '*.txt'
```

## Driver, specification and history sources

| Source and access | First use |
| --- | --- |
| [Mesa documentation](https://docs.mesa3d.org/) and [ANV](https://docs.mesa3d.org/drivers/anv.html), readable | Build, environment variables, tracing and experimental feature discussion. Record the Mesa source revision separately. |
| [Mesa GitLab](https://gitlab.freedesktop.org/mesa/mesa) and [issue tracker](https://gitlab.freedesktop.org/mesa/mesa/-/issues), browser denied by Anubis | Upstream rationale and original bug records. [Mesa release tarballs](https://archive.mesa3d.org/) are an alternative for released source. The release archive does not replace issue discussion. |
| [Linux DRM documentation](https://docs.kernel.org/gpu/) and [Linux source](https://github.com/torvalds/linux), readable | DRM memory management, scheduling, KMS, i915 and Xe. The [kernel Git host](https://git.kernel.org/) returned 403 in the browser tool. |
| [intel-gfx](https://lore.kernel.org/intel-gfx/), [intel-xe](https://lore.kernel.org/intel-xe/) and [dri-devel](https://lore.kernel.org/dri-devel/), browser returned 403 | Kernel patch review and workarounds. Use commit messages with stable message IDs or archived discussion as available. A blocked request is not evidence that a thread never existed. |
| [Vulkan specification source](https://github.com/KhronosGroup/Vulkan-Docs), [SPIR-V registry](https://github.com/KhronosGroup/SPIRV-Registry) and [OpenGL registry](https://registry.khronos.org/OpenGL/), readable | Normative API and shader semantics. For packed integer dot, start with the [Vulkan property reference](https://docs.vulkan.org/refpages/latest/refpages/source/VkPhysicalDeviceShaderIntegerDotProductProperties.html) and [SPIR-V integer dot extension source](https://github.com/KhronosGroup/SPIRV-Registry/blob/main/extensions/KHR/SPV_KHR_integer_dot_product.asciidoc). |
| [X.Org events](https://www.x.org/Events/), readable | XDC talk archives. Record the presentation, speaker, date and slide range when a talk becomes evidence. |

## Test and profiling sources

The browser opened [VK-GL-CTS](https://github.com/KhronosGroup/VK-GL-CTS),
[RenderDoc](https://github.com/baldurk/renderdoc),
[apitrace](https://github.com/apitrace/apitrace),
[MangoHud](https://github.com/flightlessmango/MangoHud),
[Fossilize](https://github.com/ValveSoftware/Fossilize) and
[GFXReconstruct](https://github.com/LunarG/gfxreconstruct).
Anubis blocked browser access to
[IGT GPU Tools](https://gitlab.freedesktop.org/drm/igt-gpu-tools),
[Piglit](https://gitlab.freedesktop.org/mesa/piglit) and
[shader-db](https://gitlab.freedesktop.org/mesa/shader-db).
Repository access alone does not establish suitability, tool availability
on the laptop, or test safety. Record the exact tool version with results.

Use CTS/dEQP for API correctness, Fossilize for isolated Vulkan pipeline
compile replay, and RenderDoc or GFXReconstruct for shader and resource
inspection in Vulkan. Use apitrace or Piglit for an OpenGL investigation.
Measure frame times with a tool such as MangoHud only after measuring the
capture overhead. Restrict IGT tests to a reviewed allowlist because some
tests intentionally stress or reset the GPU.
