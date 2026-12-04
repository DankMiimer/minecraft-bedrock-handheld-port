# Bedrock compatibility registry

This file is generated from `minecraftbedrock/compat/compatibility.json`.

| Bedrock | ABI | Status | Renderer | Recommendation | Guards / notes |
|---|---|---|---|---|---|
| 1.16.40.02 | armhf | Best Effort | legacy_gles_no_renderdragon | Optional Smoke | older no-RenderDragon armhf anchor; physical release gate pending; the EduMode and HTTP-resolver guards are arm64-only code paths and cannot apply here, so the launcher forces offline startup instead |
| 1.16.221.01 | arm64 | Best Effort | legacy_gles_no_renderdragon | Legacy Fallback | edumode_guard; http_resolver_guard; older lightweight ARM64 fallback; the original 1.21.51.01 with the version-gated Handheld UI pack is now the ARM64 recommendation; historical guarded patches, rendering and audio evidence remains recorded, with full acceptance pending |
| 1.16.221.01 | armhf | Best Effort | legacy_gles_no_renderdragon | Recommended | recommended armhf target for usable UI scaling; R36S KMSDRM validation required; the EduMode and HTTP-resolver guards are arm64-only code paths and cannot apply here, so the launcher forces offline startup instead |
| 1.17.41.01 | arm64 | Best Effort | renderdragon_or_unclassified | Optional Smoke | RenderDragon-era compatibility smoke only; not a 2.0 release gate because of severe handheld stutter; the HTTP-resolver guard is pinned to the arm64 1.16.221.01 binary and cannot apply here |
| 1.20.15.01 | arm64 | Best Effort | renderdragon_or_unclassified | Optional Smoke | RenderDragon-era compatibility smoke only; not a 2.0 release gate because of severe handheld stutter |
| 1.20.51.01 | arm64 | Best Effort | renderdragon_or_unclassified | Optional Smoke | assets: preserve_nested; RenderDragon-era compatibility smoke only; not a 2.0 release gate because of severe handheld stutter |
| 1.20.62.02 | arm64 | Best Effort | renderdragon_or_unclassified | Optional Smoke | optional: auto_compaction; assets: preserve_nested; guarded compaction signature matched and timed launch/cleanup passed on RG34XX-SP/Knulli; retained as an optional compatibility smoke, not a 2.0 release gate |
| 1.21.50.28 | arm64 | Best Effort | renderdragon_or_unclassified | Optional Smoke | RenderDragon-era compatibility smoke only; not a 2.0 release gate because of severe handheld stutter |
| 1.21.51.01 | arm64 | Best Effort | legacy_gles_no_renderdragon | Recommended | assets: preserve_nested; library SHA-256: `45382be72491…`; limitation: The Handheld UI pack is gated to this exact ARM64 library; unrecognised reuploads do not receive its overrides; recommended ARM64 original-release native library with the Handheld UI size fix; the installed RG34XX-SP UI pack was verified against source on 2026-10-30, and the standard EGLUT/SDL-input candidate has user-reported gameplay, controls and audio on RGDS/ROCKNIX; the full configuration acceptance matrix remains pending |
| 1.21.51.01 | arm64 | Best Effort | unclassified_reupload | Not Recommended | assets: preserve_nested; warning: This 1.21.51.01 native library does not match the tested original no-RenderDragon fingerprint. A later reupload enabled RenderDragon and may stutter badly; use 1.16.221.01 or the fingerprinted original release.; version-name-only classification is unsafe because the later reupload reused 1.21.51.01 with different renderer behavior |
| 1.26.32.2 | arm64 | Unsupported | new_android_abi | Not Recommended | PairIP/new Android ABI |

## Labels

- **Validated** — Passed the physical reference matrix.
- **Best Effort** — Uses a tested capability path but is not validated on this exact combination.
- **Unsupported** — Known ABI, licensing, graphics, or launcher incompatibility.

## Recommendations

- **Recommended** — Default everyday build with the best handheld UI scaling.
- **Newest Tested No RenderDragon** — Newest exact no-RenderDragon artifact tested on the physical arm64 matrix.
- **Legacy Fallback** — Older lightweight ARM64 alternative; ARMHF recommendation remains separate.
- **Optional Smoke** — Selectable for compatibility diagnostics but not a release gate.
- **Not Recommended** — Known or unclassified renderer variant that is not selected automatically.

## Default admission

- `1.16-1.21`: **Best Effort**
- `1.26+`: **Unsupported**: PairIP/new Android ABI requires legal upstream launcher support
