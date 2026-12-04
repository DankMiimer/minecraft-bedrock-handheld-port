# PortMaster ARM compatibility update

Date: 2026-10-29. Implementation started 2026-10-30; current changes and exact
evidence are recorded in [the implementation note](PORTMASTER-COMPATIBILITY-IMPLEMENTATION.md).

## Outcome and scope

Make the standard edition discover its environment and provide usable launch,
gameplay, menus, text entry and exit controls on ARM PortMaster handhelds without
requiring a device-specific patch. Cover devices with zero, one or two sticks.
Keep the existing RGDS companion as a separate optional edition; it is not a
requirement for playing on a dual-screen handheld's primary display.

The engineering target is every ARM PortMaster configuration that satisfies the
game's measured requirements. PortMaster availability alone does not establish
that an Android Bedrock binary can run: CPU instructions, Linux userland ABI,
kernel, graphics implementation, memory and the supplied game build all matter.
Configurations outside those requirements must receive a specific explanation
and a safe return to the frontend. Do not advertise universal device validation.

Use the fingerprinted original 1.21.51.01 ARM64 library with the existing Handheld
UI size fix, and 1.16.221.01 for ARMHF, as the gameplay targets. This follows the
user's 2026-10-30 clarification and installed RG34XX-SP reference. Additional game versions remain separately gated by
ABI, renderer and library fingerprint. This update does not make every Bedrock
version compatible or extend the optional Google sign-in browser to every GPU.

## Basis and current gaps

Reviewed local source at `4ed3fb1fdd7a4aa9769107f424cbf9483afc1b87`, version 2.0.1,
including the existing uncommitted `run_bedrock.sh` settings-refresh change.
Preserve that change during implementation. Historical device results below
come from repository documentation; they were not rechecked on hardware today.

| Area | Existing implementation | Work required |
| --- | --- | --- |
| Platform detection | `lib/platform.sh`, `lib/common.sh`, captured fixtures, shared audio and failsafe helpers | Make all consumers use the same result; establish executable and renderable capability rather than file presence |
| ARM clients | aarch64 EGLUT/Weston/Crusty; armhf SDL3; pinned source patches | Separate architecture from display backend; establish dependency and kernel floors for each shipped artifact |
| ARM build baseline | Bookworm build plus an existing armhf Buster recipe | Ensure release builds select the intended recipe and record actual ELF/symbol requirements |
| 64-bit graphics | `run_bedrock.sh` chooses Wayland, Mali, otherwise X11 | Handle a real KMSDRM device without an X server; never select X11 merely because other paths did not match |
| Controller mappings | LOVE and armhf consume SDL mappings; EGLUT reads a separate linux-gamepad database | Let PortMaster's effective physical mapping drive every consumer |
| Unknown controllers | `genmap.py` guesses semantic buttons from evdev codes and skips already-known GUIDs | Replace guessing; generic GUIDs can identify several different layouts |
| Launcher controls | Semantic LOVE callbacks plus GUID exceptions and RG34XX-SP raw-button fallback | Give unknown pads a measured mapping path and consistent confirm/back prompts |
| Input diagnostics | `controller_diag.py` samples raw evdev ranges | Report the actual SDL mapping and application-visible actions; retain device attribution rather than merging controls across pads |
| Controls metadata | `port.json` requires `analog_2` | Add and validate complete zero-/one-stick profiles before relaxing the requirement |
| Lifecycle and storage | Existing frontend restoration, `pm_finish`, migrations and shared data | Audit early exits and helper ownership; close remaining raw-symlink and split-install gaps |
| Coverage | Repository records H700/Knulli and muOS play, plus RGDS/ROCKNIX; armhf/ArkOS acceptance remains pending | Revalidate this update and expand by capability family; old resolver results do not certify a new package |

