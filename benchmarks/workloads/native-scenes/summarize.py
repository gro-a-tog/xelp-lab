"""Summarize raw MangoHud frame intervals in milliseconds, one row per run."""

import csv
import math
import statistics
import sys
from pathlib import Path


def intervals(path):
	with path.open(newline="") as source:
		rows = csv.reader(source)
		for row in rows:
			if "frametime" in row:
				column = row.index("frametime")
				break
		else:
			raise ValueError(f"Missing frametime column in {path}")
		values = [float(row[column]) for row in rows]
	if len(values) < 120 or any(not math.isfinite(value) or value <= 0 for value in values):
		raise ValueError(f"Too few or invalid frame intervals in {path}")
	return sorted(values)


def percentile(values, fraction):
	return values[math.ceil(len(values) * fraction) - 1]


def metrics(path):
	values = intervals(path)
	slowest = values[-math.ceil(len(values) * 0.01):]
	summary = (1000 / statistics.mean(values), statistics.median(values),
		   percentile(values, 0.95), percentile(values, 0.99),
		   1000 / statistics.mean(slowest))
	return (len(values), *(f"{value:.3f}" for value in summary))


def main(root):
	writer = csv.writer(sys.stdout)
	header = ("frames", "fps", "p50_ms", "p95_ms", "p99_ms", "one_percent_low_fps")
	if root.is_file():
		writer.writerow(header)
		writer.writerow(metrics(root))
		return
	writer.writerow(("scene", "sequence", "driver", *header))
	for scene in ("vulkan", "glx"):
		for sequence, driver in enumerate(("stock", "lab", "lab", "stock", "stock", "lab"), 1):
			run = root / f"{scene}-{sequence}-{driver}"
			logs = [path for path in run.glob("*.csv") if not path.name.endswith("_summary.csv")]
			if len(logs) != 1:
				raise ValueError(f"Expected one frame log in {run}, found {len(logs)}")
			writer.writerow((scene, sequence, driver, *metrics(logs[0])))


if __name__ == "__main__":
	main(Path(sys.argv[1]))
