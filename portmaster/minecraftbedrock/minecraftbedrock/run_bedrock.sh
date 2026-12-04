#!/bin/bash
# Configure and run the EGLUT mcpelauncher client through the Weston/crusty
# stack. Derived from the RG34XX-SP production `_device_run_eglut.sh`.
GAMEDIR="${GAMEDIR:?run via 'Minecraft Bedrock.sh'}"
cd "$GAMEDIR" || exit 1
# shellcheck disable=SC1091
source "$GAMEDIR/lib/performance.sh" || {
  echo "Missing performance profile helpers."
  exit 1
}
source "$GAMEDIR/lib/abi.sh" || {
  echo "Missing architecture policy helpers."
  exit 1
}
# shellcheck disable=SC1091
source "$GAMEDIR/lib/common.sh" || {
  echo "Missing common runtime helpers."
  exit 1
}
# shellcheck disable=SC1091
source "$GAMEDIR/lib/audio.sh" || {
  echo "Missing audio backend helpers."
  exit 1
}
source "$GAMEDIR/lib/graphics.sh" || exit 1
source "$GAMEDIR/lib/controls.sh" || exit 1
source "$GAMEDIR/lib/frame_metrics.sh" || exit 1

BIN64="$GAMEDIR/bin/mcpelauncher-client"
BIN32="$GAMEDIR/bin32/mcpelauncher-client"
# Repair only the two shipped clients when an older/DOS-origin unzip lost
# their executable bits.  Release archives also carry correct UNIX modes.
for MCPE_CLIENT_BIN in "$BIN64" "$BIN32"; do
  if [ -f "$MCPE_CLIENT_BIN" ] && [ ! -x "$MCPE_CLIENT_BIN" ]; then
    chmod u+x "$MCPE_CLIENT_BIN" 2>/dev/null || true
  fi
done
unset MCPE_CLIENT_BIN
export BIN_OVERRIDE="$BIN64"
export EXTRA_LIB="$GAMEDIR/libs.aarch64"
export MCVER_OVERRIDE="${MCVER_OVERRIDE:?no version selected}"
export MCPE_DATA_ROOT_OVERRIDE="${MCPE_DATA_ROOT_OVERRIDE:-$GAMEDIR/profiles/default}"

# --- Architecture (ABI) selection ---------------------------------------------
# The port ships two clients: bin/ (aarch64 EGLUT via Weston/crusty — Knulli
# H700, muOS, ROCKNIX) and bin32/ (armhf SDL3 direct-kmsdrm from the R36S
# port — RK3326-class devices with a real /dev/dri and armhf multilib). A
# version dir can carry either or both ABIs; pick per what is installed and
# what the device can run. The 64-bit client needs ~200 MB more RAM, so
# low-memory devices (R36S 512 MB) default to 32-bit when both are available.
V_HAS64=0 V_HAS32=0
[ -f "$GAMEDIR/versions/$MCVER_OVERRIDE/lib/arm64-v8a/libminecraftpe.so" ] && V_HAS64=1
[ -f "$GAMEDIR/versions/$MCVER_OVERRIDE/lib/armeabi-v7a/libminecraftpe.so" ] && V_HAS32=1
ARM64_USABLE=0
if [ -x "$BIN64" ] && mcpe_loader_present arm64 &&
   mcpe_client_display_available arm64 "${MCPE_GRAPHICS_BACKEND_RESOLVED:-none}"; then
  ARM64_USABLE=1
fi
ARMHF_USABLE=0
if [ -x "$BIN32" ] && mcpe_loader_present armhf &&
   mcpe_client_display_available armhf "${MCPE_GRAPHICS_BACKEND_RESOLVED:-none}"; then
  ARMHF_USABLE=1
fi
MEM_KB="$(mcpe_meminfo_kb || echo 0)"
ABI="${MCPE_ABI_OVERRIDE:-}"
case "$ABI" in
  "") ;;
  armhf|arm32|armv7|armeabi-v7a|32) ABI=armhf ;;
  arm64|aarch64|arm64-v8a|64) ABI=arm64 ;;
  *)
    echo "ERROR: unknown MCPE_ABI_OVERRIDE '$ABI' (use armhf or arm64)."
    exit 1
    ;;