The old [platform plan](PLATFORM-COMPAT-PLAN.md) records substantial completed
work. Reuse it, [CFW contracts](CFW-CONTRACTS.md), [testing evidence](../TESTING.md),
the [failsafe register](FAILSAFES.md), existing probes and tests. Where old prose
and current source differ, investigate the source and measured artifact first.

## Architecture decisions

1. **PortMaster supplies physical mapping and firmware integration.** Use its
   installed `control.txt`, CFW module, `get_controls`, helpers and effective SDL
   database. Keep port-specific code focused on Minecraft behavior.
2. **Resolve a complete launch configuration.** Architecture, game ABI,
   dependency baseline, display session/backend, output geometry, audio, input
   consumer and storage must form one usable configuration. A 64-bit kernel or
   `/dev/dri/card0` alone cannot select it.
3. **Keep working rendering paths while standardizing semantic input.** Avoid
   forcing a renderer replacement to solve controller mapping. Prototype SDL
   input inside the EGLUT path, and evaluate aarch64 SDL3 for DRM/Wayland where
   needed. Select defaults only after matching-device comparisons.
4. **Store user overrides locally.** Effective mapping precedence should be a
   deliberate port-local user override, PortMaster's generated mapping, then a
   measured compatibility fallback. Never rewrite the firmware's database.
5. **Preserve data and ownership.** Use existing migrations and app-owned data
   roots. Keep saves, APKs, profiles, credentials, user mappings and settings
   through update and rollback. Use PortMaster finalization for its helpers;
   port cleanup handles only processes and resources created by the port.

## Implementation sequence

### 1. Establish the compatibility contract

- [ ] Capture a baseline from the existing project self-test, support bundle,
  controller diagnostic, fixtures and build manifests. Search maintained tools
  before adding another probe.
- [ ] Record CFW/build, PortMaster revision, SoC/CPU features, kernel, libc,
  dynamic interpreter, actual loaded SDL, GPU/EGL/GLES renderer, output mode and
  rotation, frontend/compositor owner, input capabilities and storage layout.
- [ ] Retain the complete multiline `SDL_GAMECONTROLLERCONFIG`, its hash, source
  and consuming library version. Read selected environment entries as NUL-separated
  records; do not collect an entire process environment.
- [ ] Define machine-readable capability and evidence records. Keep game-version
  compatibility distinct from device/firmware/input validation. Extend the
  existing registry/reporting rather than inventing a second status authority.
- [ ] Distinguish `available`, `probe passed`, and `gameplay validated` in reports.
  Document measured minimum CPU/libc/kernel/GLES/memory requirements per artifact
  and game build; leave unknown values explicitly unknown until measured.

Gate: one reproducible report identifies the exact selected configuration and
why alternatives were rejected, including before an APK has been installed.

### 2. Complete PortMaster launch and package integration

- [ ] Consolidate control-folder and runtime discovery used by entry, self-test,
  downloader and diagnostics. Preserve legitimate firmware stubs/redirects;
  reject genuinely ambiguous installations with an actionable message.
- [ ] Source the installed control and CFW module in the supported order, call
  `get_controls`, and carry its mapping unchanged to SDL consumers. Resolve the
  selected ABI early enough for relevant `PORT_32BIT` module setup, including a
  64-bit kernel over a 32-bit userland. Do not source a module twice to repair
  an incorrect first decision.
- [ ] Prefer `directory`, display helpers, `$ESUDO`, `$GPTOKEYB`/`$GPTOKEYB2`,
  `pm_platform_helper` and `pm_finish`. Audit traps and early-return paths so
  finalization is bounded and occurs once. Retain necessary watchdog/reporting
  behavior without competing cleanup of PortMaster-owned processes.
- [ ] Cover split installs, spaces/case, second cards and exFAT. Replace remaining
  unconditional symlinks with app-owned path redirection or PortMaster's binding
  helpers where available. Test error recovery without changing the user's HOME.
- [ ] Provide an official PortMaster-installable archive using its current
  builder/checks, alongside existing manual-install products if still needed.
  Feed both from the canonical staging code in `scripts/build_releases.py`.
