#!/usr/bin/env bash
# Collect a local PAYDAY 3 session without redirecting existing shader caches.
set -euo pipefail
if [[ $# -eq 0 ]]; then
	printf 'Use as a Steam launch option followed by %%command%% -dx11.\n' >&2
	exit 2
fi
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
python=${XELP_PYTHON:-python3}
command -v "$python" >/dev/null
root=${XELP_PAYDAY3_ROOT:-$here/../../baselines/local/payday3}
umask 077
mkdir -p "$root"
logs=$(mktemp -d "$root/session-$(date -u +%Y%m%dT%H%M%SZ)-XXXX")
logs=$(realpath "$logs")
mkdir "$logs"/{frames,dxvk}
printf '%s\n' "$logs" > "$root/latest.txt"
export MANGOHUD=1 PROTON_LOG=0 DXVK_LOG_LEVEL=info DXVK_LOG_PATH="$logs/dxvk"
unset MANGOHUD_CONFIGFILE DISABLE_MANGOHUD VK_LOADER_DEBUG
export MANGOHUD_CONFIG="fps_only,toggle_logging=Shift_L+F2,autostart_log=1,log_duration=0,log_interval=0,permit_upload=0,upload_logs=0,output_folder=$logs/frames"
for arg in "$@"; do
	if [[ ${arg##*/} == proton && -f ${arg%/*}/version ]]; then
		head -n 1 "${arg%/*}/version" > "$logs/proton-version.txt"
		break
	fi
done
"$python" "$here/payday3-telemetry.py" "$logs" 2>"$logs/sampler-errors.txt" &
sampler=$!
stop_sampler() {
	kill "$sampler" 2>/dev/null || :
	wait "$sampler" 2>/dev/null || :
}
trap stop_sampler EXIT
status=0
"$@" || status=$?
stop_sampler
trap - EXIT
if [[ -f $logs/frame-anchors.csv ]]; then
	shopt -s nullglob
	for frame in "$logs"/frames/*.csv; do
		name=${frame##*/}
		[[ $name != *_summary.csv ]] || continue
		timeline=$logs/${name%.csv}-timeline.csv
		if ! "$python" "$here/summarize-game.py" "$frame" --timeline "$logs" \
			>"$timeline" 2>>"$logs/sampler-errors.txt"; then
			rm -f -- "$timeline"
		fi
	done
fi
exit "$status"
