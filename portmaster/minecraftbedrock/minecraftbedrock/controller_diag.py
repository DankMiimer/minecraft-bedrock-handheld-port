#!/usr/bin/env python3
"""Local, read-only evdev controller sampler for support diagnostics."""
from __future__ import annotations
import argparse
import json
import math
import os
import re
import select
import struct
import time
from pathlib import Path
from capability_report import input_context

EVENT = struct.Struct("@llHHi")


def devices() -> list[tuple[str, str]]:
    try:
        blocks = Path("/proc/bus/input/devices").read_text(errors="replace").split("\n\n")
    except OSError:
        return []
    found = []
    for block in blocks:
        if not re.search(r"\b(js\d+|gamepad|joystick)\b", block, re.I):
            continue
        event = re.search(r"\b(event\d+)\b", block)
        name = re.search(r'^N: Name="(.*)"$', block, re.M)
        if event:
            found.append(("/dev/input/" + event.group(1), name.group(1) if name else "unknown"))
    return found


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--seconds", type=float, default=8.0)
    parser.add_argument("--pid", type=int, help="inspect the real consumer's selected input environment and libraries")
    args = parser.parse_args()
    if not math.isfinite(args.seconds) or not 0 <= args.seconds <= 60:
        parser.error("--seconds must be between 0 and 60")
    context = input_context(args.pid)
    report_dir = Path(__file__).resolve().parent / "logs"
    report_dir.mkdir(parents=True, exist_ok=True)
    (report_dir / "controller-context.json").write_text(json.dumps(context, indent=2) + "\n", encoding="utf-8")
    print(f"mapping_sha256={context['mapping_sha256']} consumer={context['consumer']}")
    print("raw_evdev_only=1; physical labels and game actions need separate verification")
    found = devices()
    print(f"controller_count={len(found)}")
    handles = {}
    for node, name in found:
        event = Path(node).name
        print(f"device={node} name={name}")
        for capability in ("key", "abs"):
            path = Path("/sys/class/input") / event / "device/capabilities" / capability
            try:
                print(f"cap_{capability}={path.read_text().strip()}")
            except OSError:
                pass
        try:
            handles[os.open(node, os.O_RDONLY | os.O_NONBLOCK)] = node
        except OSError as exc:
            print(f"open_error={node}: {exc}")
    print(f"sampling_seconds={args.seconds:g}; press every button and move both sticks")
    seen: dict[tuple[str, int, int], tuple[int, int, int]] = {}
    deadline = time.monotonic() + max(0.0, args.seconds)
    while handles and time.monotonic() < deadline:
        ready, _, _ = select.select(list(handles), [], [], max(0.0, min(0.25, deadline - time.monotonic())))
        for handle in ready:
            try:
                data = os.read(handle, EVENT.size * 32)
            except BlockingIOError:
                continue
            except OSError as exc:
                print(f"read_error={handles[handle]}: {exc}")
                os.close(handle)
                del handles[handle]
                continue
            if not data:
                os.close(handle)
                del handles[handle]
                continue
            for offset in range(0, len(data) - EVENT.size + 1, EVENT.size):
                _sec, _usec, event_type, code, value = EVENT.unpack_from(data, offset)
                if event_type not in (1, 3):
                    continue
                key = (handles[handle], event_type, code)
                low, high, count = seen.get(key, (value, value, 0))
                seen[key] = (min(low, value), max(high, value), count + 1)
    for handle in handles:
        os.close(handle)
    for (node, event_type, code), (low, high, count) in sorted(seen.items()):
        print(f"event device={node} type={event_type} code={code} min={low} max={high} samples={count}")
    print(f"unique_controls={len(seen)}")
    return 0 if found else 1


if __name__ == "__main__":
    raise SystemExit(main())