- [ ] Verify runtime declarations against the pinned catalogue. It currently
  lists Westonpack 0.2 for aarch64/x86_64, not armhf. An armhf installation must
  not acquire an unusable Weston dependency. Resolve LOVE availability on a
  clean install instead of assuming a runtime already present from development.

Gate: clean PortMaster install and upgrade reach a usable launcher on both ABI
families, then exit/relaunch through the firmware frontend with saves preserved.

### 3. Unify controller semantics across all clients

- [ ] First prototype a host-SDL2 GameController input adapter for EGLUT without
  initializing a competing video backend. Verify that Crusty and the adapter
  use a compatible SDL instance, event ownership, focus and device lifecycle.
  Use semantic SDL3 gamepad input on the existing armhf path. Test SDL2-to-SDL3
  mapping compatibility explicitly, including axes, hats and GUID differences.
- [ ] Compare that approach with an aarch64 SDL3 client on a DRM reference.
  Choose by demonstrated input/rendering behavior and dependency cost. Preserve
  the current EGLUT path as a rollback until equivalent coverage exists.
- [ ] If an SDL adapter cannot work on a required legacy configuration, bridge
  only measured SDL raw events to that backend's evdev indices. A string copy,
  Linux joystick index table or assumed `BTN_*` ordering is insufficient. An
  unmeasured bridge must fall back to calibration, never a silently guessed map.
- [ ] Reuse the game-window semantic button/axis callbacks as the common
  application boundary. Handle per-controller IDs, connect/disconnect, focus
  loss, stuck-state clearing, hats, inverted/half axes, digital/analog triggers,
  dead zones and multiple controllers. Keep one owner per translated action.
- [ ] Replace `genmap.py`'s guessing as the normal fallback. Add a controller-only
  calibration flow based on positions (`face.south`, `face.east`, etc.), actual
  axes and ranges. Bootstrap unknown pads with an explicit press/release
  sequence that does not depend on a working confirm button. Allow cancellation
  and recovery from an incomplete mapping.
- [ ] Key reusable calibration to controller identity, effective mapping and
  consumer/library fingerprints, not `eventN` or GUID alone. Handle identical
  GUIDs with distinct names/layouts and preserve user remaps after upgrades.
- [ ] Update LOVE prompts and confirm/back settings to reflect the active
  application layout. Restrict old raw fallbacks to their measured profiles.
  Prevent duplicate native-plus-gptokeyb input. Use gptokeyb only for the managed
  exit chord or features that actually require translation.

Gate: an unfamiliar correctly mapped PortMaster controller operates the launcher
and game on both ABI paths without adding its device model to source code.

### 4. Provide complete zero-, one- and two-stick controls

Proposed defaults below require playtesting. Keep an accessible Controls screen
with profile selection, calibration, sensitivity/dead-zone adjustment, remapping
and an on-screen action guide. Infer stick count from usable mapped controls,
using PortMaster's `ANALOGSTICKS` as a hint rather than sole proof.

| Layout | Movement | Camera | Remaining actions |
| --- | --- | --- | --- |
| Two sticks | Left stick | Right stick | Native gamepad actions; remap controls missing on the physical pad |
| One stick | Available stick by default | D-pad, with adjustable digital look speed | Preserve D-pad menu/hotbar functions in the appropriate context/layer |
| Zero sticks | D-pad | Hold a configurable shoulder modifier plus D-pad | Face buttons and shoulder/action layers cover gameplay and menus |

- [ ] Ensure every profile can move, look, jump, sneak, sprint, mine, place/use,
  open inventory, craft, move/split stacks, change hotbar slot, drop an item,
  pause, enter text and exit. Include devices without L3/R3 or L2/R2; an absent
  control cannot be the only route to a required action.