esac
if [ -z "$ABI" ]; then
  ABI="$(mcpe_choose_default_abi \
    "$V_HAS64" "$V_HAS32" "$ARM64_USABLE" "$ARMHF_USABLE" \
    "${MCPE_HOST_PROFILE:-generic}" \
    "${MCPE_GRAPHICS_BACKEND_RESOLVED:-unknown}" \
    "${MCPE_HOST_ARCH:-$(uname -m 2>/dev/null || echo unknown)}" "$MEM_KB")"
fi
if [ "$ABI" = arm64 ] && [ "$V_HAS64" = 0 ]; then
  echo "ERROR: version $MCVER_OVERRIDE has no 64-bit (arm64-v8a) libraries."
  [ "$V_HAS32" = 1 ] && echo "Install an arm64 APK or launch with MCPE_ABI_OVERRIDE=armhf on an armhf-capable R36S/RK3326 setup."
  exit 1
fi
if [ "$ABI" = armhf ] && [ "$V_HAS32" = 0 ]; then
  echo "ERROR: version $MCVER_OVERRIDE has no 32-bit (armeabi-v7a) libraries."
  [ "$V_HAS64" = 1 ] && echo "Install an armeabi-v7a APK or launch with MCPE_ABI_OVERRIDE=arm64 on an aarch64 setup."
  exit 1
fi
if [ "$ABI" = armhf ] && [ "$ARMHF_USABLE" = 0 ]; then
  if [ -z "${MCPE_ABI_OVERRIDE:-}" ] && [ "$V_HAS64" = 1 ] && [ "$ARM64_USABLE" = 1 ]; then
    echo "32-bit path unavailable on this device (needs /dev/dri + armhf multilib); using 64-bit"
    ABI=arm64
  else
    echo "ERROR: version $MCVER_OVERRIDE is 32-bit only, but this device cannot run"
    echo "the 32-bit client (needs a real /dev/dri and armhf multilib, e.g."
    echo "R36S/RK3326 dArkOS, Aurknix, DarkOS RE, or ArkOS-for-clone builds)."
    exit 1
  fi
fi
if [ "$ABI" = arm64 ] && [ "$ARM64_USABLE" = 0 ]; then
  if [ -z "${MCPE_ABI_OVERRIDE:-}" ] && [ "$V_HAS32" = 1 ] && [ "$ARMHF_USABLE" = 1 ]; then
    echo "64-bit path unavailable on this device; using 32-bit"
    ABI=armhf
  else
    echo "ERROR: version $MCVER_OVERRIDE needs the 64-bit client, but this device"
    echo "cannot run it (needs aarch64 userspace/loader). Install an armeabi-v7a"
    echo "APK for R36S/RK3326-class 32-bit systems."
    exit 1
  fi
fi
echo "ABI: $ABI (version has: 64=$V_HAS64 32=$V_HAS32, usable: 64=$ARM64_USABLE 32=$ARMHF_USABLE, mem=${MEM_KB}kB)"
mcpe_stage abi
mcpe_report_set abi "$ABI (installed: 64=$V_HAS64 32=$V_HAS32; usable: 64=$ARM64_USABLE 32=$ARMHF_USABLE; override=${MCPE_ABI_OVERRIDE:-none})"
# Reconcile our optional UI pack before either ABI starts. Other versions must
# not inherit its JSON overrides through the shared game profile.
if [ -f "$GAMEDIR/handheld_ui.py" ]; then
  # The menu's Handheld UI toggle arrives as a request, not a command: the
  # manager still applies the version/ABI/library gate, so switching to a build
  # the pack was never measured against turns it off instead of failing here.
  # Read the toggle from settings.cfg here rather than trusting the environment
  # exported earlier in the launch. The menu rewrites that file as it starts the
  # game and it is the authoritative record, but on the menu path the launch has
  # been observed running with the previous value: the environment said
  # handheld_ui=0 while the file already said 1, and ui_zoom lagged the same way.
  # This stage runs after the menu has exited, so the file cannot be stale here.
  # The environment is still the fallback, for MCPE_MENU=0 and developer runs
  # where no saved setting exists.
  HANDHELD_UI_WANTED="${MCPE_HANDHELD_UI:-}"
  HANDHELD_UI_SAVED="$(sed -n 's/^handheld_ui=\([01]\)$/\1/p' \
    "$GAMEDIR/config/settings.cfg" 2>/dev/null | tail -1)"
  [ -n "$HANDHELD_UI_SAVED" ] && HANDHELD_UI_WANTED="$HANDHELD_UI_SAVED"
  HANDHELD_UI_REQUEST=()
  case "$HANDHELD_UI_WANTED" in
    1) HANDHELD_UI_REQUEST=(--request on) ;;
    0) HANDHELD_UI_REQUEST=(--request off) ;;
  esac
  python3 "$GAMEDIR/handheld_ui.py" sync \
    --profile "$MCPE_DATA_ROOT_OVERRIDE" --version "$MCVER_OVERRIDE" \
    --abi "$ABI" "${HANDHELD_UI_REQUEST[@]}" \
    --surface-scale "${MCPE_UI_LAYOUT_SCALE:-}" \
    --library-sha256 "${MCPE_GAME_LIBRARY_SHA256:-}" || exit 1
