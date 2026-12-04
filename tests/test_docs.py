#!/usr/bin/env python3
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = (ROOT / "VERSION").read_text(encoding="utf-8").strip()

root_readme = (ROOT / "README.md").read_text(encoding="utf-8")
package_readme = (ROOT / "portmaster" / "minecraftbedrock" / "README.md").read_text(encoding="utf-8")
guide = (ROOT / "GETTING-BEDROCK-APKS.md").read_text(encoding="utf-8")

assert VERSION in root_readme
for snippet in (
    f"minecraftbedrock-standard-v{VERSION}.zip",
    f"horizon-aarch64-v{VERSION}.zip",
    f"minecraftbedrock-source-v{VERSION}.zip",
    f"minecraftbedrock-standard-v{VERSION}.spdx.json",
    f"horizon-aarch64-v{VERSION}.spdx.json",
    "ports/minecraftbedrock-data/apk/",
    "arm64-v8a",
    "armeabi-v7a",
    "1.16.221.01",
    "1.21.51.01",
    "Get APK from Google Play",
    "RG DS",
    "No game files are included",
    "NOT AN OFFICIAL MINECRAFT PRODUCT",
):
    assert snippet in root_readme, f"missing from root README: {snippet}"

assert f"horizon-aarch64-v{VERSION}.zip" in package_readme

for snippet in (
    "ports/minecraftbedrock-data/apk/",
    "arm64-v8a",
    "armeabi-v7a",
    "1.16.221.01",
    "1.21.51.01",
    "Get APK from Google Play",
    "No game files are included",
    "NOT AN OFFICIAL MINECRAFT PRODUCT",
):
    assert snippet in package_readme, f"missing from package README: {snippet}"
    assert snippet in guide, f"missing from APK guide: {snippet}"

# Neither release archive nor guide should advertise the removed RGDS edition or mcbedrock-get helper.
for removed in ("minecraftbedrock-rgds-v", "mcbedrock-get"):
    assert removed not in guide, f"stale reference {removed} in guide"
    assert removed not in package_readme, f"stale reference {removed} in package README"

# Neither README may imply that R36S armhf physical validation is complete.
for doc_name, text in (("README.md", root_readme), ("portmaster/minecraftbedrock/README.md", package_readme)):
    assert "R36S" in text and "pending" in text, f"{doc_name} must mark R36S physical validation pending"

for doc in (ROOT / "README.md", ROOT / "GETTING-BEDROCK-APKS.md"):
    text = doc.read_text(encoding="utf-8")
    for target in re.findall(r"\[[^\]]+\]\(([^)#]+)", text):
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        assert (doc.parent / target).exists(), f"broken relative link {target} in {doc.name}"

print("documentation consistency checks passed")
