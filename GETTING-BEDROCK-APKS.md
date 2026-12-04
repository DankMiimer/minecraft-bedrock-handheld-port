# Downloading your owned Bedrock APKs

This guide obtains **1.16.221.01** (recommended), **1.21.51.01** (newest tested
original), or an explicitly experimental 1.16–1.21 build for the handheld port
from your own Google Play purchase.

**No game files are included.** This project does not host APKs, bypass a
license check, or download Minecraft for an account that does not own it.

**NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH
MOJANG OR MICROSOFT.**

## Before you start

- The Google account must own Minecraft on **Google Play**. Xbox, Windows,
  Switch, PlayStation, Amazon, and Samsung purchases are separate.
- Select `arm64-v8a` for most 64-bit handhelds, H700 devices, and RG DS.
- Select `armeabi-v7a` for R36S/RK3326 users on 32-bit armhf firmware.

## Built-in on-device Google Play downloader

The standard launcher includes **Get APK from Google Play** on supported 64-bit
H700 handhelds running **Knulli**, **Batocera**, or **muOS**. Nothing is
downloaded and no Google sign-in is opened unless you select it; users on other
devices or users who already have APK files can use **Install APK** directly.

1. Connect the handheld to Wi-Fi and open **Minecraft Bedrock**.
2. Choose **Get APK from Google Play**, then choose the recommended **1.16.221.01**
   or tested **1.21.51.01** tile. **Other versions [EXPERIMENTAL]** lists all
   catalogued 1.16–1.21 ARM64/ARM32 releases and previews; use Left/Right for
   architecture and **X** for release/preview. Unknown builds may not work.
3. Confirm the first-use storage notice. A browser runtime adds about 700 MB
   after extraction; an already present compatible runtime is reused.
4. On Google's own sign-in page, use the controller-driven on-screen keyboard to
   enter your account credentials and approve login on your phone when asked.
   D-pad moves the pointer, **A** clicks, **B** goes back, and the shoulders
   scroll.
5. Approve the launcher's one-time credential handoff. The port downloads the
   selected split set directly into `ports/minecraftbedrock-data/apk/`,
   verifies its package identity, version code, Mojang signer, split
   completeness, and ABI, then installs it.

The saved session lives only under
`ports/minecraftbedrock-data/downloader/`, with private (`0700` / `0600`) file
permissions. Use **Sign out of Google Play** to remove the session, or **Remove
optional downloader** to remove its browser runtime and session while keeping
APKs, installed versions, and worlds. An ARM32 choice on an H700 device
downloads an `armeabi-v7a` set for transfer to an armhf target; it does not turn
the ARM64-only on-device browser into an armhf application.

## Supplying your own APKs manually (ROCKNIX / RG DS, armhf, offline)

If your device is not on the built-in downloader matrix (for example **Anbernic
RG DS** on **ROCKNIX**, or a 32-bit R36S/armhf system), supply your own official
Android APK, untouched APKM/APKS/XAPK bundle, or complete split-APK set exported
from a device where you purchased Minecraft on Google Play:

| Version | arm64 (`arm64-v8a`) | armhf (`armeabi-v7a`) | Notes |
|---|---:|---:|---|
| **1.16.221.01** | 971622101 | 951622101 | Recommended default; readable UI scaling and best performance |
| **1.21.51.01** | 972105101 | 952105101 | Newest tested original no-RenderDragon ARM64 build (enable Handheld UI in Settings) |
| **1.16.40.02** | 943164002 | 941164002 | Early legacy-GLES build |
| **1.11.4.2** | — | 871110402 | Best measured no-GPU armhf build (7.03 fps) |

Google Play uses different version codes for `arm64-v8a` and `armeabi-v7a` even
when the version name matches. Keep all split APKs from one download together
(for example `base.apk`, `split_config.arm64_v8a.apk`, `split_config.en.apk`,
`split_config.xxhdpi.apk`), or keep one untouched `.apkm`/`.apks`/`.xapk` bundle.

Copy the files into:

```text
ports/minecraftbedrock-data/apk/
```

Then launch **Minecraft Bedrock**, choose **Install APK**, select the detected
set, and wait for the progress screen to finish. The on-device installer checks
package identity (`com.mojang.minecraftpe`), Mojang signature, split
completeness, and matching ABI (`arm64-v8a` for 64-bit handhelds including RG DS,
or `armeabi-v7a` for 32-bit armhf firmware) before atomic installation. Never mix
APKs from different versions, dates, or architectures (`x86`/`x86_64` APKs will
be rejected).

## Troubleshooting

- **Get APK from Google Play is greyed out:** Currently enabled on 64-bit H700
  handhelds running Knulli, Batocera, or muOS (tested on muOS and Knulli). On
  ROCKNIX (including RG DS) or armhf devices, place your APK set in
  `ports/minecraftbedrock-data/apk/` and use **Install APK**.
- **Play offers Minecraft for sale:** Sign out in the launcher menu and sign in
  with the Google account that owns the Google Play Android edition.
- **Installer says the set is incomplete or ABI mismatches:** Copy every APK
  from one download, do not mix `arm64-v8a` and `armeabi-v7a`, and avoid 1.26+
  builds (PairIP/new-ABI builds are unsupported).
