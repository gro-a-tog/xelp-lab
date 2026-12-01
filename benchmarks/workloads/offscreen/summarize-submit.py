"""Summarize independently started trials of the ANV submission probe."""

import csv
import statistics
import sys
from pathlib import Path


fields = ("cpu_ns", "wall_ns", "complete_ns")
blocks = {}
zero_cpu_samples = 0
with Path(sys.argv[1]).open(newline="") as source:
	for row in csv.DictReader(source):
		unused, batch, block = (int(row[key]) for key in ("unused_allocations", "batch_size", "block"))
		samples = blocks.setdefault((unused, batch, block), [])
		index = 2 * len(samples) + (batch == 8)
		values = tuple(int(row[key]) for key in fields)
		if int(row["sample"]) != index or not (0 <= values[0] <= values[1] <= values[2] and values[1] > 0):
			raise ValueError(f"Invalid submission sample in block {block}")
		samples.append(values)
		zero_cpu_samples += values[0] == 0

counts = (0, 128, 512)
batches = (1, 8)
trials = range(1, 7)
expected = {(count, batch, block) for count in counts for batch in batches for block in trials}
if blocks.keys() != expected or any(len(samples) != 64 for samples in blocks.values()):
	raise ValueError("Expected six trials with 64 samples per allocation count and batch size")

if zero_cpu_samples:
	print(f"CPU clock reported zero for {zero_cpu_samples} samples", file=sys.stderr)

writer = csv.writer(sys.stdout)
writer.writerow(("unused_allocations", "batch_size", "cpu_us", "cpu_min_us", "cpu_max_us",
		 "wall_us", "wall_min_us", "wall_max_us", "complete_us", "complete_min_us", "complete_max_us"))
for count in counts:
	for batch in batches:
		medians = [tuple(statistics.median(v) for v in zip(*blocks[count, batch, block]))
			   for block in trials]
		summary = [metric(values) / 1000 for values in zip(*medians)
			   for metric in (statistics.median, min, max)]
		writer.writerow((count, batch, *(f"{value:.3f}" for value in summary)))
