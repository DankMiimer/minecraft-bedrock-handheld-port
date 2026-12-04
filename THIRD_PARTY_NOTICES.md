# Third-Party Notices

This repository is a distribution wrapper around several upstream projects.

| Component | Source | License / notice |
|---|---|---|
| mcpelauncher-manifest / mcpelauncher-client | https://github.com/minecraft-linux | GPL-3.0 |
| game-window | https://github.com/minecraft-linux/game-window | MIT |
| eglut | https://github.com/minecraft-linux/eglut | MIT |
| libc-shim | https://github.com/minecraft-linux/libc-shim | part of the minecraft-linux launcher stack |
| linux-gamepad | https://github.com/MCMrARM/linux-gamepad | MIT |
| OpenSSL, libpng, libudev, libatomic | bundled in the release zip | license texts are included in `minecraftbedrock/licenses/` inside the release package |
| Monocraft font (menu) | https://github.com/IdreesInc/Monocraft | SIL OFL 1.1 (`minecraftbedrock/licenses/OFL-1.1-Monocraft.txt`) |
| Google-Play-API (`gplaydl`, `gplayver`) | https://github.com/minecraft-linux/Google-Play-API | Apache-2.0 (license beside the optional downloader binaries) |
| `mcpe-signin` (downloader sign-in window) | `tools/ondevice-downloader/google-signin-quick/main.cpp` in this repository | GPL-3.0-or-later |
| `libqt-xcb-glx-compat.so` (downloader Qt GLX probe shim) | `tools/ondevice-downloader/qt-xcb-glx-compat.c` in this repository | GPL-3.0-or-later |
| Horizon (`horizon-client`, `horizon-ctl`, `horizon-prepare`) | https://github.com/horizon-rust/horizon · https://github.com/gamecorner-033/horizon-muos | MIT (`horizon/licenses/LICENSE.horizon.txt`) |
| `h700-present` (`fbdev-probe`, `horizon-audit.so`) | `source_release/h700-present/` (vendor from https://github.com/Producdevity/portmaster-unity-toolkit `6a243dc6eb41396efbe9e42bd9b31ebec747f3ca`) | MIT (`licenses/LICENSE.h700-present.txt`) |

Every executable shipped with the on-device downloader is recorded in
`portmaster/minecraftbedrock/minecraftbedrock/downloader/PROVENANCE.json` with
its SHA-256, size, upstream commit or in-repo source, licence text, and build
script. `scripts/check_downloader_policy.py` fails the build if a shipped binary
is missing from that manifest or no longer matches it. See
`DOWNLOADER-POLICY.md`.

The RG34XXSP on-device downloader fetches its optional Qt browser runtime from
the official minecraft-linux AppImage release and its Qt virtual-keyboard input
plugin from Debian only after the user selects that feature. The H700 display
bridge comes from PortMaster's checksum-verified Weston/GL4ES runtime. Those
optional runtime files are not redistributed in this repository or its release
archive.

Release packages also include `source_release/`, which contains the exact patch
set and base/result commit list used for the distributed launcher binary.

Minecraft itself is owned by Mojang Studios and Microsoft. No Minecraft APKs,
extracted libraries, assets, worlds, or other game files are included.

NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH
MOJANG OR MICROSOFT.
