"""Align system-wide perf interval counters to unprivileged draw windows."""

import csv
import math
import re
import subprocess
import sys
import time
from pathlib import Path


EVENT = re.compile(r"uncore_imc_free_running_([01])/data_(read|write)/")
INTERVAL = 0.2
MARGIN_NS = 125_000_000


def intervals(path):
	data = {}
	with path.open(newline="") as source:
		for row in csv.reader(source, delimiter=";"):
			if len(row) < 4 or not (event := EVENT.fullmatch(row[3])):
				continue
			stamp = float(row[0])
			if row[2] != "MiB":
				raise ValueError(f"Counter sample has unexpected unit: {row[2]}")
			value = float(row[1])
			if not math.isfinite(value) or value < 0:
				raise ValueError("Counter value must be finite and nonnegative")
			group = data.setdefault(stamp, {})
			key = event.groups()
			if key in group:
				raise ValueError(f"Duplicate counter at {stamp}: {key}")
			group[key] = value
	return data


def check_ac():
	if Path("/sys/class/power_supply/AC0/online").read_text().strip() != "1":
		raise RuntimeError("AC disconnected during capture")


def collect(out, command):
	check_ac()
	counter_file = out / "imc.csv"
	if (counter_file.exists() and counter_file.stat().st_size) or (out / "windows.csv").exists():
		raise ValueError("Use a new capture directory")
	(out / "ready").touch(exist_ok=False)
	deadline = time.monotonic() + 900
	while time.monotonic() < deadline:
		if counter_file.exists() and (data := intervals(counter_file)):
			first = min(data)
			origin = time.monotonic_ns() - round(first * 1_000_000_000)
			break
		time.sleep(0.02)
	else:
		raise TimeoutError("No perf interval samples arrived in fifteen minutes")
	(out / "anchor-ns").write_text(f"{origin}\n")

	with (out / "windows.csv").open("x", newline="") as windows:
		writer = csv.writer(windows)
		writer.writerow(("phase", "start_ns", "end_ns", "draws"))
		for phase in ("idle-1", "720p-1", "1080p-1", "idle-2", "1080p-2", "720p-2", "idle-3"):
			check_ac()
			if phase.startswith("idle"):
				start = time.monotonic_ns()
				time.sleep(2)
				end = time.monotonic_ns()
				draws = 0
			else:
				width, height = ("1280", "720") if phase.startswith("720p") else ("1920", "1080")
				with (out / f"{phase}.log").open("x") as log:
					subprocess.run((*command, width, height, "0", "4", "256", "--discard", "--imc"),
						       stdout=log, stderr=subprocess.STDOUT, check=True, timeout=6)
				text = (out / f"{phase}.log").read_text()
				if f"PASS: {int(width) * int(height)} pixels" not in text:
					raise ValueError(f"Missing exact pixel check in {phase}")
				line, = (line for line in text.splitlines() if line.startswith("window,"))
				_, start, end, draws = line.split(",")
			writer.writerow((phase, start, end, draws))
			windows.flush()
	check_ac()


def summarize(out):
	data = intervals(out / "imc.csv")
	origin = int((out / "anchor-ns").read_text())
	expected = {(controller, direction) for controller in ("0", "1") for direction in ("read", "write")}
	complete = {}
	previous = 0.0
	for stamp, group in sorted(data.items()):
		delta = stamp - previous
		previous = stamp
		if group.keys() == expected and INTERVAL * 0.75 <= delta <= INTERVAL * 1.5:
			complete[stamp] = (delta, sum(group[controller, "read"] for controller in ("0", "1")),
					   sum(group[controller, "write"] for controller in ("0", "1")))

	writer = csv.writer(sys.stdout)
	writer.writerow(("phase", "intervals", "draws_per_s", "read_mib_per_s", "write_mib_per_s"))
	with (out / "windows.csv").open(newline="") as windows:
		for row in csv.DictReader(windows):
			start, end, draws = (int(row[field]) for field in ("start_ns", "end_ns", "draws"))
			counters = [(delta, read, write) for stamp, (delta, read, write) in complete.items()
				    if origin + round((stamp - delta) * 1e9) >= start + MARGIN_NS and
				    origin + round(stamp * 1e9) <= end - MARGIN_NS]
			if len(counters) < 4:
				raise ValueError(f"Too few complete in-phase samples for {row['phase']}")
			seconds = sum(delta for delta, _, _ in counters)
			read_rate = sum(read for _, read, _ in counters) / seconds
			write_rate = sum(write for _, _, write in counters) / seconds
			writer.writerow((row["phase"], len(counters), f"{draws * 1e9 / (end - start):.3f}",
					 f"{read_rate:.3f}", f"{write_rate:.3f}"))


if __name__ == "__main__":
	mode, directory, *command = sys.argv[1:]
	if mode == "collect" and command:
		collect(Path(directory), command)
	elif mode == "summarize" and not command:
		summarize(Path(directory))
	else:
		sys.exit("Usage: imc.py collect DIR COMMAND [ARGS...] | summarize DIR")
