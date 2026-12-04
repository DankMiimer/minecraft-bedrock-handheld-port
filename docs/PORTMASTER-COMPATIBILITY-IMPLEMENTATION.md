# Compatibility update implementation

Updated 2026-10-30. Branch: `codex/portmaster-arm-compatibility`.
Work is in progress against [the compatibility plan](PORTMASTER-COMPATIBILITY-UPDATE-PLAN.md).

## Implemented so far

- One SDL mapping resolver preserves complete multiline PortMaster mappings,
  places measured fallbacks before firmware mappings and user overrides, and
  keeps the incompatible legacy evdev database separate. The old generic GPIO
  fallback is restricted to its measured firmware/controller identity.
- An SDL2 semantic input adapter integrates with EGLUT without requesting
  SDL video or removing events from Crusty's queue. It handles multiple pads,
  focus neutralization, disconnect/reconnect and axis normalization. Existing
  legacy input is an explicit rollback. SDL2 semantic input is the standard
  EGLUT default after successful frontend trials on RGDS and RG34XX-SP.
- An aarch64 SDL3 prototype builds from the same pinned source. Its experimental
  launch reuses the native SDL launch path instead of stacking another compositor.
- Graphics selection no longer guesses X11 on a DRM-only device. Platform loader
  discovery no longer trusts the kernel architecture as proof of a userland ABI.
- armhf runs with an app-owned HOME and the existing XDG profile root, preserving
  the user's home directory. Host libraries take priority over old bundled core
  fallbacks. Background watchdogs no longer retain the instance-lock descriptor;
  native launch shutdown cleans up its owned child/watcher processes.
- ELF build manifests record the actual interpreter, dependencies, symbol-version
  ceilings, source hashes and limits still requiring measurement. Release staging
  rejects mismatching manifests and removes stale provenance.
- The legacy armhf Buster recipe is selected in build tooling and CI. Its two
  OpenSSL 1.1 dependencies are exported separately with their license because
  the physical Aurknix host provides OpenSSL 3, not their required SONAMEs.
  A pinned Wayland 1.18 SDK fixes Buster's silently disabled SDL3 Wayland driver;
  the build now checks SDL's compiled driver configuration. The SDK's graphics
  and Wayland libraries are not bundled. This repaired Buster artifact still
  requires a device trial; R36S's successful trial currently uses Bookworm armhf.
- Capability/controller reports preserve the real consumer's multiline mapping,
  selected environment fields and loaded library hashes. Raw controls remain
  attributed to their individual device. Self-test distinguishes inventory from
  rendering/gameplay evidence and no longer excuses armhf display dependencies
  as supplied by an aarch64 Weston runtime.
- The standard edition can run on RGDS without the experimental companion.
- The original, fingerprinted 1.21.51.01 ARM64 build is recommended with the
  existing Handheld UI pack. The live RG34XX-SP reference matched the repository
  UI scripts and pack. ARMHF retains the 1.16.221.01 recommendation.
- Failsafe history includes client build identities so a repaired client does
  not inherit a failed prototype's permanent fallback. Prior history is retained.
- Opt-in renderer frame measurements are bounded, written to verified tmpfs,
  and summarized after exit. These measure renderer cadence, not display scanout.
- `scripts/build_portmaster_package.py` feeds canonical standard staging into
  pinned PortMaster-New `--do-check` and `--quick-build`. A local candidate passed
  both; this proves archive structure, not clean device installation. Metadata
  no longer requests a Weston runtime on ARMHF: the EGLUT launch path obtains
  the checksum-verified aarch64 runtime only when needed. LOVE 11.5 is supplied
  inside PortMaster itself, not the separate runtime catalogue; a pure ARMHF
  firmware still needs an available compatible LOVE runtime or explicit autoplay.
- Self-test asks the matching ABI's dynamic loader to list dependencies, checking
  its exit status. A 64-bit `ldd` rejecting ARMHF is no longer treated as success.
- PortMaster sees `PORT_32BIT=Y` before its first source on a 32-bit native
  userland even with an aarch64 kernel. A real-launcher host test covers this
  ordering. The launcher no longer guesses unknown raw-pad button indices;
  its raw fallback is restricted to the measured KNULLI/RG34XX-SP controller.

## Built artifacts and checks

All three experimental clients built successfully: aarch64 EGLUT with the SDL2
input option, aarch64 SDL3, and Buster armhf SDL3. Local outputs and manifests
are in `build/compatibility/artifacts/`; they are not a published release.

The 2026-10-30 bounded-metrics rebuilds are:

| Artifact | SHA-256 | Current device evidence |
| --- | --- | --- |
| aarch64 EGLUT | `35b616d01a5522de8563511b6769094666eaac219a5f9eedab007e2d401e9b8e` | Installed on RGDS; frontend reached Minecraft on this rebuild; timing capture pending |
| Buster armhf SDL3 with Wayland | `005ad58abbbf1aff97bd60d07653b636af6fc2f1f1a8072e731e5bed93214808` | Matching loader resolves on R36S; installed for next launch; gameplay pending |

