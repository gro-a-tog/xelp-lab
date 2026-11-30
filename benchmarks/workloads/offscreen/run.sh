#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
if [[ $# -lt 2 || $# -gt 3 || ! -d $1 || ! -d $2 || ( $# == 3 && $3 != --validate ) ]]; then
	printf 'Usage: %s MESA_PREFIX EXISTING_OUTPUT_DIRECTORY [--validate]\n' "$0" >&2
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
for stage in vert frag; do
	glslangValidator -V --target-env vulkan1.3 "$scene/scene.$stage" -o "$build/$stage.spv"
	spirv-val --target-env vulkan1.3 "$build/$stage.spv"
done
cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/scene" "$scene/scene.c" \
	$(pkg-config --cflags --libs vulkan)
args=("$build/scene" "$build/vert.spv" "$build/frag.spv")
if [[ ${3:-} == --validate ]]; then
	export VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation VK_LOADER_DEBUG=layer
	export VK_LAYER_VALIDATE_SYNC=1
	"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" 320 180 32 > "$out/validation.log" 2>&1
	grep -Fq 'libVkLayer_khronos_validation.so' "$out/validation.log"
	grep -Fq 'PASS: 57600 pixels' "$out/validation.log"
	if grep -Eq 'Validation Error|VUID-|SYNC-HAZARD' "$out/validation.log"; then
		printf 'Vulkan validation reported an error. See %s/validation.log\n' "$out" >&2
		exit 1
	fi
	printf 'PASS: Khronos validation and CPU pixel check\n'
	exit 0
fi
"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" 320 180 32 > "$out/provenance.log" 2>&1
grep -q '^PASS:' "$out/provenance.log"
snapshot() {
	date -u +%FT%TZ
	cat /proc/loadavg
	for f in /sys/firmware/acpi/platform_profile /sys/class/power_supply/*/online; do
		if [[ -r $f ]]; then printf '%s %s\n' "$f" "$(cat "$f")"; fi
	done
	if command -v sensors >/dev/null; then sensors | awk '/Package id/{print}'; fi
}
{ uname -sr; printf 'driver=%s\n' "$driver"; snapshot; } > "$out/setup.txt"
printf 'block,width,height,iterations,frame,gpu_ns\n' > "$out/frames.csv"
cases=('640 360 0' '1280 720 0' '1920 1080 0' '1280 720 32' '1280 720 128')
for block in {1..5}; do
	for index in "${!cases[@]}"; do
		# Rotate the order so each case runs once in each position.
		read -r width height iterations <<< "${cases[(index + block - 1) % ${#cases[@]}]}"
		log=$out/$block-${width}x$height-$iterations.log
		timeout 15s "$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}" \
			"$width" "$height" "$iterations" > "$log"
		[[ $(grep -c '^sample,' "$log") == 20 ]]
		grep -Fq "PASS: $((width * height)) pixels" "$log"
		sed -n "s/^sample,/$block,/p" "$log" >> "$out/frames.csv"
	done
done
snapshot >> "$out/setup.txt"
