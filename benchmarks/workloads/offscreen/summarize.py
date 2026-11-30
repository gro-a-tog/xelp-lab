"""Summarize GPU render intervals with one independent sample per block."""

import csv
import math
import statistics
import sys
from pathlib import Path


def main(path):
	cases = ((640, 360, 0), (1280, 720, 0), (1920, 1080, 0),
		 (1280, 720, 32), (1280, 720, 128))
	batches = {}
	with path.open(newline="") as source:
		for row in csv.DictReader(source):
			case = tuple(int(row[name]) for name in ("width", "height", "iterations"))
			key = (*case, int(row["block"]))
			samples = batches.setdefault(key, [])
			value = float(row["gpu_ns"])
			if int(row["frame"]) != len(samples) + 1 or not math.isfinite(value) or value <= 0:
				raise ValueError(f"Invalid frame sample for {key}")
			samples.append(value / 1_000_000)

	expected = {(*case, block) for case in cases for block in range(1, 6)}
	if batches.keys() != expected or any(len(samples) != 20 for samples in batches.values()):
		raise ValueError("Expected five blocks of 20 frames for each scene")

	writer = csv.writer(sys.stdout)
	writer.writerow(("width", "height", "iterations", "p50_ms", "min_block_p50_ms",
			 "max_block_p50_ms", "median_block_p95_ms"))
	for case in cases:
		runs = [sorted(batches[(*case, block)]) for block in range(1, 6)]
		medians = [statistics.median(values) for values in runs]
		p95 = [values[math.ceil(0.95 * len(values)) - 1] for values in runs]
		summary = statistics.median(medians), min(medians), max(medians), statistics.median(p95)
		writer.writerow((*case, *(f"{value:.6f}" for value in summary)))


if __name__ == "__main__":
	main(Path(sys.argv[1]))