fi
# Device memory. Resolved before the ABI presets so the measured tier is what
# their ${VAR:-default} expansions see, and exported so the client can answer
# Android's memory questions with this device's real budget instead of with
# physical RAM.
mcpe_apply_memory_profile "$ABI"
echo "Memory: ${MCPE_HOST_MEMORY_MB} MB total, tier ${MCPE_MEMORY_TIER}, game budget ${MCPE_GAME_MEMORY_BUDGET_MB:-unset} MB"
mcpe_report_set memory_tier "${MCPE_MEMORY_TIER} (${MCPE_HOST_MEMORY_MB} MB total; game budget ${MCPE_GAME_MEMORY_BUDGET_MB:-unset} MB)"
# Whether the cap below came from the player or from the preset, recorded
# before the preset's ${VAR:-default} expansion erases the difference.
FPS_CAP_SOURCE=preset
[ -n "${MCPE_MAX_FPS:-}" ] && FPS_CAP_SOURCE=player
if [ "$ABI" = armhf ]; then
  mcpe_apply_r36s_defaults "$ABI"
  echo "R36S performance preset: ${MCPE_MAX_FPS} fps, render request ${MCPE_RENDER_DISTANCE} blocks, VSync ${MCPE_VSYNC}"
  export PORT_32BIT=Y
else
  # The frame cap is version-keyed, so the preset needs the marketing version
  # rather than the directory name. An unreadable one is not fatal: the preset
  # falls back to the cap for newer builds, which is the conservative choice.
  MCVER_NAME="$(mcpe_version_name "$MCVER_OVERRIDE" || true)"
  mcpe_apply_arm64_defaults "$ABI" "$MCVER_NAME"
  echo "Arm64 handheld preset: ${MCPE_MAX_FPS} fps (version ${MCVER_NAME:-unknown}), render distance ${MCPE_RENDER_DISTANCE} blocks, VSync ${MCPE_VSYNC}, Ore UI density ${MCPE_UI_DENSITY_SCALE}"
  mcpe_report_set fps_cap "${MCPE_MAX_FPS} (version ${MCVER_NAME:-unknown}; chosen by ${FPS_CAP_SOURCE})"
fi
mcpe_frame_metrics_begin
trap mcpe_frame_metrics_finish EXIT
if command -v pm_platform_helper >/dev/null 2>&1; then
  if [ "$ABI" = armhf ]; then
    pm_platform_helper "$BIN32" || true
  else
    pm_platform_helper "$BIN64" || true
  fi
fi
if [ "$ABI" = armhf ]; then
  exec bash "$GAMEDIR/run_bedrock32.sh"
fi
if [ "${MCPE_WINDOW_BACKEND:-eglut}" = sdl3 ]; then
  [ -x "$GAMEDIR/bin-sdl3/mcpelauncher-client" ] || {
    echo "ERROR: the experimental aarch64 SDL3 client is not installed."
    exit 1
  }
  export MCPE_SDL_CLIENT_ABI=arm64
  export MCPE_SDL_VIDEODRIVER="$(mcpe_video_driver "${MCPE_GRAPHICS_BACKEND_RESOLVED:-none}")" || exit 1
  exec bash "$GAMEDIR/run_bedrock32.sh"