- [ ] Verify reliable gameplay/menu context before automatic D-pad conversion.
  If the supported game build exposes no trustworthy context signal, provide a
  visible explicit mode switch and validate it. Do not infer context from time
  delays or eat inventory navigation when converting D-pad presses into sticks.
- [ ] Specify chord precedence and release behavior. Preserve simultaneous
  movement plus mining/jumping where hardware permits it; clear synthetic axes
  on modifier release, pause, focus loss, disconnect and profile changes.
  Keep PortMaster's configured exit chord available and free of action conflicts.
- [ ] Add controller-only text entry for world names, server addresses and chat
  through the game's supported input callbacks. Reuse a compatible existing
  keyboard path where possible; any overlay must work on the selected renderer.
  It must not require touch, a USB keyboard, the downloader browser or ImGui
  initialization on the currently incompatible EGLUT path.
- [ ] Relax `analog_2` metadata only after complete no-/one-stick acceptance,
  and express any remaining real requirements with supported metadata fields.

Gate: each layout completes a short survival/crafting session and text entry
without external input, with working menus, mode feedback and safe exit.

### 5. Close graphics, ABI, audio and memory gaps

- [ ] Make backend selection consume the resolved configuration: a reachable
  Wayland session, supported direct Mali/fbdev, available DRM/KMS ownership,
  or an actual X11 session. Never fall through to an absent X server.
- [ ] Add the aarch64 DRM path proven in step 3, using host or official-runtime
  dependencies. Test Mesa/Panfrost/Panthor, legacy libmali, PowerVR and Adreno
  configurations independently. Do not apply Mali-specific flags to other GPUs.
- [ ] Supplement discovery with a bounded, APK-free window/context/present probe
  under the normal frontend handoff and selected ABI. `dlopen`, an EGL filename
  or an advertised GLES version alone is not a rendered-frame test. Keep a
  read-only inventory mode for contexts where taking the display is inappropriate.
- [ ] Select the active output and logical dimensions, not merely the first DRM
  connector. Test square, wide and rotated panels, high DPI and external displays;
  adapt launcher/UI scale without overwriting the user's game settings.
- [ ] Use one ABI/dependency verdict in self-test and launch. Verify PT_INTERP,
  CPU features, GLIBC/GLIBCXX/CXXABI requirements and actual executable loading
  in the same runtime environment. Keep system libraries and GPU drivers outside
  the port; verify SDL3 provisioning separately from the firmware's patched SDL2.
- [ ] Wire the existing Buster armhf recipe into the intended build/release path
  and check symbol ceilings automatically. Select an aarch64 baseline from
  measured supported hosts. Use host tooling for ELF analysis; do not require
  `readelf` to be installed on handhelds.
- [ ] Reuse shared audio triage for all paths and test ALSA, Pulse and PipeWire
  sessions, partial/unreachable servers, device loss and repeated launches.
- [ ] Reuse memory-aware presets, measuring free/headroom and world-load peak
  usage on low-memory hardware. Preserve manual overrides. A lower-resolution
  mode or legacy build may broaden coverage; software rendering is experimental
  until measured and must never silently replace a working GPU path.

Gate: the selected client presents frames, loads a world, produces correct audio
and stays within memory on each supported configuration. Failures identify the
failed requirement and restore the frontend.

### 6. Make diagnostics prove the relevant layer

- [ ] Extend existing self-test and controller test rather than adding another
  support entry point. Report raw discovery, semantic mapping and action-level
  results separately, including mapping source, SDL version/hash and selected
  zero-/one-/two-stick profile. A raw event is not a successful game action.
- [ ] Audit existing self-test assumptions: loader presence is currently called
  usable, display dependencies may be excused as Weston-provided, and the
  dependency command selects `libs.aarch64` even when checking armhf. Share the
  launch environment and report untested rendering/input honestly.
- [ ] Retain bounded stage/watchdog reports. Put high-frequency input/frame
  traces on verified tmpfs, then export a bounded redacted summary. Preserve
  versions and hashes while excluding account tokens, private addresses, worlds
  and proprietary game content from public evidence.
