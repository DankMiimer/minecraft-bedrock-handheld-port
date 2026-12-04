#!/usr/bin/env python3
"""Summarize renderer cadence; this is not a display refresh measurement."""
from __future__ import annotations

import argparse
import csv
import json
import math
from pathlib import Path


def summarize(path: Path, warmup: float = 2.0) -> dict:
    intervals = []
    maxrss = 0
    with path.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            try:
                elapsed = float(row["elapsed_us"])
                interval = float(row["frame_us"])
                if not (math.isfinite(elapsed) and math.isfinite(interval)):
                    continue
                maxrss = max(maxrss, int(row.get("maxrss_kb", "0")))
                if elapsed >= warmup * 1000000 and interval > 0:
                    intervals.append(interval / 1000)
            except (TypeError, ValueError, KeyError):
                continue
    intervals.sort()

    def percentile(value):
        return intervals[max(0, math.ceil(len(intervals) * value) - 1)] if intervals else None

    return {
        "schema": 1, "layer": "renderer frame starts", "frames": len(intervals),
        "mean_fps": 1000 * len(intervals) / sum(intervals) if intervals else None,
        "p50_ms": percentile(0.5), "p95_ms": percentile(0.95), "p99_ms": percentile(0.99),
        "maxrss_kb": maxrss, "warmup_seconds": warmup,
        "coverage": "Recorded interval only; distinguish menus, world loading and gameplay in the experiment notes",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--warmup", type=float, default=2.0)
    args = parser.parse_args()
    data = summarize(args.trace, args.warmup)
    if args.out:
        args.out.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    if data["mean_fps"] is not None:
        print(f"Renderer cadence: {data['mean_fps']:.1f} fps mean; p50 {data['p50_ms']:.1f} ms, "
              f"p95 {data['p95_ms']:.1f} ms, p99 {data['p99_ms']:.1f} ms; max RSS {data['maxrss_kb']} kB")
    else:
        print("Renderer cadence: not enough recorded frames")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
