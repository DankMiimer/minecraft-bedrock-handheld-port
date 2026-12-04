#!/usr/bin/env python3
"""Reject ELF/provenance drift or a higher-than-declared client ABI baseline."""
from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("client_buildinfo",
    ROOT / "source_release/runtime/client_buildinfo.py")
ELF = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ELF)

BASELINES = {
    "aarch64": ("AArch64", "/lib/ld-linux-aarch64.so.1",
                {"GLIBC": "2.34", "GLIBCXX": "3.4.30", "CXXABI": "1.3.13"}),
    "armhf": ("ARM", "/lib/ld-linux-armhf.so.3",
              {"GLIBC": "2.28", "GLIBCXX": "3.4.25", "CXXABI": "1.3.11"}),
}


def check(binary: Path) -> dict:
    manifest = json.loads(binary.with_name(binary.name + ".buildinfo.json").read_text())
    if manifest.get("sha256") != ELF.digest(binary) or manifest.get("evidence") != "built":
        raise ValueError("manifest does not identify the built binary")
    requirements = ELF.elf_requirements(binary)
    if manifest.get("requirements") != requirements:
        raise ValueError("manifest ELF requirements differ from the binary")
    machine, interpreter, ceilings = BASELINES[manifest["arch"]]
    if requirements["machine"] != machine or requirements["interpreter"] != interpreter:
        raise ValueError("unexpected machine or dynamic interpreter")
    for prefix, maximum in ceilings.items():
        value = requirements["symbol_ceilings"].get(prefix)
        if value and tuple(map(int, value.split("_", 1)[1].split("."))) > tuple(map(int, maximum.split("."))):
            raise ValueError(f"{value} exceeds the {prefix}_{maximum} build baseline")
    return requirements["symbol_ceilings"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", nargs="+", type=Path)
    args = parser.parse_args()
    for binary in args.binary:
        try:
            result = check(binary)
        except (OSError, ValueError, KeyError) as error:
            raise SystemExit(f"{binary}: {error}") from error
        print(f"{binary.name}: ABI baseline checked {json.dumps(result, sort_keys=True)}")


if __name__ == "__main__":
    main()
