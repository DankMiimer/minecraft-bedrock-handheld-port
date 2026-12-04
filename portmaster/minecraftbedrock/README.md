# Minecraft Bedrock handheld port

This archive installs an unofficial PortMaster launcher for a legally owned
Android copy of Minecraft Bedrock. It runs the native ARM game library through
the open-source minecraft-linux launcher.

This checkout contains an unpublished compatibility candidate. Isolated trials
reach the launcher and game on RG34XX-SP, RGDS and an Aurknix R36S clone.
Performance work and the complete R36S/armhf physical acceptance matrix remain
pending. The RGDS second-screen companion is experimental; the standard edition
can use its primary screen without that companion.

Firmware scope: Knulli, muOS and ROCKNIX each have a physical reference device.
The ArkOS family (ArkOS, dArkOS, DarkOS RE) does not, and is not supported by
this release — its code paths are present but no device has ever run them.

**No game files are included.** Supply your own official full APK, APKM/APKS/
XAPK bundle, or complete split-APK set.

**NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH
MOJANG OR MICROSOFT.**

## Install this archive

Extract the archive at the root of the storage containing your ROM folders:

| Firmware | Extract to |
|---|---|
| muOS | SD-card root (`/mnt/mmc` or `/mnt/sdcard`) |
| Knulli | Share root or second SD-card root containing `roms/` and `ports/` |
| ROCKNIX | Games-partition root (`/storage/roms` on-device) |
| R36S-class setup | Storage root containing `roms/ports/` |

Refresh the Ports list and launch **Minecraft Bedrock** once. This creates:

```text
ports/minecraftbedrock-data/apk/
```

Copy your official APK files or one untouched APKM/APKS/XAPK bundle there,
launch again, choose **Install APK**, and select the complete detected set.
Keep all files from one split download together. Installation may take several
minutes; wait for the progress screen to finish.

On RG34XXSP/H700 with Knulli Scarab, **Get APK from Google Play** is an
experimental optional alternative. It opens Google's own sign-in page with a
controller-operated on-screen keyboard, downloads the selected owned ARM64
split set into the same `apk/` folder, validates it, and installs it. First use
may add about 700 MB for the browser runtime. The feature does nothing unless
selected, and the menu can remove both its saved session and optional runtime.

The installer validates Android package metadata, signing data, dependencies,
and ABI before publishing the new version. Installs are locked and journaled;
the next attempt safely rolls back a power-interrupted commit. A failed or
mixed set does not overwrite an existing install.

## Pick the correct APK

| Your device | Build to download |
|---|---|
| Most 64-bit handhelds, H700 devices, and RGDS | **64-bit** (`arm64-v8a`) |
| 32-bit R36S/RK3326-class firmware | **32-bit** (`armeabi-v7a`) |

For ARM64, use the original **1.21.51.01** build and enable **Handheld UI** in
Settings for readable menus. For ARMHF, use **1.16.221.01**. The launcher checks
the actual game-library fingerprint; repackaged files with the same version
label can differ.

Other RenderDragon builds remain version-specific experiments. Versions 1.26
and newer are unsupported.

Windows arm64 users can download their own Google Play purchase with:

https://github.com/DankMiimer/mcbedrock-get/releases/latest

The helper requires Ubuntu under WSL and the Google account that owns the
Android edition. It downloads no game for an account without that entitlement.
For the full guide and armhf instructions, visit:

https://github.com/DankMiimer/minecraft-bedrock-handheld-port/blob/main/GETTING-BEDROCK-APKS.md

## Launcher menu

- **Play** starts the selected installed version.
- **Minecraft Rust Edition** opens a ready Horizon installation from the standard ARM64 launcher.
- **Versions** selects or removes game versions without deleting worlds.
- **Get APK from Google Play** optionally downloads and installs an owned copy
  on the RG34XXSP/Knulli prototype.
- **Install APK** installs one validated full APK, APK bundle, or split set.
- **Settings** controls FPS, render distance, ABI, UI scale, VSync, and tuning.
- **Backup** saves and restores profiles, worlds, and launcher settings.
- **Update port** checks the package and preserves edition settings and shared data.
  After an interrupted activation, reopening the launcher restores the previous
  installation or finishes retaining its rollback copy if activation had committed.
- **Support bundle** creates a local redacted diagnostic archive.
- **Controller test** records local input detection for device reports.

The 32-bit R36S path defaults to 10 FPS, requests 2 chunks, and disables
expensive visual effects. Some Bedrock builds enforce a higher render-distance
minimum. Change FPS or distance in **Settings**; turn off **Auto-tune options**
to opt out of the remaining visual preset.

Controls: D-pad navigates, **A** selects, **B** returns, **X** deletes, and
Left/Right changes settings.

### Horizon (Rust Edition)

Install the optional `horizon-aarch64` package directly from the launcher's
**Install Horizon (Rust Edition)** item over Wi-Fi, or extract
`horizon-aarch64-v2.1.1.zip` into your storage root so `Horizon.sh` and
`horizon/` sit beside `minecraftbedrock/`. Prepare the assets from your own
Java Edition 26.3 installation (`horizon-prepare` or `Install_Assets`) into
`ports/horizon/resources/`. **No game files are included.** Once prepared,
**Minecraft Rust Edition** launches Horizon directly from the unified menu
(even with no Bedrock APK installed). [Horizon installation guide](https://playhorizon.dev/docs/install) · [H700 handheld build](https://github.com/gamecorner-033/horizon-muos).

Horizon uses its own worlds, settings, and runtime. Manage its installation
and backups through Horizon's folder. The Knulli RG34XX-SP is the reference
for the handheld build used during integration.

## Editions and shared data

The standard archive supports normal single-screen aarch64 and armhf
PortMaster systems. RGDS users need the separate arm64 RGDS archive for the
dual-screen companion, touch routing, on-screen keyboard supervision, live
status, local-world map, and SELECT screen swapping.

**The RGDS second-screen companion is experimental and in early development.**
One RG DS on ROCKNIX/Sway is the whole of the evidence behind it, and that is
also the only supported host. The game itself behaves as it does in the standard
edition; everything on the lower screen is the experimental part. Use the
standard edition unless you want to help test this one.

Both editions share only user-owned data:

```text
ports/minecraftbedrock-data/
  apk/       original APKs
  versions/  extracted game versions
  profiles/  worlds and player data
  backups/   backup archives
  downloader/ private Google Play session and optional browser (only if used)
```

Port code, game runtime, logs, and update state remain separate. The first 2.x
launch safely migrates a 1.x layout and refuses ambiguous collisions instead
of overwriting either copy.

## Important limitations

- Compatibility is best effort unless the exact device/firmware combination
  is marked Validated.
- Xbox/Marketplace behavior is not a supported release gate; local worlds and
  LAN are the primary supported play paths.
- Versions from 1.18.30 onward stutter badly and have very small menus.
- The RGDS second-screen companion is experimental; see above.
- RGDS terrain mapping is available for local worlds only. Remote/LAN worlds
  retain live status but show `REMOTE WORLD / MAP UNAVAILABLE`.
- Never share APKs, extracted libraries/assets, worlds, profiles, account data,
  or `libminecraftpe.so` in public reports.

For troubleshooting, current compatibility status, source, and checksums:

https://github.com/DankMiimer/minecraft-bedrock-handheld-port
