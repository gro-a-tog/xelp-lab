#!/usr/bin/env bash
# Build the unprivileged workload and wait for a separate perf capture.
set -euo pipefail
if [[ $# -lt 2 || $# -gt 3 || ! -d $1 || ! -d $2 || ( $# == 3 && $3 != --check ) ]]; then
	printf 'Usage: %s MESA_PREFIX EXISTING_OUTPUT_DIRECTORY [--check]\n' "$0" >&2
	exit 2
fi
scene=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(realpath "$scene/../../..")
out=$(realpath -- "$2")
driver=$(realpath -- "$1")
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
export LC_ALL=C MESA_SHADER_CACHE_DISABLE=true VK_LOADER_LAYERS_DISABLE='~implicit~'
unset VK_INSTANCE_LAYERS VK_LOADER_DEBUG MANGOHUD INTEL_DEBUG
for stage in vert frag; do
	shader=scene.vert
	if [[ $stage == frag ]]; then shader=traffic.frag; fi
	glslangValidator -V --target-env vulkan1.3 "$scene/$shader" -o "$build/$stage.spv"
	spirv-val --target-env vulkan1.3 "$build/$stage.spv"
done
cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/scene" "$scene/scene.c" \
	$(pkg-config --cflags --libs vulkan)
args=("$build/scene" "$build/vert.spv" "$build/frag.spv")
"$repo/scripts/verify-mesa" "$driver" vulkan 64 -- "${args[@]}" 320 180 0 4 256 --discard --fixed-target \
	>"$out/provenance.log" 2>&1
grep -Fq 'PASS: 57600 pixels' "$out/provenance.log"
{
	uname -sr
	printf 'driver=%s\n' "$driver"
	date -u +%FT%TZ
	for f in /sys/class/power_supply/*/{online,status} /sys/firmware/acpi/platform_profile; do
		if [[ -r $f ]]; then printf '%s %s\n' "$f" "$(cat "$f")"; fi
	done
} > "$out/setup.txt"
args=("$repo/scripts/with-mesa" "$driver" vulkan 64 -- "${args[@]}")
if [[ ${3:-} == --check ]]; then
	timeout 6s "${args[@]}" 640 360 0 4 256 --discard --imc >"$out/check.log"
	grep -Fq 'PASS: 230400 pixels' "$out/check.log"
	grep '^window,' "$out/check.log"
else
	python3 "$scene/imc.py" collect "$out" "${args[@]}"
fi
