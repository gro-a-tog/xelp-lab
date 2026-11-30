# ANV graphics performance baselines

Measured on Alder Lake-P GT2 (8086:46a6 rev 0c) with i915, kernel 7.3.5-zen1, and the unpatched Intel-only Mesa 26.3.1 build. Separate traces verified the actual ANV library under the `result-mesa-control` output. The laptop ran on AC power with the balanced platform profile.

## Offscreen rendering

One full-screen triangle runs an integer fragment shader and writes one R32_UINT color attachment. The shader uses a push constant to select the number of dependent shift/XOR iterations per pixel. There are no textures, presentation, or display refresh limits. Each trial warms up for 96 draws and records 20 GPU intervals in the same submission. Each interval includes an attachment barrier, clear, and draw. The final measured image is copied after the timestamps and every pixel is compared against a CPU reference. The workload uses Vulkan 1.3. [Vulkan timestamp command](https://docs.vulkan.org/refpages/latest/refpages/source/vkCmdWriteTimestamp2.html)

```mermaid
flowchart LR
  Warmup[96 warm-up draws] -->|Same GPU submission| Timed[20 timestamped draws]
  Timed -->|After final timestamp| Copy[Read back final image]
  Copy -->|Compare each integer pixel| CPU[CPU reference check]
```

Read left to right. The timing interval excludes readback and CPU verification.

Two runs rotated the order of the five cases across five blocks each. Each table entry gives the median of the five block medians in milliseconds. The summarizer also reports the range of block medians and median block p95.

| Resolution | Shader iterations per pixel | Run A | Run B |
| --- | ---: | ---: | ---: |
| 640×360 | 0 | 0.036 | 0.041 |
| 1280×720 | 0 | 0.098 | 0.098 |
| 1920×1080 | 0 | 0.191 | 0.191 |
| 1280×720 | 32 | 0.330 | 0.330 |
| 1280×720 | 128 | 1.200 | 1.200 |

All pixel comparisons passed. A separate 320×180 run also passed Khronos validation with synchronization validation enabled. The 720p heavy case took about 12× as long as the 720p zero-iteration case. The zero-iteration sweep shows a separate cost that increases with resolution. This scene does not isolate memory bandwidth from other pixel work. The test does not collect active GPU frequency or memory counters. Treat the shortest runs as noisy. These times cover this synthetic pass only.

## VKMark

VKMark 2025.01 ran three short XCB passes with a requested window size of 1280×720, immediate presentation, and two seconds per scene. The same ANV output was verified on a separate Phong run. VKMark reports a combined score for the selected scene set. Keep the backend, renderer, scene set, and presentation settings fixed when comparing results. [VKMark documentation](https://github.com/vkmark/vkmark/blob/master/README.md)

| Run | Texture FPS | Phong FPS | Blur FPS | Score |
| --- | ---: | ---: | ---: | ---: |
| 1 | 6746 | 6017 | 2637 | 5133 |
| 2 | 9030 | 8915 | 2569 | 6838 |
| 3 | 9289 | 8948 | 2692 | 6976 |

The aggregate varied much more than the blur scene in this pilot. The workload is synthetic and includes window-system behavior. Use it as a broader regression check. Confirm a steady baseline before interpreting small score changes.

## Reproduce

### Offscreen

```sh
out=benchmarks/experiments/local/offscreen-new
mkdir -p "$out"
nix develop -j 2 --cores 2 -c benchmarks/workloads/offscreen/run.sh result-mesa-control "$out"
nix develop -j 2 --cores 2 -c python3 benchmarks/workloads/offscreen/summarize.py "$out/frames.csv"
```

Use a new directory for each run. To validate separately, set `VK_LAYER_PATH` to the explicit layers directory of the pinned `vulkan-validation-layers` package and pass `--validate`.

### VKMark

```sh
vkmark=$(nix build --no-link --print-out-paths --impure --expr \
  '(builtins.getFlake (toString ./.)).inputs.nixpkgs.legacyPackages.x86_64-linux.vkmark')
scripts/with-mesa result-mesa-control vulkan 64 -- "$vkmark/bin/vkmark" \
  --winsys xcb --size 1280x720 --present-mode immediate \
  -b 'texture:duration=2' -b 'shading:shading=phong:duration=2' -b 'effect2d:kernel=blur:duration=2'
```