R36S's previous successful Bookworm client is retained in its trial as
`bin32/mcpelauncher-client.bookworm-tested` (SHA-256
`4da1f6e6cdc84ee311f3a7cb5502b4ee2093497c1241878e6fb2071925308547`).
The reset trial is confirmed at rung 0, VSync off, with an explicit 30 FPS
comparison cap. This overrides the historical ARMHF auto cap of 10 for this
trial only; no speed improvement is established until measured/reported.

CI verifies manifests against `readelf` and rejects ABI ceiling drift: GLIBC
2.34 / GLIBCXX 3.4.30 / CXXABI 1.3.13 for aarch64, and GLIBC 2.28 / GLIBCXX
3.4.25 / CXXABI 1.3.11 for the old-libc ARMHF product. These are build ceilings,
not a claim about minimum firmware/kernel/GPU/memory requirements.

The existing host suite passed at the start of implementation. Focused tests
for mapping precedence, graphics policy, semantic input lifecycle, native launch
ABI/storage/shutdown, platform fixtures, self-test, CFW contracts, capability
reports and release assembly have passed as changes landed. A final complete
suite and package review remain required after implementation finishes.

The full host suite passed with the new input, launch, failsafe and frame-trace
work. Subsequent focused checks cover the loader/bootstrap and documentation
changes; shellcheck (error level) passes across the configured CI shell scope,
and Lua syntax validation passes. The official archive passes the content safety
check and two independently staged builds compare byte-for-byte after ZIP
timestamp/permission normalization. Clean install/upgrade and all physical
acceptance gates remain separate.

## Current physical evidence

| Target | Evidence | Remaining checks |
| --- | --- | --- |
| RGDS, ROCKNIX 20261001, standard EGLUT candidate | User confirms launcher, corrected Handheld UI size, game, controls, sound, return to Ports and immediate relaunch | SDL3 comparison worked but felt more stuttery; retain EGLUT as default. Camera panning was already uneven in the original port. Matched performance capture, text entry and soak remain pending |
| R36S low-memory clone, ROCKNIX-based Aurknix 20260622, 490980 kB total RAM | Bookworm armhf SDL3 reaches launcher and game; user confirms movement/look and sound. Low FPS throughout menus/game, without stutters | Old failed client left rung 1 active (VSync on; options tuning off). Per-build failure-history fix installed for next launch. CPU/GPU already at performance governors. Verify speed, repaired Buster client, clean return/relaunch, text entry and memory headroom |
| RG34XX-SP, KNULLI/Batocera 42, standard EGLUT candidate | Isolated frontend trial of original 1.21.51.01 ARM64 plus Handheld UI; user reports UI, D-pad/look and sound seem good | Full survival/crafting/text-entry coverage, repeated lifecycle and soak remain pending |

The running RGDS candidate's input adapter resolved the actual Crusty SDL
library, `/tmp/CRUSTY_LIBSDL64.so`, and consumed the frontend-generated mapping.
Its effective mapping differs from the static PortMaster database, confirming
why testing the inherited environment matters.

## Trial isolation and continuation

All three devices received `Minecraft Bedrock Compatibility.sh` and the
standard-only payload `minecraftbedrock-compat`. They use a separate
`minecraftbedrock-compat-data/profiles/compat-test` profile. Existing game versions
are bind-mounted read-only for the lifetime of the trial; original port code,
profiles, worlds and account state were not used as writable test data.

The experimental RGDS companion has not been launched or deployed. Do not
replace it or treat its historical results as this standard edition's evidence.

Trial artifacts and private diagnostic evidence live under `build/compatibility/`.
The original trial tar predates subsequent fixes; regenerate from current source
before distributing an archive. On-device trial files have received atomic,
scoped updates. Do not assume a stale archive matches those files.

When continuing after a host restart, read this note, check the worktree and
installed hashes, and check foreground ownership before launching or replacing
anything. Device connection details are supplied by the user in the chat; do
not save credentials in repository files.

## Next work

1. Resolve low-memory performance with measured frame timing and verify the
   repaired old-libc armhf build on R36S. Retain the successful modern build.
2. Keep aarch64 SDL3 experimental after the RGDS comparison. Collect matched
   standard-backend timing before attributing the existing camera issue.
3. Complete controller calibration, zero-/one-stick action profiles and text
   entry before changing `analog_2` metadata. These are not implemented yet.
4. Finish consolidated runtime/install discovery, clean PortMaster install and
   upgrade trials, declared dependency floors and expanded firmware/display fixtures.
5. Rebuild final artifacts from their final recipes, run all required checks,
   perform the applicable physical matrix and publish only the support claims
   that passed. No universal compatibility claim is established by this work.