- [ ] Update issue templates to request the capability report and input consumer
  identity. Label cases needing physical testing; do not send outreach as part
  of implementing this plan.

Gate: a report distinguishes install/loader, window/GPU, mapping, game action,
audio and frontend-restoration failures without exposing private data.

## Validation matrix and release gates

Choose devices to exercise independent paths, then test additional models when
they introduce a new controller, ABI, GPU driver, display or firmware behavior.
This avoids pretending that one test per marketing name proves every combination.

| Priority | Required test configuration | Purpose |
| --- | --- | --- |
| P0 | RG34XX-SP H700 on Knulli and muOS | Preserve recorded single-screen behavior; zero-stick controls and direct Mali |
| P0 | Physical RK3326/R36S-class unit on dArkOS and AmberELEC, with actual userland recorded | Close the unverified armhf/older-libc/KMSDRM path; test genuine firmware differences |
| P0 | RK3566-class single-screen unit on ROCKNIX | Wayland and Mesa/native controls independent of the RGDS companion |
| P1 | Available one-stick PortMaster unit | Full profile without assuming a right stick or stick clicks |
| P1 | A133P/PowerVR PortMaster unit | Non-Mali driver and framebuffer/display integration |
| P1 | Snapdragon/Adreno device on a supported Linux PortMaster firmware | Non-Mali Wayland rendering; do not treat Android itself as this Linux target |
| P1 | SpruceOS/Miyoo Flip and other unofficial PortMaster integrations | Integration-specific paths, mapping and frontend ownership; initially experimental |
| Regression | RGDS/ROCKNIX, standard primary-display path and separate RGDS edition | Decouple basic gameplay from companion support; preserve companion behavior |
| Expansion | Batocera, ArkOS variants and other declared firmware/device families | Capture installed contracts; promote only configurations that pass acceptance |

Cover 640x480, the existing 720x480 reference, 720x720, 1280x720, 1024x768,
and a rotated output. Test 320x240 as an explicit usability experiment. Use real
outputs for a display-support claim; resized screenshots are insufficient.
Include GPIO pads, USB/Bluetooth pads, shared GUIDs, hat/button D-pads, digital
triggers, unusual axes and a controller removed while controls are held.

For every promoted configuration:

1. Install the actual release archive through PortMaster from the firmware
   frontend, preserving existing user data; record installed hashes.
2. Navigate setup, install a legally supplied matching APK set, choose a version,
   launch, observe a first frame, load/create a world and perform profile actions.
3. Verify readable launcher/game UI, text entry, music/effects, save/reload,
   pause/resume, configured exit chord, clean return and immediate relaunch.
4. Test controller reconnect, held-control removal and focus/mode transitions.
5. Run a 30-minute gameplay session including chunk generation, inventory and
   save/exit; retain memory/frame-time evidence. Compare performance against the
   old package on the same device, game, world, settings and thermal conditions.
   Set device-tier targets from that baseline before accepting a performance claim.
6. Test Wi-Fi up/down and LAN separately on ABI/game builds that support it.
   Record the existing offline safeguard explicitly where applicable; never
   disable it just to make the controls test look complete.
7. Exercise missing/mismatched APKs, missing runtime, unusable graphics, full
   storage, early client failure and interrupted startup. Each must recover.
8. Upgrade and roll back code using the packaged path; verify unchanged saves,
   installed game versions, user settings/calibration and edition selection.

Use existing host suites for platform, ABI, audio, failsafes, watchdog, migration,
early-exit, docs and release behavior. Add behavioral input tests for held-state
cleanup, conflicting mappings/chords and unsupported axes, plus resolver fixtures
for the new capability families. Mark constructed fixtures as constructed.
Run `tests/run_all.sh` and the pinned upstream package checks before release;
host success does not substitute for the physical steps above.

## Delivery order and completion

