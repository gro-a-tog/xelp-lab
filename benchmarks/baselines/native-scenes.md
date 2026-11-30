# Native windowed scene baseline

Measured on 2026-11-30 UTC on PCI 8086:46a6 rev 0c, i915, kernel 7.3.5-zen1. The laptop was on AC power with the balanced platform profile. CPU package temperature was 56–58 °C around the runs. Xwayland reported an internal display mode near 60 Hz.

The test used Vulkan Tools 1.4.363 `vkcube` on XCB with FIFO presentation and Mesa Demos 9.0.0 `glxgears` with swap interval 1. Both programs requested 800×600. In separate visual smoke runs, the compositor tiled both scenes to 939×1125. The expected cube and gears rendered on the lab build. Timed window dimensions were not logged. Separate traces of the actual scene processes verified the intended ANV and Mesa GLX libraries. Both scenes reported the Alder Lake GT2 hardware renderer.

| Build | Output evidence |
| --- | --- |
| Stock Mesa 26.3.1 | ANV and GLX loaded from `/nix/store/nc0hbgkzl5lqjg8rp9inyzb4ix5113v1-mesa-26.3.1`. |
| Intel-only Mesa 26.3.1 | Both loaded from `/nix/store/rn3371dj9b5hyvl1iywvz60zlwb9sdw4-mesa-26.3.1`. |

MangoHud 0.8.4 logged one interval per frame for six seconds after a one-second start delay. The disk shader cache was disabled for both builds. The run order was stock, lab, lab, stock, stock, lab for each scene. Every run recorded 360 intervals. This is a fixed-cache presentation baseline. Reused-cache and fresh-cache comparison remains open for a game workload.

## Results

Values are the medians of three runs per scene and build. The p99 ranges show all three per-run estimates. Times are in milliseconds.

| Scene | Mesa | FPS | p50 | p95 | p99 (range) | 1% low FPS |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Vulkan cube | Stock | 60.017 | 16.664 | 17.091 | 17.409 (17.335–17.546) | 56.487 |
| Vulkan cube | Intel-only | 60.017 | 16.667 | 17.131 | 17.500 (17.409–17.819) | 56.014 |
| GLX gears | Stock | 60.013 | 16.665 | 17.334 | 17.626 (17.562–17.840) | 55.641 |
| GLX gears | Intel-only | 60.011 | 16.671 | 17.357 | 17.824 (17.757–17.930) | 55.781 |

Average FPS uses frame count divided by elapsed frame intervals. Percentiles above the median use nearest rank. The 1% low uses the inverse of the mean duration of the slowest four frames in each run. The p99 ranges overlap. These short, refresh-limited scenes establish a presentation baseline. They do not establish a throughput difference.

## Steam capture pilot

The [game capture wrapper](../workloads/proton-scene/) also ran the native Vulkan cube inside Sniper 3.0.20261021.266025. The separate identification run selected the system ANV library for Intel GT2. The timed run yielded 180 intervals, 16.675 ms median, 17.193 ms p95 and 17.596 ms p99. This verifies the logging and adapter identification path inside pressure-vessel. Game execution through Proton and its translation layer were not measured.

## Reproduce

Run with Python 3, MangoHud 0.8.4, Vulkan Tools and Mesa Demos available. The runner requires an active Xwayland or X11 display.

```sh
mkdir -p benchmarks/baselines/local
out=$(mktemp -d benchmarks/baselines/local/native.XXXXXXXX)
benchmarks/workloads/native-scenes/run.sh /run/opengl-driver result-mesa-control "$out"
```

Set `MANGOHUD_BIN` to the host MangoHud executable if it is outside PATH. Keep the raw logs local. Use the [MangoHud configuration reference](https://github.com/flightlessmango/MangoHud/blob/v0.8.4/data/MangoHud.conf) to verify logging options.
