"""Summarize GPU render intervals with one independent sample per block."""

import csv
import math
import statistics
import sys
from pathlib import Path


def summarize_sync(rows):
	batches = {}
	for row in rows:
		key = int(row["width"]), int(row["height"]), row["scope"], int(row["block"])
		samples = batches.setdefault(key, [])
		value = float(row["gpu_ns_per_draw"])
		if int(row["group"]) != len(samples) + 1 or not math.isfinite(value) or value <= 0:
			raise ValueError(f"Invalid draw sample for {key}")
		samples.append(value / 1_000_000)

	cases = ((1280, 720), (1920, 1080))
	scopes = ("broad", "color", "grouped")
	expected = {(*case, scope, block) for case in cases for scope in scopes for block in range(1, 4)}
	if batches.keys() != expected or any(len(samples) != 6 for samples in batches.values()):
		raise ValueError("Expected three blocks of six groups for each synchronization case")

	writer = csv.writer(sys.stdout)
	writer.writerow(("width", "height", "scope", "p50_ms", "min_block_p50_ms", "max_block_p50_ms"))
	for case in cases:
		for scope in scopes:
			medians = [statistics.median(batches[(*case, scope, block)]) for block in range(1, 4)]
			writer.writerow((*case, scope, *(f"{value:.6f}" for value in
					 (statistics.median(medians), min(medians), max(medians)))))


def main(path):
	batches = {}
	with path.open(newline="") as source:
		rows = csv.DictReader(source)
		if "scope" in (rows.fieldnames or ()):
			summarize_sync(rows)
			return
		if path.with_name("setup.txt").exists():
			mode = next((line.removeprefix("mode=")
				     for line in path.with_name("setup.txt").read_text().splitlines()
				     if line.startswith("mode=")), "")
		else:
			mode = ""
		controlled_reuse = mode == "--traffic-sweep-reuse-controlled"
		if "fetches" in (rows.fieldnames or ()) and mode.startswith("--traffic-sweep"):
			fields = ("width", "height", "fetches", "target_bytes", "texture_side")
			sizes = ((1280, 720), (1440, 810), (1536, 864), (1600, 900),
				 (1664, 936), (1792, 1008), (1920, 1080))
			if controlled_reuse:
				sizes = ((960, 540), (1120, 630), (1200, 675), (1280, 720),
					 (1360, 765), (1440, 810), (1920, 1080))
			cases = tuple((width, height, 0, 16, 256) for width, height in sizes)
		elif mode.startswith("--traffic-regions"):
			fields = ("width", "height", "fetches", "target_bytes", "texture_side")
			cases = tuple((width, height, 0, size, 256)
				      for width, height, size in ((960, 540, 16), (1120, 630, 16),
				      (1280, 720, 16), (1440, 810, 16), (1120, 630, 8),
				      (1280, 720, 8), (1440, 810, 8)))
		elif "fetches" in (rows.fieldnames or ()):
			fields = ("width", "height", "fetches", "target_bytes", "texture_side")
			cases = ((1280, 720, 1, 4, 2048), (1280, 720, 4, 4, 2048),
				 (1280, 720, 8, 4, 2048), (1280, 720, 8, 4, 256),
				 (1920, 1080, 0, 4, 256), (1920, 1080, 0, 8, 256),
				 (1920, 1080, 0, 16, 256), (1280, 720, 0, 16, 256))
		else:
			fields = ("width", "height", "iterations")
			cases = ((640, 360, 0), (1280, 720, 0), (1920, 1080, 0),
				 (1280, 720, 32), (1280, 720, 128))
		block_count = len(cases)
		if "targets" in (rows.fieldnames or ()):
			fields = (*fields, "targets")
			target_counts = (1, 2, 3) if controlled_reuse else (1, 3)
			cases = tuple((*case, count) for case in cases for count in target_counts)
		if mode.startswith("--traffic-regions"):
			fields = (*fields, "region_case")
			cases = tuple((*case, variant) for case in cases for variant in (1, 2, 3))
		for row in rows:
			case = tuple(int(row[name]) for name in fields)
			key = (*case, int(row["block"]))
			samples = batches.setdefault(key, [])
			value = float(row["gpu_ns"])
			if int(row["frame"]) != len(samples) + 1 or not math.isfinite(value) or value <= 0:
				raise ValueError(f"Invalid frame sample for {key}")
			samples.append(value / 1_000_000)

	expected = {(*case, block) for case in cases for block in range(1, block_count + 1)}
	if batches.keys() != expected or any(len(samples) != 20 for samples in batches.values()):
		raise ValueError("Expected one block of 20 frames per rotation and scene")

	writer = csv.writer(sys.stdout)
	writer.writerow((*fields, "p50_ms", "min_block_p50_ms",
			 "max_block_p50_ms", "median_block_p95_ms"))
	for case in cases:
		runs = [sorted(batches[(*case, block)]) for block in range(1, block_count + 1)]
		medians = [statistics.median(values) for values in runs]
		p95 = [values[math.ceil(0.95 * len(values)) - 1] for values in runs]
		summary = statistics.median(medians), min(medians), max(medians), statistics.median(p95)
		writer.writerow((*case, *(f"{value:.6f}" for value in summary)))


if __name__ == "__main__":
	main(Path(sys.argv[1]))
