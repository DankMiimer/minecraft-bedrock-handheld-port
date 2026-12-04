# Minecraft Bedrock handheld port

This archive installs an unofficial PortMaster launcher for a legally owned
Android copy of Minecraft Bedrock. It runs the native ARM game library through
the open-source minecraft-linux launcher.

Supported firmware includes Knulli, muOS, and ROCKNIX (including Anbernic RG DS
on its primary screen). Performance work and the complete R36S/armhf physical
acceptance matrix remain pending. The ArkOS family (ArkOS, dArkOS, DarkOS RE)
has no physical reference device and is not supported by this release — its code
paths are present but no device has ever run them.

**No game files are included.** Supply your own official full APK, APKM/APKS/
XAPK bundle, or complete split-APK set (or use the launcher's built-in Google
Play sign-in downloader on supported 64-bit H700 systems).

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

On supported 64-bit H700 systems (Knulli, Batocera, muOS), you can choose
**Get APK from Google Play** directly inside the launcher menu. It opens
Google's own sign-in page with a controller-operated on-screen keyboard,
downloads the selected owned split set into `apk/`, validates it, and installs
it. First use may add about 700 MB for the browser runtime. The feature does
nothing unless selected, and the menu can remove both its saved session and
optional runtime.

On ROCKNIX (including Anbernic RG DS), armhf systems, or offline installs, copy
your official APK files or one untouched APKM/APKS/XAPK bundle into
`ports/minecraftbedrock-data/apk/`, launch again, choose **Install APK**, and
select the complete detected set. Keep all files from one split download
together. Installation may take several minutes; wait for the progress screen
to finish.

The installer validates Android package metadata, signing data, dependencies,
and ABI before publishing the new version. Installs are locked and journaled;
the next attempt safely rolls back a power-interrupted commit. A failed or
mixed set does not overwrite an existing install.

## Pick the correct APK

| Your device | Build to download |
|---|---|
| Most 64-bit handhelds, H700 devices, and RG DS | **64-bit** (`arm64-v8a`) |
| 32-bit R36S/RK3326-class firmware | **32-bit** (`armeabi-v7a`) |

For ARM64, use **1.16.221.01** (recommended default) or the original
**1.21.51.01** build with **Handheld UI** enabled in Settings for readable menus.
For ARMHF, use **1.16.221.01**. The launcher checks the actual game-library
fingerprint; repackaged files with the same version label can differ.

Other RenderDragon builds remain version-specific experiments. Versions 1.26
and newer are unsupported.

For the full APK guide and manual split instructions, visit:

https://github.com/DankMiimer/minecraft-bedrock-handheld-port/blob/main/GETTING-BEDROCK-APKS.md

## Launcher menu

- **Play** starts the selected installed version.
- **Minecraft Rust Edition** opens a ready Horizon installation from the standard ARM64 launcher.
- **Versions** selects or removes game versions without deleting worlds.
- **Get APK from Google Play** optionally downloads and installs an owned copy
  on supported 64-bit H700 devices (Knulli, Batocera, muOS).
- **Install APK** installs one validated full APK, APK bundle, or split set.
- **Settings** controls FPS, render distance, ABI, UI scale, VSync, and tuning.
- **Backup** saves and restores profiles, worlds, and launcher settings.
- **Update port** checks the package and preserves shared data. After an
  interrupted activation, reopening the launcher restores the previous
  installation or finishes retaining its rollback copy if activation committed.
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
`horizon-aarch64-v2.2.0.zip` into your storage root so `Horizon.sh` and
`horizon/` sit beside `minecraftbedrock/`. Prepare the assets from your own
Java Edition 26.3 installation (`horizon-prepare` or `Install_Assets`) into
`ports/horizon/resources/`. **No game files are included.** Once prepared,
**Minecraft Rust Edition** launches Horizon directly from the unified menu
(even with no Bedrock APK installed). [Horizon installation guide](https://playhorizon.dev/docs/install) · [H700 handheld build](https://github.com/gamecorner-033/horizon-muos).

Horizon uses its own worlds, settings, and runtime. Manage its installation
and backups through Horizon's folder. Works on Knulli H700, muOS H700, and
ROCKNIX (RG DS primary screen).

## User data layout

All user-owned data lives under:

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
- Never share APKs, extracted libraries/assets, worlds, profiles, account data,
  or `libminecraftpe.so` in public reports.

For troubleshooting, current compatibility status, source, and checksums:

https://github.com/DankMiimer/minecraft-bedrock-handheld-port
