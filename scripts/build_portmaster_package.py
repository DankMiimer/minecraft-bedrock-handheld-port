#!/usr/bin/env python3
"""Stage the standard product, then check/build it with pinned PortMaster tools."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

from build_releases import FIXED_TIME, PACKAGE, sha256, stage_standard

PORTMASTER_COMMIT = "fa6c97ff329be700ef246d86dad17fd9715a8270"


def build(args: argparse.Namespace) -> Path:
    upstream = args.portmaster_source.resolve()
    revision = subprocess.check_output(
        ["git", "-C", str(upstream), "rev-parse", "HEAD"], text=True).strip()
    if revision != PORTMASTER_COMMIT:
        raise SystemExit(f"PortMaster tools must be checked out at {PORTMASTER_COMMIT}")
    subprocess.run(["git", "-C", str(upstream), "diff", "--exit-code", "HEAD", "--",
                    "tools", "SOURCE_SETUP.txt"], check=True, stdout=subprocess.DEVNULL)
    builder = upstream / "tools/build_release.py"
    if not builder.is_file():
        raise SystemExit("PortMaster checkout does not contain tools/build_release.py")
    output = args.out_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="mcpe-portmaster-") as directory:
        work = Path(directory)
        payload = stage_standard(work / "manual", args.version, args.channel,
            args.arm64_client.resolve(), args.armhf_client.resolve(), args.context_bridge.resolve())
        port = work / "ports/minecraftbedrock"
        port.mkdir(parents=True)
        shutil.move(str(payload), port / "minecraftbedrock")
        shutil.copy2(PACKAGE / "Minecraft Bedrock.sh", port / "Minecraft Bedrock.sh")
        for name in ("README.md", "port.json", "gameinfo.xml", "screenshot.png"):
            shutil.copy2(PACKAGE / name, port / name)
        readme = port / "README.md"
        readme.write_bytes((
            "This is the PortMaster installer archive. Install it through PortMaster.\n"
            "For manual extraction, put Minecraft Bedrock.sh and minecraftbedrock/\n"
            "directly in your Ports directory. The storage-root extraction table\n"
            "below applies to the separate manual-install archive.\n\n" +
            readme.read_text(encoding="utf-8")).encode("utf-8"))
        shutil.copy2(PACKAGE / "COMPATIBILITY.md", port / "minecraftbedrock/COMPATIBILITY.md")
        shutil.copy2(upstream / "SOURCE_SETUP.txt", work / "SOURCE_SETUP.txt")
        (work / "releases").mkdir()
        logs = []
        for flags in (["--do-check"], ["--quick-build", "minecraftbedrock"]):
            result = subprocess.run([sys.executable, str(builder), *flags], cwd=work,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            logs.append("$ build_release.py " + " ".join(flags) + "\n" + result.stdout)
            # Upstream uses 127 for warnings and 255 for validation errors.
            # Quick-build returns zero even on errors; the check is mandatory.
            if result.returncode not in ((0, 127) if flags == ["--do-check"] else (0,)):
                (output / "portmaster-build.log").write_text("\n".join(logs), encoding="utf-8")
                raise SystemExit(f"PortMaster validation failed; see {output / 'portmaster-build.log'}")
        archive = work / "releases/minecraftbedrock.zip"
        with zipfile.ZipFile(archive) as package:
            names = package.namelist()
            if "Minecraft Bedrock.sh" not in names or "minecraftbedrock/port.json" not in names:
                raise SystemExit("PortMaster builder did not produce the expected installer layout")
            if any(name.startswith(("ports/", "roms/")) or ".." in Path(name).parts for name in names):
                raise SystemExit("PortMaster archive contains an invalid installer path")
        target = output / archive.name
        # Preserve the upstream layout/content while making permissions and
        # timestamps independent of NTFS checkout modes and the build clock.
        with zipfile.ZipFile(archive) as source, zipfile.ZipFile(target, "w",
                compression=zipfile.ZIP_DEFLATED, compresslevel=9) as destination:
            for info in source.infolist():
                data = source.read(info)
                executable = info.filename.endswith((".sh", ".py")) or data.startswith((b"\x7fELF", b"#!"))
                info.date_time = FIXED_TIME
                info.create_system = 3
                info.external_attr = (0o100755 if executable else 0o100644) << 16
                destination.writestr(info, data)
        (output / "portmaster-build.log").write_text("\n".join(logs), encoding="utf-8")
        (output / "portmaster-build.json").write_text(json.dumps({
            "schema": 1, "version": args.version, "channel": args.channel,
            "builder_repository": "https://github.com/PortsMaster/PortMaster-New",
            "builder_commit": revision, "builder_sha256": sha256(builder),
            "postprocessing": "normalize ZIP timestamps and UNIX regular-file permissions; content/layout unchanged",
            "sha256": sha256(target), "evidence": "package_checked_and_built",
            "device_installation": "not_tested_by_builder",
        }, indent=2) + "\n", encoding="utf-8")
        return target


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--portmaster-source", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--channel", choices=("stable", "testing"), default="testing")
    parser.add_argument("--arm64-client", type=Path, required=True)
    parser.add_argument("--armhf-client", type=Path, required=True)
    parser.add_argument("--context-bridge", type=Path, required=True)
    print(build(parser.parse_args()))


if __name__ == "__main__":
    main()
