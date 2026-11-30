"""Check complete pipeline trials and summarize their host timings."""

import csv
import math
import statistics
import sys
from pathlib import Path


def summarize(root):
	trials = {}
	with (root / "pipelines.csv").open(newline="") as source:
		for row in csv.DictReader(source):
			key = (int(row["block"]), row["driver"], row["cache"])
			trials.setdefault(key, []).append(row)

	sizes = {}
	with (root / "cache-sizes.csv").open(newline="") as source:
		for row in csv.DictReader(source):
			key = (int(row["block"]), row["driver"], row["cache"])
			if key in sizes:
				raise ValueError(f"Duplicate cache record for {key}")
			sizes[key] = (int(row["initial_bytes"]), int(row["result_bytes"]))

	expected = {(block, driver, cache) for block in range(1, 7)
		    for driver in ("stock", "lab") for cache in ("fresh", "reuse")}
	if trials.keys() != expected or sizes.keys() != expected:
		raise ValueError("Expected six fresh/reuse pairs per driver")

	writer = csv.writer(sys.stdout)
	writer.writerow(("block", "driver", "cache", "valid", "hits", "first_us",
			 "p50_us", "p99_us", "total_ms", "input_bytes", "output_bytes"))
	for key, rows in trials.items():
		variants = [int(row["variant"]) for row in rows]
		if variants not in (list(range(48)), list(range(47, -1, -1))):
			raise ValueError(f"Incomplete or reordered pipeline batch {key}")
		elapsed = [int(row["wall_ns"]) / 1000 for row in rows]
		if any(value <= 0 for value in elapsed):
			raise ValueError(f"Nonpositive pipeline time in {key}")
		valid = sum(int(row["feedback_valid"]) for row in rows)
		hits = sum(int(row["app_cache_hit"]) for row in rows)
		initial, final = sizes[key]
		block, driver, cache = key
		if cache == "fresh":
			if initial or final <= 0:
				raise ValueError(f"Invalid fresh cache sizes in {key}")
		elif initial != sizes[block, driver, "fresh"][1]:
			raise ValueError(f"Warm input size differs from fresh output in {key}")
		ordered = sorted(elapsed)
		p99 = ordered[math.ceil(0.99 * len(ordered)) - 1]
		writer.writerow((*key, valid, hits, f"{elapsed[0]:.3f}",
				 f"{statistics.median(elapsed):.3f}", f"{p99:.3f}",
				 f"{sum(elapsed) / 1000:.4f}", initial, final))


if __name__ == "__main__":
	summarize(Path(sys.argv[1]))
