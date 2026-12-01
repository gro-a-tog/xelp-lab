#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
mode=${3:-}
if [[ $# -lt 2 || $# -gt 3 || ! -d $1 || ! -d $2 ||
      ( $# == 3 && $mode != --validate && $mode != --traffic && $mode != --validate-traffic && $mode != --traffic-discard &&
        $mode != --traffic-sweep && $mode != --traffic-sweep-fixed &&
        $mode != --sync-probe && $mode != --validate-sync && $mode != --traffic-sweep-reuse && $mode != --validate-traffic-reuse &&
        $mode != --traffic-sweep-reuse-controlled && $mode != --validate-traffic-reuse-controlled &&
        $mode != --traffic-regions && $mode != --traffic-regions-noccs && $mode != --validate-traffic-regions &&
        $mode != --traffic-regions-fixed-area && $mode != --validate-traffic-regions-fixed-area &&
        $mode != --traffic-regions-batched && $mode != --validate-traffic-regions-batched ) ]]; then
	printf 'Usage: %s MESA_PREFIX EXISTING_OUTPUT_DIRECTORY [--validate|--traffic|--traffic-discard|--traffic-sweep|--traffic-sweep-fixed|--validate-traffic|--sync-probe|--validate-sync|--traffic-sweep-reuse|--validate-traffic-reuse|--traffic-sweep-reuse-controlled|--validate-traffic-reuse-controlled|--traffic-regions|--traffic-regions-noccs|--validate-traffic-regions|--traffic-regions-fixed-area|--validate-traffic-regions-fixed-area|--traffic-regions-batched|--validate-traffic-regions-batched]\n' "$0" >&2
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
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG MANGOHUD XELP_FIXED_RENDER_AREA XELP_BATCH_REGIONS
if [[ $mode == *reuse* || $mode == *regions* ]]; then unset INTEL_DEBUG; fi
if [[ $mode == *-regions-batched ]]; then export XELP_BATCH_REGIONS=1; fi
if [[ $mode == *-regions-fixed-area || $mode == *-regions-batched ]]; then export XELP_FIXED_RENDER_AREA=1; fi
if [[ $mode == --traffic-regions-noccs ]]; then export INTEL_DEBUG=noccs; fi
fragment=scene.frag
if [[ $mode == *traffic* || $mode == *sync* ]]; then fragment=traffic.frag; fi
load_options=()
case $mode in
	--traffic-discard|--traffic-sweep) load_options=(--discard) ;;
	--traffic-sweep-fixed|--traffic-sweep-reuse) load_options=(--discard --fixed-target) ;;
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
	if [[ $mode == --validate-traffic-reuse ]]; then cases=('320 180 0 4 256 --discard --rotate-targets'); fi
	if [[ $mode == --validate-traffic-reuse-controlled ]]; then
		cases=('320 180 0 4 256 --discard --reuse-1' '320 180 0 4 256 --discard --reuse-2'
		       '320 180 0 4 256 --discard --reuse-3')
	fi
	if [[ $mode == --validate-traffic-regions* ]]; then
		cases=('320 180 0 4 256 --discard --single-region' '320 180 0 4 256 --discard --split-regions'
		       '320 180 0 2 256 --discard --split-images')
	fi
	if [[ $mode == --validate-sync ]]; then
		cases=('320 180 0 4 256 --discard --sync-broad' '320 180 0 4 256 --discard --sync-color'
		       '320 180 0 4 256 --discard --sync-grouped')
	fi
	for index in "${!cases[@]}"; do
		read -r -a params <<< "${cases[index]}"
		log=$out/validation-$index.log
		"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" "${params[@]}" "${load_options[@]}" > "$log" 2>&1
		grep -Fq 'libVkLayer_khronos_validation.so' "$log"
		pixels=57600
		if [[ $mode == --validate-traffic-reuse ]]; then pixels=172800; fi
		if [[ $mode == --validate-traffic-reuse-controlled ]]; then pixels=$((57600 * (index + 1))); fi
		if [[ $mode == --validate-traffic-regions* && $index != 0 ]]; then pixels=115200; fi
		grep -Fq "PASS: $pixels pixels" "$log"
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
if [[ $mode == --sync-probe ]]; then probe=(320 180 0 4 256 --discard --sync-color); fi
"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" "${probe[@]}" > "$out/provenance.log" 2>&1
grep -q '^PASS:' "$out/provenance.log"
snapshot() {
	date -u +%FT%TZ
	cat /proc/loadavg
	for f in /sys/firmware/acpi/platform_profile /sys/class/power_supply/*/{online,status,capacity}; do
		if [[ -r $f ]]; then printf '%s %s\n' "$f" "$(cat "$f")"; fi
	done
	if command -v sensors >/dev/null; then sensors | awk '/Package id/{print}'; fi
}
{ uname -sr; printf 'driver=%s\nmode=%s\nINTEL_DEBUG=%s\n' "$driver" "${mode:-arithmetic}" "${INTEL_DEBUG:-}"; snapshot; } > "$out/setup.txt"
if [[ $mode == --sync-probe ]]; then
	printf 'block,width,height,scope,group,gpu_ns_per_draw\n' > "$out/frames.csv"
	scopes=(broad color grouped)
	for block in 1 2 3; do
		for dimensions in '1280 720' '1920 1080'; do
			read -r width height <<< "$dimensions"
			for index in "${!scopes[@]}"; do
				scope=${scopes[(index + block - 1) % ${#scopes[@]}]}
				log=$out/$block-${width}x$height-$scope.log
				timeout 8s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" \
					"$width" "$height" 0 4 256 --discard "--sync-$scope" > "$log"
				[[ $(grep -c '^sync,' "$log") == 6 ]]
				grep -Fq "PASS: $((width * height)) pixels" "$log"
				sed -n "s/^sync,/$block,/p" "$log" >> "$out/frames.csv"
			done
		done
	done
	for scope in "${scopes[@]}"; do
		INTEL_DEBUG=pc timeout 8s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" \
			320 180 0 4 256 --discard "--sync-$scope" > "$out/trace-$scope.log" 2>&1
		grep -Fq 'PASS: 57600 pixels' "$out/trace-$scope.log"
	done
	snapshot >> "$out/setup.txt"
	exit 0
fi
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
if [[ $mode == --traffic-sweep-reuse-controlled ]]; then
	cases=('960 540 0 4 256' '1120 630 0 4 256' '1200 675 0 4 256'
	       '1280 720 0 4 256' '1360 765 0 4 256' '1440 810 0 4 256' '1920 1080 0 4 256')
fi
if [[ $mode == --traffic-regions* ]]; then
	cases=('960 540 0 4 256' '1120 630 0 4 256' '1280 720 0 4 256' '1440 810 0 4 256'
	       '1120 630 0 2 256' '1280 720 0 2 256' '1440 810 0 2 256')
	header+=,region_case
fi
if [[ $mode == --traffic-sweep-reuse* ]]; then header+=,targets; fi
printf '%s\n' "$header" > "$out/frames.csv"
for ((block = 1; block <= ${#cases[@]}; block++)); do
	for index in "${!cases[@]}"; do
		# Rotate the order so each case runs once in each position.
		read -r -a params <<< "${cases[(index + block - 1) % ${#cases[@]}]}"
		variants=(1)
		if [[ $mode == --traffic-sweep-reuse ]]; then
			variants=(1 3)
			if (( (block + index) % 2 )); then variants=(3 1); fi
		fi
		if [[ $mode == --traffic-sweep-reuse-controlled || $mode == --traffic-regions* ]]; then
			order=$(((block + index - 1) % 3))
			variants=("$((1 + order))" "$((1 + (order + 1) % 3))" "$((1 + (order + 2) % 3))")
			if (( block % 2 == 0 )); then variants=("${variants[2]}" "${variants[1]}" "${variants[0]}"); fi
		fi
		for targets in "${variants[@]}"; do
			options=("${load_options[@]}")
			if (( targets == 3 )); then options=(--discard --rotate-targets); fi
			if [[ $mode == --traffic-sweep-reuse-controlled ]]; then options=(--discard "--reuse-$targets"); fi
			checked_regions=$targets
			if [[ $mode == --traffic-regions* ]]; then
				region_options=(--single-region --split-regions --split-images)
				options=(--discard "${region_options[targets - 1]}")
				if (( targets == 3 )); then checked_regions=2; fi
			fi
			log=$out/$block-${params[0]}x${params[1]}-$index-$targets.log
			timeout 15s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" \
				"${params[@]}" "${options[@]}" > "$log"
			[[ $(grep -c "^$marker," "$log") == 20 ]]
			grep -Fq "PASS: $((params[0] * params[1] * checked_regions)) pixels" "$log"
			suffix=
			if [[ $mode == --traffic-sweep-reuse* || $mode == --traffic-regions* ]]; then suffix=,$targets; fi
			sed -n "s/^$marker,\(.*\)$/$block,\1$suffix/p" "$log" >> "$out/frames.csv"
		done
	done
done
snapshot >> "$out/setup.txt"
