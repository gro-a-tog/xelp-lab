#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 2 || ! -d $1 || ! -d $2 ]]; then
	printf 'Usage: %s MESA_PREFIX EXISTING_OUTPUT_DIRECTORY\n' "$0" >&2
	exit 2
fi
scene=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(realpath "$scene/../../..")
out=$(realpath -- "$2")
driver=$(realpath -- "$1")
[[ ! -e $out/submit.csv ]]
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
export LC_ALL=C MESA_SHADER_CACHE_DISABLE=true VK_LOADER_LAYERS_DISABLE='~implicit~'
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG INTEL_DEBUG XELP_UNUSED_ALLOCATIONS XELP_GRAPHICS_CACHE
glslangValidator -V --target-env vulkan1.3 "$scene/scene.vert" -o "$build/vert.spv"
glslangValidator -V --target-env vulkan1.3 "$scene/traffic.frag" -o "$build/frag.spv"
for stage in vert frag; do spirv-val --target-env vulkan1.3 "$build/$stage.spv"; done
cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/scene" "$scene/scene.c" \
	$(pkg-config --cflags --libs vulkan)
args=("$build/scene" "$build/vert.spv" "$build/frag.spv" 320 180 0 1 256 --discard --submit-probe)
export VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation VK_LOADER_DEBUG=layer VK_LAYER_VALIDATE_SYNC=1
"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" > "$out/validation.log" 2>&1
grep -Fq 'libVkLayer_khronos_validation.so' "$out/validation.log"
grep -Fq 'PASS: final submitted draw matches the CPU reference' "$out/validation.log"
if grep -Eq 'Validation Error|VUID-|SYNC-HAZARD' "$out/validation.log"; then
	printf 'Vulkan validation reported an error. See %s/validation.log\n' "$out" >&2
	exit 1
fi
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG VK_LAYER_VALIDATE_SYNC
{
	uname -sr
	date -u +%FT%TZ
	printf 'driver=%s\n' "$driver"
	awk '/^Cpus_allowed_list:/{print}' /proc/self/status
	for file in /sys/class/power_supply/*/online /sys/firmware/acpi/platform_profile; do
		if [[ -r $file ]]; then printf '%s=%s\n' "$file" "$(cat "$file")"; fi
	done
} > "$out/setup.txt"
printf 'block,unused_allocations,batch_size,sample,cpu_ns,wall_ns,complete_ns\n' > "$out/submit.csv"
counts=(0 128 512)
for block in {1..6}; do
	for index in "${!counts[@]}"; do
		count=${counts[(block - 1 + index) % 3]}
		log=$out/$block-$count.log
		XELP_UNUSED_ALLOCATIONS=$count timeout 12s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" > "$log"
		[[ $(grep -c '^submit,' "$log") == 128 ]]
		grep -Fq 'PASS: final submitted draw matches the CPU reference' "$log"
		sed -n "s/^submit,/$block,/p" "$log" >> "$out/submit.csv"
	done
done
if command -v strace >/dev/null; then
	for count in 0 512; do
		XELP_UNUSED_ALLOCATIONS=$count timeout 15s strace -qq -v -T -e trace=ioctl -o "$out/submit-$count.strace" \
			"$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" > "$out/trace-$count.log"
		grep -Fq 'PASS: final submitted draw matches the CPU reference' "$out/trace-$count.log"
	done
fi