fi

# The 32-bit Sway path can keep the launcher's fullscreen handoff surface up
# until Minecraft maps. Other display stacks must release it before taking
# over their own compositor/framebuffer.
if [ -n "${MCPE_MENU_HANDOFF_PID:-}" ]; then
  kill "$MCPE_MENU_HANDOFF_PID" 2>/dev/null || true
  unset MCPE_MENU_HANDOFF_PID
fi

# --- Weston runtime (weston_pkg_0.2) — 64-bit EGLUT path only -----------------
export GAMEWINDOW_INPUT_BACKEND="${GAMEWINDOW_INPUT_BACKEND:-sdl2}"
# Resolved here (not in the entry script) so a 32-bit-only install never needs
# it. weston_launch.sh requires WESTON_SQUASH.
if [ -z "${WESTON_SQUASH:-}" ]; then
  WESTON_SQUASH="$(bash "$GAMEDIR/ensure_runtime.sh" weston_pkg_0.2.aarch64)" || {
    echo "Could not obtain a checksum-verified Weston runtime."
    echo "Run create_support_bundle.sh and include the resulting archive in a report."
    exit 1
  }
  export WESTON_SQUASH
fi
mcpe_stage runtime
mcpe_report_set weston_runtime "$WESTON_SQUASH"

# Backing SDL video driver for crusty, per display stack:
#  - sway compositor (ROCKNIX): crusty nests under sway -> wayland
#  - Allwinner fbdev+/dev/disp (Knulli H700): the blob's fbdev driver -> mali
#  - real DRM without a compositor: kmsdrm; X11 requires an actual X session
SDL_DRIVER_OVERRIDE="$(mcpe_video_driver "${MCPE_GRAPHICS_BACKEND_RESOLVED:-none}" "${SDL_DRIVER_OVERRIDE:-}")" || {
  echo "ERROR: no supported graphics path was discovered. Run Self test and create a support bundle."
  exit 1
}
export SDL_DRIVER_OVERRIDE
mcpe_prepare_controls || { echo "ERROR: cannot prepare controller mappings."; exit 1; }

# The Westonpack Crusty EGL shim requires an explicit context hand-off on
# libmali/no-DRM devices. A versioned preload module records the SDL handles
# through exported calls; neither the client nor module reads private offsets.
export GAMEWINDOW_EGLUT_CRUSTY_CONTEXT="${GAMEWINDOW_EGLUT_CRUSTY_CONTEXT:-1}"
# Crusty's direct Mali window has no real X11 FocusIn event; force focus so
# linux-gamepad polls the pad.
export GAMEWINDOW_EGLUT_FORCE_FOCUS="${GAMEWINDOW_EGLUT_FORCE_FOCUS:-1}"

export MCPE_DISABLE_AUTO_COMPACTION="${MCPE_DISABLE_AUTO_COMPACTION:-0}"

# Record the real core count for diagnostics only. Bedrock and the kernel keep
# control of worker-pool sizing and scheduling; restricting chunk/mesh work to
# two H700 cores made block-face rebuilds and new chunks arrive late.
# BusyBox systems (ROCKNIX) have no nproc.
NCORES="$(nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || echo 0)"

chmod +x "$BIN_OVERRIDE" 2>/dev/null

# Audio: the launcher's own pulseaudio backend is the default and works on
# Knulli and ROCKNIX (pipewire-pulse). Optionally, a HOST (glibc aarch64)
# FMOD Engine library obtained from fmod.com can be dropped at
# $GAMEDIR/fmod/libfmod.so.12.0 — the launcher then uses real FMOD (looked
# up via $XDG_DATA_HOME/mcpelauncher/lib/native/<abi>/). The game's own
# Android libfmod.so does NOT work here (bionic, not glibc).
FMOD_HOST="$GAMEDIR/fmod/libfmod.so.12.0"
FMOD_DST="$MCPE_DATA_ROOT_OVERRIDE/mcpelauncher/lib/native/arm64-v8a/libfmod.so.12.0"
if [ -f "$FMOD_HOST" ]; then
  mkdir -p "$(dirname "$FMOD_DST")" 2>/dev/null
  cp -f "$FMOD_HOST" "$FMOD_DST" 2>/dev/null
