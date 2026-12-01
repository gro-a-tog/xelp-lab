"""Summarize a MangoHud frame log, including optional elapsed-time windows."""

import argparse
import bisect
import csv
import math
import os
import statistics
import sys
from pathlib import Path


def frames(path):
	with path.open(newline="") as source:
		rows = csv.reader(source)
		for row in rows:
			if {"frametime", "elapsed"} <= set(row):
				frame, elapsed = row.index("frametime"), row.index("elapsed")
				break
		else:
			raise ValueError("Missing MangoHud frame columns")
		samples = [(int(row[elapsed]) / 1e9, float(row[frame])) for row in rows]
	if len(samples) < 2 or any(a[0] >= b[0] for a, b in zip(samples, samples[1:])):
		raise ValueError("Need two or more strictly ordered frame samples")
	return samples


def summary(samples, begin, end):
	window = [(stamp, frame) for stamp, frame in samples if begin <= stamp <= end]
	if len(window) < 2:
		raise ValueError(f"Window {begin:g} to {end:g} contains fewer than two frames")
	clip_ms = samples[-1][0] * 1000
	values = sorted(frame for _, frame in window if math.isfinite(frame) and 0 < frame <= clip_ms)
	if not values:
		raise ValueError("Window contains no plausible frame intervals")
	count = len(values)
	slowest = values[-math.ceil(count / 100):]
	fps = (len(window) - 1) / (window[-1][0] - window[0][0])
	return (f"{begin:g}", f"{end:g}", len(window), len(window) - count,
		f"{fps:.2f}", f"{1000 / statistics.mean(slowest):.2f}",
		*(f"{values[math.ceil(count * q) - 1]:.2f}" for q in (0.50, 0.95, 0.99)),
		sum(frame > 50 for frame in values), sum(frame > 100 for frame in values))


def timeline(writer, samples, log, directory):
	with (directory / "frame-anchors.csv").open(newline="") as source:
		anchor = next((row for row in csv.DictReader(source) if row["frame_log"] == log.name), None)
	if anchor is None:
		raise ValueError(f"No clock anchor for {log.name}")
	origin = int(anchor["mtime_unix_ns"]) - int(anchor["frame_elapsed_ns"])
	origin += int(anchor["monotonic_minus_unix_ns"])
	with (directory / "telemetry.csv").open(newline="") as source:
		host = list(csv.DictReader(source))
	stamps = [int(row["monotonic_ns"]) for row in host]
	buckets = {}
	clip_ms = samples[-1][0] * 1000
	for elapsed, frame in samples:
		stamp = origin + round(elapsed * 1e9)
		index = bisect.bisect_left(stamps, stamp)
		if 0 < index < len(stamps):
			buckets.setdefault(index, []).append(frame)

	writer.writerow(("start_s", "end_s", "frames", "invalid_frames", "over_50_ms", "over_100_ms",
			 "worst_ms", "render_busy_pct", "game_cpu_cores", "gpu_actual_mhz",
			 "package_millic", "top_threads", "major_faults", "storage_read_bytes", "sample_cost_us"))
	for index, values in buckets.items():
		a, b = host[index - 1:index + 1]
		start, end = stamps[index - 1:index + 1]
		duration = end - start
		valid = [value for value in values if math.isfinite(value) and 0 < value <= clip_ms]
		cpu, busy, faults, storage = "", "", "", ""
		if duration > 0 and a["game_pid"] and a["game_pid"] == b["game_pid"]:
			ticks = sum(int(b[key]) - int(a[key]) for key in ("game_user_ticks", "game_system_ticks"))
			if ticks >= 0:
				cpu = f"{ticks * 1e9 / duration / os.sysconf('SC_CLK_TCK'):.2f}"
			if a["drm_client_ids"] and a["drm_client_ids"] == b["drm_client_ids"]:
				render = int(b["drm_render_ns"]) - int(a["drm_render_ns"])
				if render >= 0:
					busy = f"{100 * render / duration:.1f}"
			if a["game_major_faults"] and b["game_major_faults"]:
				faults = max(0, int(b["game_major_faults"]) - int(a["game_major_faults"]))
			if a["game_storage_read_bytes"] and b["game_storage_read_bytes"]:
				storage = max(0, int(b["game_storage_read_bytes"]) - int(a["game_storage_read_bytes"]))
		writer.writerow((f"{(start - origin) / 1e9:.3f}", f"{(end - origin) / 1e9:.3f}",
				 len(values), len(values) - len(valid), sum(value > 50 for value in valid),
				 sum(value > 100 for value in valid), f"{max(valid):.2f}" if valid else "",
				 busy, cpu, b["gpu_actual_mhz"], b["package_millic"],
				 b["top_threads"], faults, storage, b["sample_cost_us"]))


if __name__ == "__main__":
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("log", type=Path)
	mode = parser.add_mutually_exclusive_group()
	mode.add_argument("--window", type=float, nargs=2, action="append", metavar=("START", "END"))
	mode.add_argument("--timeline", type=Path, metavar="SESSION_DIR")
	args = parser.parse_args()
	samples = frames(args.log)
	writer = csv.writer(sys.stdout)
	if args.timeline:
		timeline(writer, samples, args.log, args.timeline)
	else:
		writer.writerow(("start_s", "end_s", "frames", "invalid_intervals", "logged_fps",
				 "valid_1pct_low_fps", "p50_ms", "p95_ms", "p99_ms", "over_50_ms", "over_100_ms"))
		for begin, end in args.window or [(0, samples[-1][0])]:
			writer.writerow(summary(samples, begin, end))
