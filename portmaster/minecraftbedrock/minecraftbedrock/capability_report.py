#!/usr/bin/env python3
"""Local capability evidence; collect only whitelisted launch information."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
from pathlib import Path


PLATFORM_KEYS = (
    "HOST_ARCH", "HOST_MODEL", "HOST_COMPATIBLE", "HOST_OS", "CFW", "CFW_CONFIDENCE",
    "HOST_MEMORY_KB", "HAS_ARM64_LOADER", "HAS_ARMHF_LOADER", "HOST_PROFILE",
    "HOST_COMPOSITOR", "GRAPHICS_BACKEND_RESOLVED", "AUDIO_BACKEND_RESOLVED",
    "DRM_CONNECTOR", "DRM_MODE", "DRM_INVENTORY", "ACTIVE_WIDTH", "ACTIVE_HEIGHT",
    "HAS_MESA", "HAS_MALI", "HAS_DRM", "GAMEPAD_EVENTS", "PORTMASTER_MAPPING",
)
INPUT_KEYS = ("SDL_GAMECONTROLLERCONFIG", "SDL_GAMECONTROLLERCONFIG_FILE",
              "MCPE_CONTROLLER_MAPPING_SOURCE", "GAMEWINDOW_INPUT_BACKEND")


def consumer_environment(pid: int | None = None) -> dict:
    keys = set(INPUT_KEYS) | {"MCPE_" + key for key in PLATFORM_KEYS} | {"PM_CONTROL_ROOT"}
    if pid is None:
        return {key: value for key, value in os.environ.items() if key in keys}
    environment = {}
    for item in Path(f"/proc/{pid}/environ").read_bytes().split(b"\0"):
        key, separator, value = item.partition(b"=")
        name = key.decode("utf-8", "replace")
        if separator and name in keys:
            environment[name] = value.decode("utf-8", "replace")
    return environment


def sha256(path: Path) -> str | None:
    try:
        digest = hashlib.sha256()
        with path.open("rb") as handle:
            for block in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(block)
        return digest.hexdigest()
    except OSError:
        return None


def input_context(pid: int | None = None) -> dict:
    environment = consumer_environment()
    libraries = []
    error = None
    if pid is not None:
        try:
            # Values may contain newlines and '='. Split NUL records first.
            environment = consumer_environment(pid)
            paths = set()
            for line in Path(f"/proc/{pid}/maps").read_text().splitlines():
                fields = line.split(None, 5)
                if len(fields) == 6 and re.search(r"/lib(?:SDL[23]|EGL|GLES|mali|c\.so)", fields[5]):
                    paths.add(fields[5])
            for path in sorted(paths):
                actual = Path(f"/proc/{pid}/root") / path.lstrip("/")
                libraries.append({"path": path, "sha256": sha256(actual)})
        except OSError as exc:
            error = str(exc)
    mapping = environment.get("SDL_GAMECONTROLLERCONFIG", "")
    mapping_file = environment.get("SDL_GAMECONTROLLERCONFIG_FILE", "")
    if not mapping and mapping_file:
        try:
            path = Path(mapping_file)
            if pid is not None and path.is_absolute():
                path = Path(f"/proc/{pid}/root") / str(path).lstrip("/")
            elif pid is not None:
                path = Path(f"/proc/{pid}/cwd") / path
            mapping = path.read_text(encoding="utf-8")
        except OSError:
            pass
    return {
        "consumer": f"pid:{pid}" if pid is not None else "diagnostic environment",
        "backend_request": environment.get("GAMEWINDOW_INPUT_BACKEND", "default"),
        "mapping_source": environment.get("MCPE_CONTROLLER_MAPPING_SOURCE", "inherited or unknown"),
        "mapping_file": mapping_file,
        "mapping": mapping,
        "mapping_sha256": hashlib.sha256(mapping.encode("utf-8")).hexdigest(),
        "libraries": libraries,
        "error": error,
        "evidence": "discovered; physical position and game actions not verified",
    }


def report(gamedir: Path, pid: int | None = None) -> dict:
    try:
        environment = consumer_environment(pid)
    except OSError:
        environment = {}
    clients = {}
    for arch, directory in (("arm64", "bin"), ("armhf", "bin32")):
        binary = gamedir / directory / "mcpelauncher-client"
        manifest = binary.with_name(binary.name + ".buildinfo.json")
        artifact = {"present": binary.is_file(), "sha256": sha256(binary), "build": None}
        try:
            data = json.loads(manifest.read_text())
            artifact["build"] = data
            artifact["build_hash_matches"] = data.get("sha256") == artifact["sha256"]
        except (OSError, ValueError):
            artifact["build_hash_matches"] = None
        clients[arch] = artifact
    return {
        "schema": 1, "evidence": "inventory", "device_validation": "not established by this report",
        "platform": {key.lower(): environment.get("MCPE_" + key, "unknown") for key in PLATFORM_KEYS},
        "portmaster_control_root": environment.get("PM_CONTROL_ROOT", "unknown"),
        "input": input_context(pid), "clients": clients,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gamedir", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--pid", type=int)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    value = json.dumps(report(args.gamedir, args.pid), indent=2) + "\n"
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        temp = args.out.with_name(args.out.name + ".tmp")
        temp.write_text(value, encoding="utf-8")
        temp.replace(args.out)
    else:
        print(value, end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