| Milestone | Deliverable | Depends on |
| --- | --- | --- |
| A | Baseline reports, explicit requirements, official clean-install route | Step 1 and launch/package discovery in step 2 |
| B | EGLUT semantic-input and aarch64 DRM prototypes, documented backend decision | A; representative physical input and DRM targets |
| C | Unified controls, calibration, complete control profiles and text entry | B, plus verified game input/menu context |
| D | Remaining graphics/ABI/audio/storage work and shared diagnostics | A/B; feed discoveries back into C |
| E | Compatibility prerelease, fresh-install/upgrade/rollback evidence | C/D, host and official package checks |
| F | Supported configuration list, controls guide and stable release | Physical acceptance of every configuration promoted to supported |

The first implementation slice should be A plus the two B prototypes. They
resolve the largest design uncertainties before committing to a renderer or
mapping migration. Keep changes reviewable by subsystem; do not combine the
compatibility update with new game-version patches or companion features.

Completion means complete controller operation for all three layouts, automatic
selection on eligible configurations, specific failure messages elsewhere, and
published evidence for the claimed matrix. Untested configurations remain best
effort/experimental with named missing gates. Device access determines validation
time, so a fixed universal-support release date would be premature.

## Sources and reproducibility

The linked skill was applied for planning; it was read remotely, not installed
globally. Sources were inspected on 2026-10-29. Recheck upstream before implementing
because firmware helpers, schemas and runtime catalogues evolve.

- [Handheld Development skill](https://github.com/Producdevity/sbc-handheld-development-skill/blob/a1e090e3570685384ecb9f7d4ff36427e747911e/SKILL.md)
  and its [PortMaster](https://github.com/Producdevity/sbc-handheld-development-skill/blob/a1e090e3570685384ecb9f7d4ff36427e747911e/references/portmaster.md),
  [input](https://github.com/Producdevity/sbc-handheld-development-skill/blob/a1e090e3570685384ecb9f7d4ff36427e747911e/references/input-automation.md),
  [verification](https://github.com/Producdevity/sbc-handheld-development-skill/blob/a1e090e3570685384ecb9f7d4ff36427e747911e/references/verification.md)
  and [debugging](https://github.com/Producdevity/sbc-handheld-development-skill/blob/a1e090e3570685384ecb9f7d4ff36427e747911e/references/debugging.md) references.
- [PortMaster installed-control reference](https://github.com/PortsMaster/PortMaster-GUI/blob/4f37f355c51fce17ee43c4bf89ad2a90fcab42dc/PortMaster/control.txt)
  and [shared helpers](https://github.com/PortsMaster/PortMaster-GUI/blob/4f37f355c51fce17ee43c4bf89ad2a90fcab42dc/PortMaster/funcs.txt).
- [PortMaster submission requirements](https://github.com/PortsMaster/PortMaster-New/blob/fa6c97ff329be700ef246d86dad17fd9715a8270/AGENTS.md),
  [runtime catalogue](https://github.com/PortsMaster/PortMaster-New/blob/fa6c97ff329be700ef246d86dad17fd9715a8270/runtimes/runtimes.json)
  and [official build tools](https://github.com/PortsMaster/PortMaster-New/tree/fa6c97ff329be700ef246d86dad17fd9715a8270/tools).
- Current [porting](https://portmaster.games/porting.html),
  [packaging](https://portmaster.games/packaging.html) and
  [gptokeyb](https://portmaster.games/gptokeyb-documentation.html) documentation.
- Local implementation: `portmaster/minecraftbedrock/Minecraft Bedrock.sh`,
  payload `run_bedrock.sh`, `run_bedrock32.sh`, `controls/README.md`, `genmap.py`,
  `controller_diag.py`, `selftest.sh`, `menu/main.lua`, `lib/`, and
  `compat/compatibility.json`; build/source definitions under `build/clients/`,
  `source_release/` and `scripts/build_releases.py`.
