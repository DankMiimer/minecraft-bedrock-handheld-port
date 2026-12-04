#!/usr/bin/env python3
"""Record the built client's actual ELF requirements and source input hashes."""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def elf_requirements(binary: Path) -> dict:
    def inspect(*args: str) -> str:
        return subprocess.check_output(["readelf", *args, str(binary)], text=True)

    header, program, dynamic, versions = (inspect(flag) for flag in ("-hW", "-lW", "-dW", "-VW"))
    interpreter = re.search(r"Requesting program interpreter: ([^\]]+)", program)
    required = sorted(set(re.findall(r"\b(?:GLIBC|GLIBCXX|CXXABI)_[0-9.]+\b", versions)))
    ceilings = {}
    for prefix in ("GLIBC", "GLIBCXX", "CXXABI"):
        values = [item for item in required if item.startswith(prefix + "_")]
        if values:
            ceilings[prefix] = max(values, key=lambda item: tuple(map(int, item.split("_", 1)[1].split("."))))
    return {
        "machine": re.search(r"Machine:\s*(.+)", header).group(1).strip(),
        "interpreter": interpreter.group(1) if interpreter else None,
        "needed": re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", dynamic),
        "required_symbol_versions": required,
        "symbol_ceilings": ceilings,
        "kernel_minimum": "unknown; requires target execution",
        "gles_minimum": "game and backend dependent; requires context/present test",
        "memory_minimum": "unknown; requires world-load measurement",
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--arch", choices=("aarch64", "armhf"), required=True)
    parser.add_argument("--edition", required=True)
    parser.add_argument("--window", choices=("EGLUT", "SDL3"), required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--recipes", type=Path, required=True)
    args = parser.parse_args()
    inputs = {}
    for root, label in ((args.source, "source_release"), (args.recipes, "build/clients")):
        for path in sorted(root.rglob("*")):
            if path.is_file() and path.suffix in (".patch", ".h", ".cpp", ".c", ".py", ".sh", ".txt") or (
                path.is_file() and path.name.startswith("Dockerfile")
            ):
                inputs[label + "/" + path.relative_to(root).as_posix()] = digest(path)
    record = {
        "schema": 1, "evidence": "built", "sha256": digest(args.binary),
        "arch": args.arch, "edition": args.edition, "window": args.window,
        "input": ["linux-gamepad", "sdl2-opt-in"] if args.window == "EGLUT" else ["sdl3"],
        "requirements": elf_requirements(args.binary), "source_hashes": inputs,
    }
    args.binary.with_name(args.binary.name + ".buildinfo.json").write_text(
        json.dumps(record, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
