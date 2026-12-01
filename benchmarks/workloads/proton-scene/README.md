# Proton scene capture

The capture wrapper starts the passed command with separate Mesa, DXVK, and VKD3D-Proton cache directories. It clears Vulkan ICD overrides so the runtime can select the installed driver. Start with one fixed scene and the system ANV build. Use the same Proton version, Direct3D mode, scene, camera, output size, and graphics settings for all runs.

PAYDAY 3 is a candidate for this machine. Use a fixed camera at the same point in a private or solo tutorial. Reproduce the scene before collecting timing. Starbreeze reports that the game requires a connection and has no full offline mode. The lab has no verified unattended replay for this title. [Starbreeze support](https://support.starbreeze.com/hc/en-us/articles/38118641588241-Why-is-the-game-always-online-Will-there-be-an-offline-mode)

## Identify the game path

From the project root, create a local log directory and cache root. Use an absolute path in the temporary Steam launch option so it works from the game directory.

```sh
repo=$PWD
root=$repo/benchmarks/baselines/local/proton-test
mkdir -p "$root"/{identify,frames,cache}
printf '"%s" "%s" "%s" identify -- %%command%%\n' \
  "$repo/benchmarks/workloads/proton-scene/capture.sh" "$root/identify" "$root/cache"
```

Use the printed launch option for one separate identification run. Record the Proton and runtime builds, Direct3D path, game build, Vulkan adapter, and selected ICD. While the game is at the test scene, inspect the maps of the game process you own. Replace `PID` with the game process ID.

```sh
rg 'libvulkan_intel\.so|/(dxgi|d3d11|d3d12(core)?)\.dll' /proc/PID/maps
```

Save only the relevant lines locally. The game log should identify the selected GPU and translation layer. A mapped driver by itself can appear during device enumeration. Keep verbose diagnostics out of the timed run.

## Time a fixed scene

Use the same launch option with `manual` in place of `identify` and a unique frame log directory for each run. Press Shift+F2 at the selected scene and hold the camera for 30 seconds. The wrapper disables frame log uploads. Analyze the raw CSV with:

```sh
python3 benchmarks/workloads/native-scenes/summarize.py PATH_TO_RAW_CSV
```

For the first timed run, use a new empty cache root for the selected driver and translation-layer combination. Use the same root for its warm repeat. Keep the game and Steam-managed pipeline caches in place. Record their state if known and describe the comparison as fresh versus reused **redirected driver caches**. Keep the identification run on a different cache root so it cannot warm the test. Check whether the selected translation layer created cache files in the expected directory.

Repeat the fresh and warm pair at least three times with separate cache roots. Record foreground and background conditions. Restore the original Steam launch option after capture. The `auto` mode is for a short runtime probe. It starts logging after one second and lasts three seconds.

Cache controls are documented by [Mesa](https://docs.mesa3d.org/envvars.html), [DXVK](https://github.com/doitsujin/dxvk), and [VKD3D-Proton](https://github.com/HansKristian-Work/vkd3d-proton).

## PAYDAY 3 DX11 co-op capture

Use `payday3.sh` outside `%command%` and append `-dx11` after it.
Starbreeze documents this flag. Keep the existing Proton version, caches,
graphics settings and frame cap for a normal-play baseline. Restore the
previous launch options after capture. [Starbreeze DX11 flag](https://www.paydaythegame.com/news/payday3/2024/02/update-1-1-1/)

```text
XELP_PYTHON="/absolute/path/to/python3" "/absolute/path/to/xelp-lab/benchmarks/workloads/proton-scene/payday3.sh" %command% -dx11
```

The wrapper creates a private directory under
`benchmarks/baselines/local/payday3/`. The `latest.txt` pointer names the
most recent run. MangoHud starts per-frame logging automatically, displays
FPS, and streams raw frame intervals to disk. The optional Shift+F2
logging toggle can split a session. Raw logs are available on ordinary
exit even if MangoHud does not write its own summary. The wrapper does
not redirect shader caches or modify the FPS cap. [MangoHud 0.8.4 logging](https://github.com/flightlessmango/MangoHud/blob/v0.8.4/src/logging.cpp)

- `frames/` contains per-frame intervals and elapsed nanoseconds. Use the
  native-scenes summarizer for average FPS, 1% lows, and p50/p95/p99
  frame time for a full clip. Menus, loading, and active heists should
  be treated as separate intervals during analysis.
- `telemetry.csv` samples every 250 ms while the game process is visible
  and every second before detection. It records iGPU clocks,
  game CPU ticks and resident pages, package temperature, system CPU
  ticks, available RAM, AC state, and available battery power. It also
  records the three threads with the largest CPU tick deltas, major page
  faults, physical storage bytes read, and sampler cost. Game DRM
  render-engine time is cumulative and is reported only if DRM fdinfo
  exposes it. Coverage can change when the game closes DRM clients.
  Package energy also stays blank if the read is denied. CPU tick fields
  use the host's clock ticks per second. Memory pages use the host page
  size. Record temperature as package temperature, not GPU temperature.
- `dxvk/`, `driver-maps.txt`, and the optional `proton-version.txt`
  identify the API, translation layer, selected adapter, and mapped
  libraries when available. Use the game DXVK device log to verify
  selection. A mapped driver alone does not prove it was selected.
  [DXVK logging](https://github.com/doitsujin/dxvk#logs)
- `settings.txt` is a startup snapshot of allowlisted rendering keys
  and the Steam build ID. Voice, chat, and gameplay video are outside
  the capture. Keep raw files local.

The sampler estimates each frame log's start time from a matched file
write timestamp and elapsed value. It saves the estimate inputs in
`frame-anchors.csv`. At normal exit the wrapper generates a
`*-timeline.csv` beside the raw files. Each row counts frames whose
logging timestamps end in the host sample interval. The row includes
slow-frame counts, the worst valid frame, render activity, CPU time,
thread names and ticks, and I/O deltas when available. The render delta
is blank when the DRM client set changes. File-write alignment is
approximate. This timeline can show what coincided with a stall.
Attribution to a shader, submit, or asset still needs a targeted trace.
Keep mixed co-op runs separate from scene-controlled A/B runs.

The wrapper emitted 233 frame records in a Sniper Vulkan cube smoke
test on the active ANV adapter. The PAYDAY 3 DX11 path remains to be
verified from a real session.
