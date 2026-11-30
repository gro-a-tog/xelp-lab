#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
mode=${3:-}
if [[ $# -lt 2 || $# -gt 3 || ! -d $1 || ! -d $2 ||
      ( $# == 3 && $mode != --validate && $mode != --traffic && $mode != --validate-traffic && $mode != --traffic-discard &&
        $mode != --traffic-sweep && $mode != --traffic-sweep-fixed ) ]]; then
	printf 'Usage: %s MESA_PREFIX EXISTING_OUTPUT_DIRECTORY [--validate|--traffic|--traffic-discard|--traffic-sweep|--traffic-sweep-fixed|--validate-traffic]\n' "$0" >&2
	exit 2
fi
scene=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(realpath "$scene/../../..")
out=$(realpath -- "$2")
if [[ -e $out/frames.csv ]]; then
	printf 'Use a new output directory to keep existing measurements.\n' >&2
	exit 2
fi
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
driver=$(realpath -- "$1")
export MESA_SHADER_CACHE_DISABLE=true VK_LOADER_LAYERS_DISABLE='~implicit~'
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG MANGOHUD
fragment=scene.frag
if [[ $mode == *traffic* ]]; then fragment=traffic.frag; fi
load_options=()
case $mode in
	--traffic-discard|--traffic-sweep) load_options=(--discard) ;;
	--traffic-sweep-fixed) load_options=(--discard --fixed-target) ;;
esac
glslangValidator -V --target-env vulkan1.3 "$scene/scene.vert" -o "$build/vert.spv"
glslangValidator -V --target-env vulkan1.3 "$scene/$fragment" -o "$build/frag.spv"
for stage in vert frag; do spirv-val --target-env vulkan1.3 "$build/$stage.spv"; done
cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/scene" "$scene/scene.c" \
	$(pkg-config --cflags --libs vulkan)
args=("$build/scene" "$build/vert.spv" "$build/frag.spv")
if [[ $mode == --validate* ]]; then
	export VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation VK_LOADER_DEBUG=layer
	export VK_LAYER_VALIDATE_SYNC=1
	cases=('320 180 32')
	if [[ $mode == --validate-traffic ]]; then cases=('320 180 8 1 2048' '320 180 0 2 256' '320 180 0 4 256 --discard' '320 180 0 4 256 --discard --fixed-target'); fi
	for index in "${!cases[@]}"; do
		read -r -a params <<< "${cases[index]}"
		log=$out/validation-$index.log
		"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" "${params[@]}" "${load_options[@]}" > "$log" 2>&1
		grep -Fq 'libVkLayer_khronos_validation.so' "$log"
		grep -Fq 'PASS: 57600 pixels' "$log"
		if grep -Eq 'Validation Error|VUID-|SYNC-HAZARD' "$log"; then
			printf 'Vulkan validation reported an error. See %s\n' "$log" >&2
			exit 1
		fi
	done
	printf 'PASS: Khronos validation and CPU pixel check\n'
	exit 0
fi
probe=(320 180 32)
if [[ $mode == --traffic* ]]; then probe=(320 180 8 1 256); fi
"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" "${probe[@]}" > "$out/provenance.log" 2>&1
grep -q '^PASS:' "$out/provenance.log"
snapshot() {
	date -u +%FT%TZ
	cat /proc/loadavg
	for f in /sys/firmware/acpi/platform_profile /sys/class/power_supply/*/online; do
		if [[ -r $f ]]; then printf '%s %s\n' "$f" "$(cat "$f")"; fi
	done
	if command -v sensors >/dev/null; then sensors | awk '/Package id/{print}'; fi
}
{ uname -sr; printf 'driver=%s\nmode=%s\nINTEL_DEBUG=%s\n' "$driver" "${mode:-arithmetic}" "${INTEL_DEBUG:-}"; snapshot; } > "$out/setup.txt"
header=block,width,height,iterations,frame,gpu_ns
marker=sample
cases=('640 360 0' '1280 720 0' '1920 1080 0' '1280 720 32' '1280 720 128')
if [[ $mode == --traffic* ]]; then
	header=block,width,height,fetches,target_bytes,texture_side,frame,gpu_ns
	marker=traffic
	cases=('1280 720 1 1 2048' '1280 720 4 1 2048' '1280 720 8 1 2048' '1280 720 8 1 256'
	       '1920 1080 0 1 256' '1920 1080 0 2 256' '1920 1080 0 4 256' '1280 720 0 4 256')
fi
if [[ $mode == --traffic-sweep* ]]; then
	cases=('1280 720 0 4 256' '1440 810 0 4 256' '1536 864 0 4 256'
	       '1600 900 0 4 256' '1664 936 0 4 256' '1792 1008 0 4 256' '1920 1080 0 4 256')
fi
printf '%s\n' "$header" > "$out/frames.csv"
for ((block = 1; block <= ${#cases[@]}; block++)); do
	for index in "${!cases[@]}"; do
		# Rotate the order so each case runs once in each position.
		read -r -a params <<< "${cases[(index + block - 1) % ${#cases[@]}]}"
		log=$out/$block-${params[0]}x${params[1]}-$index.log
		timeout 15s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" \
			"${params[@]}" "${load_options[@]}" > "$log"
		[[ $(grep -c "^$marker," "$log") == 20 ]]
		grep -Fq "PASS: $((params[0] * params[1])) pixels" "$log"
		sed -n "s/^$marker,/$block,/p" "$log" >> "$out/frames.csv"
	done
done
snapshot >> "$out/setup.txt"