else
  rm -f "$FMOD_DST" 2>/dev/null
fi

# Audio output backend: see lib/audio.sh. Shared with the 32-bit path,
# which previously had no triage at all.
mcpe_resolve_audio

# --- Launcher settings + controller mapping ----------------------------------
SETTINGS="$MCPE_DATA_ROOT_OVERRIDE/mcpelauncher/mcpelauncher-client-settings.txt"
mkdir -p "$(dirname "$SETTINGS")"
touch "$SETTINGS"

# game-window's EGLUT backend does not consume SDL_GAMECONTROLLERCONFIG; it
# reads gamecontrollerdb.txt from the launcher data dir, and its evdev button
# indices differ from SDL's. Mapping lines are matched by controller GUID, so
# all known-device lines are concatenated and the right one is picked at
# runtime. Contribute new lines in controls/ (see controls/README.md).
GAMEPAD_DB="$(dirname "$SETTINGS")/gamecontrollerdb.txt"
: > "$GAMEPAD_DB"
for controller_map in "$GAMEDIR/controls/"*.gamecontrollerdb.txt; do
  [ -f "$controller_map" ] || continue
  case "$controller_map" in *.sdl.gamecontrollerdb.txt) continue ;; esac
  cat "$controller_map" >>"$GAMEPAD_DB"
done

# Unknown pad? Auto-generate a standard-layout mapping line for any connected
# gamepad whose GUID is not covered above (genmap.py replicates the backend's
# button numbering). Users on untested devices get working default controls;
# the generated line is logged so it can be contributed back.
if [ "$GAMEWINDOW_INPUT_BACKEND" = legacy ] && command -v python3 >/dev/null 2>&1; then
  KNOWN_GUIDS="$(cut -d, -f1 "$GAMEPAD_DB" 2>/dev/null | tr '\n' ' ')"
  GENERATED="$(python3 "$GAMEDIR/genmap.py" $KNOWN_GUIDS 2>/dev/null)"
  if [ -n "$GENERATED" ]; then
    echo "Auto-generated controller mapping (please report/contribute):"
    echo "$GENERATED"
    echo "$GENERATED" >> "$GAMEPAD_DB"
  fi
fi

set_kv() {
  if grep -q "^$1=" "$SETTINGS" 2>/dev/null; then
    sed -i "s#^$1=.*#$1=$2#" "$SETTINGS"
  else
    echo "$1=$2" >> "$SETTINGS"
  fi
}
set_kv enable_imgui "${IMGUI:-false}"   # imgui's GL loader crashes on this path
set_kv scale "${MCPE_UI_DENSITY_SCALE:-1}"

