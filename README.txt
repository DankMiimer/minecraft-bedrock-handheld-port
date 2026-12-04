Minecraft Bedrock for PortMaster - maintainer summary
=====================================================

Current end-user instructions are in README.md.

This repository builds the single unified PortMaster launcher and optional
Horizon add-on from one shared, versioned core:

* minecraftbedrock-standard-vX.Y.Z.zip
  Lightweight single-screen PortMaster package for arm64 and armhf (including
  Anbernic RG DS primary screen on ROCKNIX/Sway), with unified Bedrock +
  Horizon menu orchestration and built-in Google Play APK downloader support on
  H700 firmware.
* horizon-aarch64-vX.Y.Z.zip
  Optional arm64 Horizon (Rust Edition, Java 26.3) runtime package, indexed
  as edition horizon.aarch64 for in-menu Wi-Fi installation/updates or manual
  extraction. Contains no Mojang game assets or worlds.

The legacy dual-screen RGDS edition (minecraftbedrock-rgds) and desktop
mcbedrock-get helper were discontinued in v2.2.0.

The current source version is in VERSION. Release manifests, archive names,
release notes, checksums, SPDX SBOMs, and release-index entries are generated
from it by scripts/build_releases.py.

Canonical source
----------------

* portmaster/minecraftbedrock/       shared launcher and standard package
* portmaster/horizon/                cross-CFW Horizon (Rust Edition) overlay
* source_release/                    launcher patches and exported context API
* build/{clients,companions}/        pinned container build recipes
* tools/ondevice-downloader/         built-in Google Play downloader sources
* scripts/ and tests/                release tooling and automated gates

Root-level legacy launchers, device dumps, MCPE_versions, exported_apks,
eglut_build outputs, and scratchpad material are historical, generated, or
private inputs. They are not package sources and the release safety checks
reject them.

Data and updates
----------------

User data lives in:

  $PORTS/minecraftbedrock-data/{apk,versions,profiles,backups,downloader}

Edition configuration, logs, runtime state, caches, and update channels remain
separate. Existing installs are migrated transactionally with a recovery
manifest, collision protection, compatibility links, and rollback retained
until the first clean launch.

Users must supply legally acquired official Mojang APKs (via the built-in
Get APK from Google Play option on supported H700 systems, or by copying
verified APKs into ports/minecraftbedrock-data/apk/). No game files, APKs,
credentials, analysis dumps, or DRM/license bypasses are distributed. Full
APKs and complete split sets are grouped by package, version, signer, splits,
and ABI before atomic extraction. PairIP/new-ABI 1.26 packages are rejected
before installation.

Compatibility
-------------

Host support is capability-selected rather than inferred from brittle OS or
CPU-core-name heuristics. The resolver covers Wayland/Sway (including RG DS
primary display), Mesa KMSDRM, H700 proprietary Mali/Weston, and X11 fallback
paths, plus display modes, audio, controller, touch, permissions, and active
resolution.

Firmware scope: Knulli, muOS and ROCKNIX each have a physical reference device.
The ArkOS family (ArkOS, dArkOS, DarkOS RE) does not and never has, so it is
out of scope for this release -- its code paths ship unverified,
mcpe_cfw_support() reports them as such, and docs/CFW-CONTRACTS.md marks every
clause assumed.

Compatibility labels are evidence based:

* Validated: passed the physical reference matrix.
* Best effort: admitted by a tested capability/backend path but not physically
  validated on that exact device/version.
* Unsupported: a known ABI, PairIP, graphics, or runtime incompatibility.

Bedrock 1.16.221.01 is the recommended/default version because its UI scaling
works best on handheld displays. The exact original 1.21.51.01 native library
registered in the compatibility database is the newest tested no-RenderDragon
arm64 build. Unknown 1.21.51.01 reuploads are warned and not recommended; the
version string alone is not used to infer renderer behavior.

Build and verify
----------------

Run the automated host suite:

  bash tests/run_all.sh

Pinned cross-builds are defined in build/clients/Dockerfile,
build/clients/Dockerfile.armhf-buster, and build/companions/Dockerfile. The
GitHub workflow builds the standard aarch64/armhf clients and context bridge,
assembles the release twice, and compares every artifact byte for byte. Stable
publication remains gated on the documented physical reference matrix.
