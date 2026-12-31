"""Summarize Metal System Trace exports for the three NookProfile windows."""
from datetime import datetime
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET


def windows(directory):
    log = (directory / "trace.txt").read_text()
    start = datetime.fromisoformat(ET.parse(directory / "toc.xml").findtext(".//start-date"))
    # Align the app's monotonic clock with Instruments via the hide just after rain.
    rain_end = float(re.search(r"^([0-9.]+) rain n=", log, re.M)[1])
    stamp = re.search(r"^(\d+-\d+-\d+ \d+:\d+:\d+\.\d+[+-]\d+).*Running false,", log, re.M)[1]
    offset = (datetime.strptime(stamp, "%Y-%m-%d %H:%M:%S.%f%z") - start).total_seconds() - rain_end
    for name in ("clear", "rain", "hidden"):
        a, b = map(float, re.findall(r"^([0-9.]+) " + name + r"\b", log, re.M))
        yield name, offset + a + 0.2, offset + b - 0.2


def intervals(path):
    refs = {}
    columns = {}
    for _, row in ET.iterparse(path):
        if row.tag == "schema":
            columns = {c.findtext("mnemonic"): i for i, c in enumerate(row.findall("col"))}
        if row.tag != "row":
            continue
        for item in row.iter():
            if "id" in item.attrib and item.tag in ("process", "gpu-state", "start-time", "duration"):
                refs[item.get("id")] = item.get("fmt") if item.tag == "process" else item.text

        def value(column):
            item = row[columns[column]]
            return refs.get(item.get("ref", item.get("id")), "")

        if "NookProfile" in value("process") and ("state" not in columns or value("state") == "Active"):
            start = int(value("start")) / 1e9
            yield start, start + int(value("duration")) / 1e9
        row.clear()


def report(directory):
    commands = list(intervals(directory / "commands.xml"))
    active = sorted(intervals(directory / "gpu.xml"))
    if not commands or not active:
        raise ValueError("No NookProfile Metal data")
    for name, a, b in windows(directory):
        count = sum(a <= t < b for t, _ in commands)
        # Intersect GPU intervals with this phase and count overlapping channels once.
        total, last = 0, a
        for left, right in active:
            total += max(0, min(b, right) - max(left, last))
            last = max(last, right)
        print(f"{name}: {count} command buffers, {100 * total / (b - a):.2f}% GPU active")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
