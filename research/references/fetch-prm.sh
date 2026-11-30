#!/usr/bin/env bash
set -euo pipefail

references=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cache=${1:-"$references/../../.cache/references"}
mkdir -p -- "$cache"
staging=$(mktemp -d -- "$cache/.fetch.XXXXXXXX")
trap 'rm -r -- "$staging"' EXIT

check_pdf() {
	local expected=$1 pdf=$2
	sha256sum --check --status <<< "$expected  $pdf"
}

{
	read -r header
	while IFS=$'\t' read -r digest name url; do
		pdf="$cache/$name.pdf"
		if [[ ! -f "$pdf" ]] || ! check_pdf "$digest" "$pdf"; then
			curl --fail --silent --show-error --location --proto '=https' \
				--max-time 90 --output "$staging/$name.pdf" -- "$url"
			if ! check_pdf "$digest" "$staging/$name.pdf"; then
				printf 'Checksum mismatch for %s\n' "$url" >&2
				exit 1
			fi
			mv -- "$staging/$name.pdf" "$pdf"
		fi
		pdftotext -layout "$pdf" "$staging/$name.txt"
		mv -- "$staging/$name.txt" "$cache/$name.txt"
	done
} < "$references/prm.tsv"
