#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 3 || ! -d $1 || ! -d $2 || ! -d $3 ]]; then
	printf 'Usage: %s CONTROL_MESA CANDIDATE_MESA EXISTING_OUTPUT_DIRECTORY\n' "$0" >&2
	exit 2
fi
scene=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(realpath "$scene/../../..")
out=$(realpath -- "$3")
if [[ -e $out/graphics-cache.csv ]]; then
	printf 'Use a new output directory.\n' >&2
	exit 2
fi
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
export LC_ALL=C MESA_SHADER_CACHE_DISABLE=true VK_LOADER_LAYERS_DISABLE='~implicit~'
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG INTEL_DEBUG XELP_GRAPHICS_CACHE XELP_GRAPHICS_CACHE_SEED XELP_GRAPHICS_TRACE
for stage in vert frag; do
	glslangValidator -V --target-env vulkan1.3 "$scene/scene.$stage" -o "$build/$stage.spv"
	spirv-val --target-env vulkan1.3 "$build/$stage.spv"
done
cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/scene" "$scene/scene.c" \
	$(pkg-config --cflags --libs vulkan)
args=("$build/scene" "$build/vert.spv" "$build/frag.spv" 320 180 32)
declare -A drivers=([control]="$(realpath -- "$1")" [candidate]="$(realpath -- "$2")")
{
	uname -sr
	date -u +%FT%TZ
	awk '/^Cpus_allowed_list:/{print}' /proc/self/status
	for name in control candidate; do printf '%s=%s\n' "$name" "${drivers[$name]}"; done
	for status in /sys/class/power_supply/*/online /sys/firmware/acpi/platform_profile; do
		if [[ -r $status ]]; then printf '%s=%s\n' "$status" "$(cat "$status")"; fi
	done
} > "$out/setup.txt"
for name in control candidate; do
	XELP_GRAPHICS_CACHE="$out/$name.bin" XELP_GRAPHICS_CACHE_SEED=1 \
		"$repo/scripts/verify-mesa" "${drivers[$name]}" vulkan 64 -- "${args[@]}" > "$out/seed-$name.log" 2>&1
	grep -Eq '^graphics-cache,1,[0-9]+,0$' "$out/seed-$name.log"
	grep -Fq 'PASS: 57600 pixels' "$out/seed-$name.log"
done
printf 'block,driver,call,wall_ns,app_cache_hit\n' > "$out/graphics-cache.csv"
for block in {1..12}; do
	if ((block % 2)); then order=(control candidate); else order=(candidate control); fi
	for name in "${order[@]}"; do
		log=$out/$block-$name.log
		XELP_GRAPHICS_CACHE="$out/$name.bin" timeout 8s \
			"$repo/scripts/with-mesa" "${drivers[$name]}" vulkan 64 -- "${args[@]}" > "$log"
		[[ $(grep -Ec '^graphics-cache,[12],[0-9]+,1$' "$log") == 2 ]]
		grep -Fq 'PASS: 57600 pixels' "$log"
		sed -n "s/^graphics-cache,/$block,$name,/p" "$log" >> "$out/graphics-cache.csv"
	done
done
if command -v strace >/dev/null; then
	for name in control candidate; do
		XELP_GRAPHICS_CACHE="$out/$name.bin" XELP_GRAPHICS_TRACE=1 timeout 8s \
			strace -qq -yy -T -e trace=ioctl,mmap,write -o "$out/$name.strace" \
			"$repo/scripts/with-mesa" "${drivers[$name]}" vulkan 64 -- "${args[@]}" \
			> "$out/$name-traced.log" 2> "$out/$name-traced-phases.log"
		grep -Fq 'PASS: 57600 pixels' "$out/$name-traced.log"
	done
fi