# --- Game options ---------------------------------------------------------------
# Two tiers: explicit pins (menu settings / env: render distance, FPS cap,
# vsync) are always applied and added if missing — this is how the render
# distance can go below the in-game slider's minimum. The guardrails
# (renderer flag, dev logging) only edit keys the game already wrote and can
# be turned off with MCPE_PERFORMANCE_OPTIONS=0 without losing the pins.
tune_game_options() {
  local games_root="$1" options_file
  # Seed the profile's options file so pins apply from the very first launch.
  options_file="$games_root/com.mojang/minecraftpe/options.txt"
  [ -f "$options_file" ] || { mkdir -p "$(dirname "$options_file")"; : > "$options_file"; }
  while IFS= read -r options_file; do
    [ -f "$options_file" ] || continue
    set_option() { # guardrail: edit only when the key exists
      grep -q "^$1:" "$options_file" && sed -i "s#^$1:.*#$1:$2#" "$options_file"
    }
    pin_option() { # explicit choice: add the key when missing
      if grep -q "^$1:" "$options_file"; then
        sed -i "s#^$1:.*#$1:$2#" "$options_file"
      else
        echo "$1:$2" >> "$options_file"
      fi
    }
    # Guardrails and the one-time preset run *before* the pins. The preset file
    # carries gfx_viewdistance, gfx_max_framerate and gfx_vsync of its own, so
    # with the pins written first it overwrote them on the launch that seeded
    # the profile — invisible while every device was pinned to the preset's
    # own values, and wrong the moment the memory tier or a caller asks for
    # something else.
    if [ "${MCPE_PERFORMANCE_OPTIONS:-1}" = 1 ]; then
      if [ "${MCPE_ARM64_HANDHELD_PRESET:-0}" = 1 ]; then
        mcpe_apply_arm64_game_options "$options_file" \
          "$GAMEDIR/defaults/arm64-handheld-options.txt" || {
            echo "Could not apply arm64 handheld game defaults: $options_file" >&2
            return 1
          }
      fi
      # Multithreaded renderer OFF does not submit static chunk draws on this
      # EGLUT/crusty/libmali stack — keep it ON.
      set_option gfx_multithreaded_renderer "${MCPE_MULTITHREADED_RENDERER:-1}"
      set_option dev_file_watcher 0
      set_option content_log_file 0
      set_option content_log_gui 0
    fi
    [ -n "${MCPE_RENDER_DISTANCE:-}" ] && pin_option gfx_viewdistance "$MCPE_RENDER_DISTANCE"
    [ -n "${MCPE_MAX_FPS:-}" ] && pin_option gfx_max_framerate "$MCPE_MAX_FPS"
    [ -n "${MCPE_VSYNC:-}" ] && pin_option gfx_vsync "$MCPE_VSYNC"
    # Streaming budget from the memory tier. Not a key the in-game settings
    # expose, so pinning it every launch takes nothing away from the player.
    [ -n "${MCPE_TEXTURE_DEQUEUE:-}" ] &&
      pin_option gfx_max_dequeued_textures_per_frame "$MCPE_TEXTURE_DEQUEUE"
    # A pin whose guard is false leaves a non-zero status behind; the loop body
    # must not end on it.
    :
  done < <(find "$games_root" -name options.txt 2>/dev/null)
}
tune_game_options "$MCPE_DATA_ROOT_OVERRIDE/mcpelauncher/games"

export APP_EXTRA_ARGS="${ARGS:-}"
GFX="${GFX:-crusty_x11egl}"
TMO="${TMO:-0}"

# Opt-in FPS measurement: MCPE_MEASURE_FPS=1 records a frame trace and prints
# a summary on exit. No overhead unless enabled.
echo "=== launching: version=$MCVER_OVERRIDE gfx=$GFX cores=$NCORES ==="
# A breadcrumb left on `client-exec` means the client was started and never
# came back: the shape of the RG35XX-H/Knulli hang in issue #2.
mcpe_stage client-exec
mcpe_report_set launch "gfx=$GFX sdl_video=${SDL_DRIVER_OVERRIDE:-unset} sdl_audio=${MCPE_SDL_AUDIODRIVER:-openal} alsoft=${ALSOFT_DRIVERS:-default} cores=$NCORES timeout=$TMO"
mcpe_report_print
if [ "${MCPE_EDITION_ID:-minecraftbedrock.standard}" = minecraftbedrock.rgds ]; then
  [ -f "$GAMEDIR/rgds/rgds_session.sh" ] || { echo "RGDS session helper is missing."; exit 1; }
  # shellcheck disable=SC1090
  source "$GAMEDIR/rgds/rgds_session.sh"
  mcpe_rgds_start || exit 1
fi
if [ "${MCPE_EDITION_ID:-minecraftbedrock.standard}" = minecraftbedrock.rgds ]; then
  bash "$GAMEDIR/weston_launch.sh" "$TMO" "$GFX" &
  RGDS_GAME_PID=$!
  export RGDS_GAME_PID
  wait "$RGDS_GAME_PID"
  GAME_STATUS=$?
  mcpe_rgds_stop
  trap - EXIT HUP INT TERM
else
  bash "$GAMEDIR/weston_launch.sh" "$TMO" "$GFX"
  GAME_STATUS=$?
fi

mcpe_frame_metrics_finish

exit "$GAME_STATUS"
