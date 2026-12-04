# Horizon (Rust Edition) handheld package

This optional ARM64 package provides the **Horizon (Rust Edition, Minecraft Java 26.3)** runtime and cross-CFW launcher for PortMaster (`horizon.aarch64`). It can be launched directly from Ports (`Horizon`) or from the unified **Minecraft Bedrock** launcher menu (**Minecraft Rust Edition**).

**No game files are included.** Users must supply their own legally owned Minecraft Java Edition 26.3 game assets (`horizon/resources/`) using `horizon-prepare` or Horizon's asset preparation guide.

**NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH MOJANG OR MICROSOFT.**

## Supported / Tested Targets

- **Anbernic RG34XX-SP (Knulli / Batocera 42, H700):** Tested with `h700-present` 4-page async framebuffer presentation, 1.32 GHz CPU budget (restored on exit), and Mali-G31 terrain buffer reservation.
- **Anbernic RG DS (ROCKNIX / Sway, RK3568):** Tested with `DSI-2` `640x480` placement, `retrogame_joypad` mapping, `libEGL.so.1` Weston/Crusty wrapping, and `section-sides off`.
- **Anbernic RG34XX-SP / RG35XX-SP (muOS, H700):** Capability-driven `720x480`/`640x480` framebuffer detection and system/fallback audio & udev libraries.

Other ARM64 PortMaster CFWs run through the capability-driven Weston/Crusty fallback and are unverified until tested on hardware.
