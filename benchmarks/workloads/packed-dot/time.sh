#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 || ! -r $1 || ! -d $2 ]]; then
	printf 'Usage: %s INTEL_ICD EXISTING_OUTPUT_DIRECTORY\n' "$0" >&2
	exit 2
fi
workload=$(dirname -- "${BASH_SOURCE[0]}")
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
unset VK_ICD_FILENAMES VK_ADD_DRIVER_FILES
export VK_DRIVER_FILES
VK_DRIVER_FILES=$(realpath -- "$1")
export MESA_SHADER_CACHE_DISABLE=true
output=$2

cc -O2 -std=c11 -Wall -Wextra -Werror -o "$build/inspect" "$workload/inspect.c" \
	$(pkg-config --cflags --libs vulkan)
for variant in packed scalar control; do
	awk -v variant="$variant" '
		$0 != "DOT_STEP" { print; next }
		variant == "packed" { print "%delta = OpSDot %i %value %bi PackedVectorFormat4x8Bit"; next }
		variant == "control" { print "%delta = OpCopyObject %i %bi"; next }
		{
			split("0 8 16 24", offsets)
			for (lane = 1; lane <= 4; lane++) {
				printf "%%av%d = OpBitFieldSExtract %%i %%value %%c%s %%c8\n", lane, offsets[lane]
				printf "%%bv%d = OpBitFieldSExtract %%i %%bi %%c%s %%c8\n", lane, offsets[lane]
				printf "%%prod%d = OpIMul %%i %%av%d %%bv%d\n", lane, lane, lane
			}
			print "%pair1 = OpIAdd %i %prod1 %prod2"
			print "%pair2 = OpIAdd %i %prod3 %prod4"
			print "%delta = OpIAdd %i %pair1 %pair2"
		}
	' "$workload/timing.spvasm.in" > "$build/$variant.spvasm"
	spirv-as --target-env vulkan1.3 -o "$build/$variant.spv" "$build/$variant.spvasm"
	spirv-val --target-env vulkan1.3 "$build/$variant.spv"
	"$build/inspect" "$build/$variant.spv" > "$output/$variant.txt"
done

printf 'block,variant,invocations,local_size,iterations,timestamp_bits,timestamp_period_ns,gpu_ns\n' > "$output/timestamps.csv"
orders=('packed scalar control' 'packed control scalar' 'scalar packed control'
        'scalar control packed' 'control packed scalar' 'control scalar packed')
for ((block = 0; block < 12; block++)); do
	IFS=' ' read -r -a order <<< "${orders[block % ${#orders[@]}]}"
	for variant in "${order[@]}"; do
		mode=--dot
		if [[ $variant == control ]]; then mode=--control; fi
		result=$("$build/inspect" "$build/$variant.spv" "$mode")
		sample=${result##*$'\n'}
		[[ $sample == sample,* ]] || { printf '%s\n' "$result" >&2; exit 1; }
		printf '%s,%s,%s\n' "$((block + 1))" "$variant" "${sample#sample,*,}" >> "$output/timestamps.csv"
	done
done
