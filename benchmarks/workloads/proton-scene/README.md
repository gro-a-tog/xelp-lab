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
