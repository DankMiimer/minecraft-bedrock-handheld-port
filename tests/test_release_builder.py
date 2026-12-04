#!/usr/bin/env python3
from __future__ import annotations
import json, struct, subprocess, sys, tempfile, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def fake_aarch64(path: Path):
    data = bytearray(64)
    data[:6] = b"\x7fELF\x02\x01"
    struct.pack_into("<H", data, 18, 183)
    path.write_bytes(data)


def fake_armhf(path: Path):
    data = bytearray(64)
    data[:6] = b"\x7fELF\x01\x01"
    struct.pack_into("<H", data, 18, 40)
    path.write_bytes(data)


with tempfile.TemporaryDirectory(prefix="release-test-") as tmpstr:
    tmp = Path(tmpstr); artifacts = tmp / "artifacts"; out = tmp / "out"
    artifacts.mkdir()
    legacy = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts" / "build_release_zips.py"),
            "--staging",
            str(ROOT / "staging"),
            "--version",
            "9.9.9-test",
            "--out-dir",
            str(tmp / "legacy"),
        ],
        capture_output=True,
        text=True,
    )
    assert legacy.returncode == 2
    assert "archived v1.x staging builder" in legacy.stderr
    assert not (tmp / "legacy").exists()
    for name in ("standard-arm64", "context-bridge"):
        fake_aarch64(artifacts / name)
    fake_armhf(artifacts / "standard-armhf")
    subprocess.run([
        sys.executable, str(ROOT / "scripts" / "build_releases.py"),
        "--version", "9.9.9-test", "--out-dir", str(out),
        "--base-index", str(tmp / "no-base-index.json"),
        "--standard-arm64-client", str(artifacts / "standard-arm64"),
        "--standard-armhf-client", str(artifacts / "standard-armhf"),
        "--context-bridge", str(artifacts / "context-bridge"),
    ], check=True)
    standard = out / "minecraftbedrock-standard-v9.9.9-test.zip"
    source = out / "minecraftbedrock-source-v9.9.9-test.zip"
    with zipfile.ZipFile(standard) as archive:
        names = archive.namelist()
        assert "ports/minecraftbedrock/edition.json" in names
        assert "COMPATIBILITY.md" in names
        assert "ports/minecraftbedrock/bin/crusty-context-v1.so" in names
        client_info = archive.getinfo("ports/minecraftbedrock/bin/mcpelauncher-client")
        assert client_info.create_system == 3
        assert (client_info.external_attr >> 16) & 0o777 == 0o755
        assert not any(name.startswith("ports/minecraftbedrock/apk/") for name in names)
        assert not any("bottomd" in name or "rgds/" in name for name in names)
    assert not (out / "minecraftbedrock-rgds-v9.9.9-test.zip").exists()
    with zipfile.ZipFile(source) as archive:
        names = archive.namelist()
        assert "VERSION" in names
        assert ".gitattributes" in names
        assert "build/clients/Dockerfile" in names
        assert "scripts/build_releases.py" in names
        assert not any(name.startswith(("bottomscreen/", "tools/mcbedrock-get/")) for name in names)
    index = json.loads((out / "release-index.json").read_text(encoding="utf-8"))
    assert index["schema"] == 2
    assert {row["edition"] for row in index["releases"]} == {"minecraftbedrock.standard"}
    assert not any("mcbedrock-get" in row["asset"] for row in index["releases"])
    notes = (out / "RELEASE_NOTES.md").read_text(encoding="utf-8")
    assert "No game files are included" in notes
    for name in ("release-index.json", "SHA256SUMS.txt", "RELEASE_NOTES.md"):
        assert b"\r" not in (out / name).read_bytes()

    # A stable release must also be offered to the testing channel, pointing at
    # the same asset. The device's channel lives in config/update_channel and
    # survives the code swap, so a shared asset cannot move anyone between
    # channels -- the channel stamped into the payload is never read back.
    base_index = tmp / "base-index.json"
    base_index.write_text(json.dumps({"schema": 2, "releases": [
        {"edition": "minecraftbedrock.standard", "channel": "testing",
         "version": "9.9.8-test", "asset": "old.zip", "url": "https://example/old.zip",
         "sha256": "0" * 64, "size": 1, "minimum_updater": 2},
        {"edition": "somethingelse", "channel": "testing", "version": "1.0",
         "asset": "keep.zip", "url": "https://example/keep.zip",
         "sha256": "1" * 64, "size": 2, "minimum_updater": 2},
    ]}), encoding="utf-8")
    mirrored = tmp / "mirrored"
    subprocess.run([
        sys.executable, str(ROOT / "scripts" / "build_releases.py"),
        "--version", "9.9.9-test", "--out-dir", str(mirrored),
        "--channel", "stable", "--mirror-channel", "testing",
        "--base-index", str(base_index),
        "--standard-arm64-client", str(artifacts / "standard-arm64"),
        "--standard-armhf-client", str(artifacts / "standard-armhf"),
        "--context-bridge", str(artifacts / "context-bridge"),
    ], check=True)
    mirror_index = json.loads((mirrored / "release-index.json").read_text(encoding="utf-8"))
    rows = mirror_index["releases"]
    pairs = [(row["edition"], row["channel"]) for row in rows]
    assert len(pairs) == len(set(pairs)), pairs
    pick = {row["channel"]: row for row in rows if row["edition"] == "minecraftbedrock.standard"}
    assert set(pick) == {"stable", "testing"}, sorted(pick)
    assert pick["stable"]["version"] == "9.9.9-test"
    assert pick["testing"]["version"] == "9.9.9-test"
    for field in ("asset", "url", "sha256", "size"):
        assert pick["stable"][field] == pick["testing"][field], field
    assert not any(row["asset"] == "old.zip" for row in rows)
    assert any(row["asset"] == "keep.zip" for row in rows)
    notes = (mirrored / "RELEASE_NOTES.md").read_text(encoding="utf-8")
    assert "also published to the `testing` channel" in notes

    # Horizon optional package staging & safety checks
    hz_out = tmp / "hz-out"
    for name in ("horizon-client", "horizon-ctl", "horizon-prepare", "fbdev-probe", "horizon-audit.so"):
        fake_aarch64(artifacts / name)
    subprocess.run([
        sys.executable, str(ROOT / "scripts" / "build_releases.py"),
        "--version", "9.9.9-test", "--out-dir", str(hz_out),
        "--channel", "stable", "--mirror-channel", "testing",
        "--base-index", str(tmp / "no-base-index.json"),
        "--standard-arm64-client", str(artifacts / "standard-arm64"),
        "--standard-armhf-client", str(artifacts / "standard-armhf"),
        "--context-bridge", str(artifacts / "context-bridge"),
        "--horizon-client", str(artifacts / "horizon-client"),
        "--horizon-ctl", str(artifacts / "horizon-ctl"),
        "--horizon-prepare", str(artifacts / "horizon-prepare"),
        "--fbdev-probe", str(artifacts / "fbdev-probe"),
        "--horizon-audit", str(artifacts / "horizon-audit.so"),
    ], check=True)
    hz_zip = hz_out / "horizon-aarch64-v9.9.9-test.zip"
    assert hz_zip.is_file()
    assert (hz_out / "horizon-aarch64-v9.9.9-test.spdx.json").is_file()
    with zipfile.ZipFile(hz_zip) as archive:
        names = archive.namelist()
        assert "ports/Horizon.sh" in names
        assert "ports/horizon/bin/horizon-client" in names
        assert "ports/horizon/h700-present/fbdev-probe" in names
        assert "ports/horizon/h700-present/horizon-audit.so" in names
        assert not any("resources/" in n or "saves/" in n or n.endswith(".jar") for n in names)
    hz_index = json.loads((hz_out / "release-index.json").read_text(encoding="utf-8"))
    assert {row["edition"] for row in hz_index["releases"]} == {
        "minecraftbedrock.standard", "horizon.aarch64"
    }
    subprocess.run([
        sys.executable, str(ROOT / "scripts" / "check_release_safety.py"),
        "--zip", str(hz_out / "minecraftbedrock-standard-v9.9.9-test.zip"),
        "--zip", str(hz_zip),
        "--zip", str(hz_out / "minecraftbedrock-source-v9.9.9-test.zip"),
    ], check=True)

tracked = json.loads((ROOT / "release-index.json").read_text(encoding="utf-8"))
assert tracked["schema"] == 2
seen = {}
for row in tracked["releases"]:
    key = (row["edition"], row["channel"])
    assert key not in seen, f"duplicate release-index row for {key}"
    seen[key] = row
    assert row["channel"] in ("stable", "testing"), row
    assert len(row["sha256"]) == 64 and not set(row["sha256"]) - set("0123456789abcdef"), row
    assert row["size"] > 0, row
    assert row["minimum_updater"] >= 2, row
    assert row["url"].endswith("/" + row["asset"]), row
for (edition, channel), row in seen.items():
    other = seen.get((edition, "testing" if channel == "stable" else "stable"))
    if other is not None and other["version"] == row["version"]:
        for field in ("asset", "url", "sha256", "size"):
            assert other[field] == row[field], (edition, field)

print("release builder tests passed")
