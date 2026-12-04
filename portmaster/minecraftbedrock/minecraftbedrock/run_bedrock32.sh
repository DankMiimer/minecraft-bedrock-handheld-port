#!/bin/bash
# Launch the native SDL3 client (armhf, or the opt-in aarch64 prototype).
# This is the R36S-class path (RK3326/RK3566 with a real /dev/dri): the armhf
# client statically links SDL3 with a kmsdrm driver, so no Weston/crusty stack
# is needed. Launch recipe from ImpressiveStay's R36S mcpe_launcher port
# (network jail removed there = working LAN), merged with this port's
# profile layout, performance mode, and asset prewarm.
set -u
GAMEDIR="${GAMEDIR:?run via 'Minecraft Bedrock.sh'}"
# shellcheck disable=SC1091
source "$GAMEDIR/lib/performance.sh" || {
  echo "Missing performance profile helpers."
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
# shellcheck disable=SC1091
source "$GAMEDIR/lib/watchdog.sh" || {
  echo "Missing startup watchdog helpers."
  exit 1
}
source "$GAMEDIR/lib/controls.sh" || exit 1
source "$GAMEDIR/lib/frame_metrics.sh" || exit 1
mcpe_frame_metrics_begin
MCVER="${MCVER_OVERRIDE:?no version selected}"
DATA_ROOT="${MCPE_DATA_ROOT_OVERRIDE:-$GAMEDIR/profiles/default}"
DATA_DIR="$DATA_ROOT/mcpelauncher"
SDL_CLIENT_ABI="${MCPE_SDL_CLIENT_ABI:-armhf}"
case "$SDL_CLIENT_ABI" in
  armhf) GAME_ABI=armeabi-v7a; BIN="$GAMEDIR/bin32/mcpelauncher-client" ;;
  arm64) GAME_ABI=arm64-v8a; BIN="$GAMEDIR/bin-sdl3/mcpelauncher-client" ;;
  *) echo "Unsupported SDL client ABI: $SDL_CLIENT_ABI"; exit 1 ;;
esac
LOG="$GAMEDIR/weston_launch.log"
ESUDO="${ESUDO:-}"

# A second client makes sway tile both windows and exhausts the small R36S
# memory/CPU budget.  Keep the lock descriptor open for this launch's lifetime.
INSTANCE_LOCK="${MCPE_INSTANCE_LOCK:-/tmp/minecraftbedrock-sdl-$SDL_CLIENT_ABI.lock}"
if command -v flock >/dev/null 2>&1; then
  exec 9>"$INSTANCE_LOCK"
  if ! flock -n 9; then
    echo "Minecraft Bedrock is already running; refusing a duplicate launch."
    exit 0
  fi
fi

[ -f "$GAMEDIR/versions/$MCVER/lib/$GAME_ABI/libminecraftpe.so" ] || {
  echo "version $MCVER has no $GAME_ABI libraries"
  exit 1
}

# --- Frontend handling (mirrors weston_launch.sh) ----------------------------
# PortMaster/CFW launch wrappers normally release the display. Internal
# frontend management is an explicit fallback for direct/manual launches only.
ES_INIT=/etc/init.d/S31emulationstation
ES_WAS_RUNNING=0
MUOS_FRONTEND_STOPPED=0
is_muos() { mcpe_is_cfw muos; }
stop_frontend() {
  [ "${MCPE_MANAGE_FRONTEND:-0}" = 1 ] || return
  if is_muos; then
    if pidof frontend.sh >/dev/null 2>&1 || pidof muxlaunch >/dev/null 2>&1; then
      MUOS_FRONTEND_STOPPED=1
      $ESUDO killall -q frontend.sh muxlaunch 2>/dev/null || true
      sleep 1
    fi
    return
  fi
  pidof sway >/dev/null 2>&1 && return
  [ -x "$ES_INIT" ] || return
  pidof emulationstation >/dev/null 2>&1 || return
  ES_WAS_RUNNING=1
  $ESUDO "$ES_INIT" stop
}
start_frontend() {
  if [ "$MUOS_FRONTEND_STOPPED" = 1 ]; then
    if [ -x /opt/muos/script/mux/frontend.sh ]; then
      setsid /opt/muos/script/mux/frontend.sh launcher </dev/null >/dev/null 2>&1 &
    fi
    MUOS_FRONTEND_STOPPED=0
    return
  fi
  [ "$ES_WAS_RUNNING" = 1 ] || return
  setsid $ESUDO "$ES_INIT" start </dev/null >/dev/null 2>&1
  ES_WAS_RUNNING=0
}

# --- Performance mode (restored on exit) --------------------------------------
CPU_POLICY_PATHS=()
CPU_POLICY_GOVERNORS=()
GPU_DEVFREQ_PATHS=()
GPU_DEVFREQ_GOVERNORS=()
PERFORMANCE_ACTIVE=0
enable_performance_mode() {
  [ "${MCPE_PERFORMANCE_MODE:-1}" = 1 ] || return
  local policy devfreq old_governor
  for policy in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -r "$policy/scaling_governor" ] || continue
    old_governor="$(cat "$policy/scaling_governor")"
    CPU_POLICY_PATHS+=("$policy")
    CPU_POLICY_GOVERNORS+=("$old_governor")
    if grep -qw performance "$policy/scaling_available_governors" 2>/dev/null; then
      echo performance >"$policy/scaling_governor" 2>/dev/null || true
    fi
  done
  for devfreq in /sys/class/devfreq/*gpu*; do
    [ -r "$devfreq/governor" ] || continue
    old_governor="$(cat "$devfreq/governor")"
    GPU_DEVFREQ_PATHS+=("$devfreq")
    GPU_DEVFREQ_GOVERNORS+=("$old_governor")
    [ -w "$devfreq/governor" ] &&
      echo performance >"$devfreq/governor" 2>/dev/null || true
  done
  PERFORMANCE_ACTIVE=1
}
restore_performance_mode() {
  [ "$PERFORMANCE_ACTIVE" = 1 ] || return
  local i
  for ((i = 0; i < ${#CPU_POLICY_PATHS[@]}; i++)); do
    [ -w "${CPU_POLICY_PATHS[$i]}/scaling_governor" ] &&
      echo "${CPU_POLICY_GOVERNORS[$i]}" >"${CPU_POLICY_PATHS[$i]}/scaling_governor" 2>/dev/null || true
  done
  for ((i = 0; i < ${#GPU_DEVFREQ_PATHS[@]}; i++)); do
    [ -w "${GPU_DEVFREQ_PATHS[$i]}/governor" ] &&
      echo "${GPU_DEVFREQ_GOVERNORS[$i]}" >"${GPU_DEVFREQ_PATHS[$i]}/governor" 2>/dev/null || true
  done
  PERFORMANCE_ACTIVE=0
}

HANDOFF_WATCH_PID=""
LAUNCH_PID=""
CLEANED_UP=0
cleanup() {
  [ "$CLEANED_UP" = 0 ] || return 0
  CLEANED_UP=1
  if [ -n "$HANDOFF_WATCH_PID" ]; then
    kill "$HANDOFF_WATCH_PID" 2>/dev/null || true
    wait "$HANDOFF_WATCH_PID" 2>/dev/null || true
  fi
  if [ -n "$LAUNCH_PID" ]; then
    kill "$LAUNCH_PID" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$LAUNCH_PID" 2>/dev/null || break
      sleep 0.1
    done
    kill -KILL "$LAUNCH_PID" 2>/dev/null || true
    wait "$LAUNCH_PID" 2>/dev/null || true
    mcpe_watchdog_stop
  fi
  if [ -n "${MCPE_MENU_HANDOFF_PID:-}" ]; then
    kill "$MCPE_MENU_HANDOFF_PID" 2>/dev/null || true
  fi
  restore_performance_mode
  start_frontend
  mcpe_frame_metrics_finish
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# --- Asset prewarm (page cache; removes first-use microSD stutter) ------------
# Sequentially reading the sound/particle tree can take minutes on the slow
# exFAT microSD cards used by RK3326 devices.  That makes the port look hung and
# can be slower than allowing the game to page assets in normally.  Keep this
# available as an explicit diagnostic opt-in, but do not delay normal launches.
if [ "${MCPE_PREWARM_GAMEPLAY_ASSETS:-0}" = 1 ] && [ -d "$GAMEDIR/versions/$MCVER/assets" ]; then
  find "$GAMEDIR/versions/$MCVER/assets" -type f \
    \( -path '*/resource_packs/vanilla/sounds/*' \
       -o -path '*/resource_packs/vanilla/particles/*' \) \
    -exec cat {} + >/dev/null 2>&1 || true
fi

stop_frontend
enable_performance_mode

# --- Environment (ImpressiveStay's working RK3326 recipe) ---------------------
export OPENSSL_armcap=0
export MALLOC_CHECK_=0
# Mesa knobs are inert on closed-blob devices, needed on Panfrost ones.
if [ "$SDL_CLIENT_ABI" = armhf ]; then
  export MESA_GL_VERSION_OVERRIDE=2.0
  export MESA_GLES_VERSION_OVERRIDE=2.0
fi
export LIBGL_ES=2
export vblank_mode=0
export SDL_RENDER_VSYNC=0
export SDL_VIDEO_KMSDRM_DOUBLE_BUFFER=1
export MESA_GLSL_CACHE_DISABLE=0
export MESA_GLSL_CACHE_DIR="$GAMEDIR/.mesa_cache"
mkdir -p "$GAMEDIR/.mesa_cache"
if [ "$SDL_CLIENT_ABI" = armhf ]; then export PAN_MESA_DEBUG=noaff,deqp; fi
# 32-bit path targets <=1GB devices: give memory back to the OS aggressively.
export MALLOC_MMAP_THRESHOLD_=131072
export MALLOC_TRIM_THRESHOLD_=131072
export SDL_JOYSTICK_HIDAPI=0
export SDL_JOYSTICK_DEADZONE=12000
# Pick the audio backend the same way the 64-bit path does. Without this the
# armhf client left ALSOFT_DRIVERS unset, so OpenAL Soft tried PipeWire first
# and failed twice on dArkOS RE before reaching ALSA (issue #1).
mcpe_resolve_audio
export SDL_AUDIODRIVER="${MCPE_SDL_AUDIODRIVER:-alsa}"

# Display driver, per stack:
#  - sway compositor (ROCKNIX/Aurknix): the client renders as a Wayland
#    surface; sway owns /dev/dri, so kmsdrm would fail to get DRM master.
#  - otherwise (DarkOS RE and ArkOS-family: ES on fbdev/kmsdrm): the client
#    takes over kmsdrm directly.
SWAY_MODE=0
if [ "${MCPE_SDL_VIDEODRIVER:-}" = wayland ] || pidof sway >/dev/null 2>&1; then
  SWAY_MODE=1
fi
if [ -n "${MCPE_SDL_VIDEODRIVER:-}" ]; then
  export SDL_VIDEODRIVER="$MCPE_SDL_VIDEODRIVER"
elif [ "$SWAY_MODE" = 1 ]; then
  export SDL_VIDEODRIVER=wayland
else
  export SDL_VIDEODRIVER=kmsdrm
fi

if [ "$SDL_VIDEODRIVER" = kmsdrm ]; then
  DRM_CARD_INDEX=0
  case "${MCPE_DRM_CONNECTOR:-}" in card[0-9]-*) DRM_CARD_INDEX="${MCPE_DRM_CONNECTOR#card}"; DRM_CARD_INDEX="${DRM_CARD_INDEX%%-*}" ;; esac
  export SDL_VIDEO_KMSDRM_CARD_INDEX="$DRM_CARD_INDEX"
  export XDG_RUNTIME_DIR=/tmp/kmsdrm_runtime
  mkdir -p /tmp/kmsdrm_runtime
  chmod 700 /tmp/kmsdrm_runtime 2>/dev/null || true
else
  # Wayland: adopt sway's runtime env when launched outside the session (SSH).
  SWAY_PID="$(pidof sway 2>/dev/null | awk '{print $1}')"
  if [ -n "$SWAY_PID" ]; then
    [ -z "${XDG_RUNTIME_DIR:-}" ] &&
      export XDG_RUNTIME_DIR="$(tr '\0' '\n' </proc/$SWAY_PID/environ 2>/dev/null | sed -n 's/^XDG_RUNTIME_DIR=//p')"
    [ -z "${WAYLAND_DISPLAY:-}" ] &&
      export WAYLAND_DISPLAY="$(ls "$XDG_RUNTIME_DIR" 2>/dev/null | grep -m1 '^wayland-[0-9]*$')"
    if [ -z "${SWAYSOCK:-}" ]; then
      SWAYSOCK="$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock 2>/dev/null | head -1)"
      [ -n "$SWAYSOCK" ] && export SWAYSOCK
    fi
  fi
fi
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || true
  [ -d "$XDG_RUNTIME_DIR" ] && [ -O "$XDG_RUNTIME_DIR" ] &&
    chmod 700 "$XDG_RUNTIME_DIR" 2>/dev/null || true
fi

# Controller: prefer the mapping returned by PortMaster's get_controls.  Some
# CFW releases only populate SDL_GAMECONTROLLERCONFIG_FILE, so also import its
# non-comment mappings into the environment understood by the bundled SDL.
mcpe_prepare_controls || { echo "ERROR: cannot prepare controller mappings."; exit 1; }
echo "Controller mapping source: $MCPE_CONTROLLER_MAPPING_SOURCE"

# Prefer the firmware's matching-ABI runtime over optional bundled fallbacks.
# In particular, a Bookworm libgcc/libm placed before Ubuntu 19.10's glibc
# makes an otherwise compatible R36S client fail with a GLIBC_2.34 error.
export LD_LIBRARY_PATH="$GAMEDIR/versions/$MCVER/lib/armeabi-v7a:$GAMEDIR/versions/$MCVER/lib/native/armeabi-v7a:$GAMEDIR/bin32/lib/armeabi-v7a:/usr/local/lib/arm-linux-gnueabihf:/usr/lib/arm-linux-gnueabihf:/lib/arm-linux-gnueabihf:/usr/lib32:/lib32:/usr/lib:/lib:$GAMEDIR/lib32/armeabi-v7a"
if [ "$SDL_CLIENT_ABI" = armhf ]; then
  export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$GAMEDIR/lib32/optional"
fi
if [ "$SDL_CLIENT_ABI" = arm64 ]; then
  export LD_LIBRARY_PATH="$GAMEDIR/versions/$MCVER/lib/$GAME_ABI:$GAMEDIR/versions/$MCVER/lib/native/$GAME_ABI:$GAMEDIR/libs.aarch64:${LD_LIBRARY_PATH_SYSTEM:-/usr/lib:/lib}"
fi

# Data layout: same profile scheme as the 64-bit path, so a version's worlds
# and settings are identical regardless of which client ran it.
export XDG_DATA_HOME="$DATA_ROOT"
export MCPELAUNCHER_DATA_DIR="$DATA_DIR"
mkdir -p "$DATA_DIR/games/com.mojang"
# Keep fallback HOME paths inside this profile instead of replacing a user's
# existing ~/.local/share/mcpelauncher. XDG_DATA_HOME is the launcher's data root.
export HOME="$DATA_ROOT/home"
mkdir -p "$HOME" || exit 1

SETTINGS="$DATA_DIR/mcpelauncher-client-settings.txt"
mkdir -p "$(dirname "$SETTINGS")"
touch "$SETTINGS"
grep -q "^audio_backend=" "$SETTINGS" 2>/dev/null ||
  echo "audio_backend=sdl3" >> "$SETTINGS"
# Only pin the UI scale when explicitly chosen (menu/env); the armhf client's
# own default is left alone otherwise.
if [ -n "${MCPE_UI_DENSITY_SCALE:-}" ]; then
  if grep -q "^scale=" "$SETTINGS" 2>/dev/null; then
    sed -i "s#^scale=.*#scale=$MCPE_UI_DENSITY_SCALE#" "$SETTINGS"
  else
    echo "scale=$MCPE_UI_DENSITY_SCALE" >> "$SETTINGS"
  fi
fi

# --- Game options ---------------------------------------------------------------
# Match the 64-bit launcher: explicit pins (menu settings / env) are always
# applied and added if missing; guardrails only edit keys the game already
# wrote and honour MCPE_PERFORMANCE_OPTIONS=0.
tune_game_options() {
  local games_root="$1" options_file
  options_file="$games_root/com.mojang/minecraftpe/options.txt"
  [ -f "$options_file" ] || { mkdir -p "$(dirname "$options_file")"; : > "$options_file"; }
  while IFS= read -r options_file; do
    [ -f "$options_file" ] || continue
    set_option() {
      grep -q "^$1:" "$options_file" && sed -i "s#^$1:.*#$1:$2#" "$options_file"
    }
    pin_option() {
      if grep -q "^$1:" "$options_file"; then
        sed -i "s#^$1:.*#$1:$2#" "$options_file"
      else
        echo "$1:$2" >> "$options_file"
      fi
    }
    [ -n "${MCPE_RENDER_DISTANCE:-}" ] && pin_option gfx_viewdistance "$MCPE_RENDER_DISTANCE"
    [ -n "${MCPE_MAX_FPS:-}" ] && pin_option gfx_max_framerate "$MCPE_MAX_FPS"
    [ -n "${MCPE_VSYNC:-}" ] && pin_option gfx_vsync "$MCPE_VSYNC"
    [ "${MCPE_PERFORMANCE_OPTIONS:-1}" = 1 ] || continue
    if [ "${MCPE_R36S_PERFORMANCE_PRESET:-0}" = 1 ]; then
      mcpe_apply_r36s_game_options "$options_file"
    fi
    set_option gfx_multithreaded_renderer "${MCPE_MULTITHREADED_RENDERER:-1}"
    set_option dev_file_watcher 0
    set_option content_log_file 0
    set_option content_log_gui 0
  done < <(find "$games_root" -name options.txt 2>/dev/null)
}
tune_game_options "$DATA_ROOT/mcpelauncher/games"

chmod +x "$BIN" 2>/dev/null

# Optional gptokeyb overlay (hotkeys); the SDL client handles the pad itself.
if [ -n "${GPTOKEYB:-}" ]; then
  # Do not let the helper inherit the instance-lock descriptor or the
  # launcher's log pipe. Otherwise an immediately failing client leaves a
  # detached gptokeyb process that makes the next launch look like a duplicate.
  $GPTOKEYB "mcpelauncher-client" </dev/null >/dev/null 2>&1 9>&- &
fi

# --- Panel mode detection (kmsdrm) --------------------------------------------
# SDL's kmsdrm backend picks the smallest DRM mode >= the requested window size.
# The client's built-in default is larger than these 4:3 handheld panels, so with
# no -ww/-wh SDL finds nothing and aborts with:
#   terminate called ... what(): Couldn't find any matching video modes
# (seen on R36S / dArkOS RE, 640x480). Read the connected connector's preferred
# (first) mode from sysfs and hand it to the client. Override: MCPE_WINDOW_SIZE=WxH.
detect_native_mode() {
  local c status mode
  for c in /sys/class/drm/card*-*; do
    [ -r "$c/status" ] && [ -r "$c/modes" ] || continue
    read -r status < "$c/status" 2>/dev/null || continue
    [ "$status" = connected ] || continue
    read -r mode < "$c/modes" 2>/dev/null || continue
    case "$mode" in
      [0-9]*x[0-9]*) printf '%s' "${mode%%[!0-9x]*}"; return 0 ;;
    esac
  done
  return 1
}

# Prefer the dimensions provided by PortMaster's active display helper.  On
# sway, sysfs may advertise 720x480 even though the compositor output is
# 640x480; requesting the active dimensions prevents a cropped/windowed game.
NATIVE_MODE="${MCPE_WINDOW_SIZE:-}"
if [ -z "$NATIVE_MODE" ] &&
   [ -n "${MCPE_DISPLAY_WIDTH:-}" ] && [ -n "${MCPE_DISPLAY_HEIGHT:-}" ]; then
  NATIVE_MODE="${MCPE_DISPLAY_WIDTH}x${MCPE_DISPLAY_HEIGHT}"
elif [ -z "$NATIVE_MODE" ] &&
     [ -n "${MCPE_ACTIVE_WIDTH:-}" ] && [ -n "${MCPE_ACTIVE_HEIGHT:-}" ]; then
  NATIVE_MODE="${MCPE_ACTIVE_WIDTH}x${MCPE_ACTIVE_HEIGHT}"
fi
[ -n "$NATIVE_MODE" ] || NATIVE_MODE="$(detect_native_mode || true)"
NATIVE_WIDTH="${NATIVE_MODE%%x*}"
NATIVE_HEIGHT="${NATIVE_MODE##*x}"
case "$NATIVE_WIDTH:$NATIVE_HEIGHT" in
  *[!0-9:]*|:|:*|*:) NATIVE_MODE="" ;;
esac

if [ "$SDL_VIDEODRIVER" = wayland ] && [ -n "$NATIVE_MODE" ]; then
  echo "Using Wayland surface size: $NATIVE_MODE"
  # Keep the bootstrap surface windowed and unfocused behind the launcher's
  # fullscreen handoff. It is promoted only after the client reaches its first
  # presentation point; an empty SDL surface can otherwise expose the desktop.
  unset GAMEWINDOW_SDL_FULLSCREEN
  ARGS="${ARGS:-} -ww $NATIVE_WIDTH -wh $NATIVE_HEIGHT"
fi

if [ "$SDL_VIDEODRIVER" = kmsdrm ]; then
  echo "--- DRM diagnostics ---"
  ls -1 /dev/dri 2>/dev/null | sed 's/^/  dev: /'
  for c in /sys/class/drm/card*-*; do
    [ -r "$c/status" ] || continue
    echo "  $(basename "$c"): status=$(cat "$c/status" 2>/dev/null) modes=[$(tr '\n' ' ' < "$c/modes" 2>/dev/null)]"
  done
  pidof emulationstation >/dev/null 2>&1 &&
    echo "  NOTE: emulationstation still running (may hold DRM master)"
  echo "-----------------------"

  if [ -n "$NATIVE_MODE" ]; then
    echo "Using panel mode: $NATIVE_MODE"
    ARGS="${ARGS:-} -ww $NATIVE_WIDTH -wh $NATIVE_HEIGHT"
  else
    if [ -n "${WAYLAND_DISPLAY:-}" ]; then
      echo "No connected DRM mode; falling back to the active Wayland session."
      export SDL_VIDEODRIVER=wayland
    else
      echo "ERROR: KMSDRM exposes no connected video mode."
      echo "Run $GAMEDIR/create_support_bundle.sh and attach the bundle to a device report."
      exit 1
    fi
  fi

fi
if [ "$SDL_VIDEODRIVER" = kmsdrm ] && [ "$SDL_CLIENT_ABI" = armhf ]; then
  # --- GL stack diagnostics (armhf EGL/GLES) ----------------------------------
  # "Can't load EGL/GL library on window creation" = SDL could not dlopen a
  # 32-bit libEGL.so.1 / libGLESv2.so.2. Distinguish "missing" from "present but
  # broken deps", and auto-add a directory that has one but isn't searched.
  echo "--- GL diagnostics (armhf) ---"
  for d in /usr/lib/arm-linux-gnueabihf /lib/arm-linux-gnueabihf /usr/lib32 /lib32 \
           /usr/lib/arm-linux-gnueabihf/mali /usr/lib /usr/local/lib; do
    [ -d "$d" ] || continue
    hits="$(ls -1 "$d" 2>/dev/null | grep -E '^lib(EGL|GLESv2|gbm|mali|drm)' | tr '\n' ' ')"
    [ -n "$hits" ] && echo "  $d: $hits"
  done
  echo "  aarch64 side: $(ls -1 /usr/lib/aarch64-linux-gnu 2>/dev/null | grep -E '^lib(EGL|GLESv2|mali)' | tr '\n' ' ')"

  egl_found=""
  old_ifs="$IFS"; IFS=:
  for p in $LD_LIBRARY_PATH; do
    [ -n "$p" ] && [ -e "$p/libEGL.so.1" ] && { egl_found="$p"; break; }
  done
  IFS="$old_ifs"
  if [ -z "$egl_found" ]; then
    for d in /usr/lib/arm-linux-gnueabihf/mali /usr/lib32 /lib32 /usr/local/lib /usr/lib; do
      if [ -e "$d/libEGL.so.1" ]; then
        echo "  adding unsearched EGL dir to LD_LIBRARY_PATH: $d"
        export LD_LIBRARY_PATH="$d:$LD_LIBRARY_PATH"
        egl_found="$d"
        break
      fi
    done
  fi
  if [ -n "$egl_found" ]; then
    echo "  libEGL.so.1 resolves from: $egl_found"
    for so in libEGL.so.1 libGLESv2.so.2; do
      [ -e "$egl_found/$so" ] || { echo "  MISSING: $so"; continue; }
      if command -v ldd >/dev/null 2>&1; then
        miss="$(ldd "$egl_found/$so" 2>/dev/null | grep 'not found' | tr -s ' ' | tr '\n' ' ')"
        [ -n "$miss" ] && echo "  $so UNMET DEPS: $miss" || echo "  $so deps OK"
      fi
    done
  else
    echo "  WARNING: no 32-bit libEGL.so.1 found in any searched directory"
  fi

  # What do the system GL entry points actually resolve to (Mesa vs Mali blob)?
  for so in libEGL.so.1 libGLESv2.so.2 libgbm.so.1; do
    for d in /usr/lib/arm-linux-gnueabihf /lib/arm-linux-gnueabihf; do
      [ -e "$d/$so" ] && { echo "  $so -> $(readlink -f "$d/$so" 2>/dev/null)"; break; }
    done
  done

  # Mali-blob devices (RK3326 / Mali G31) provide their own GBM *inside* the
  # blob. This port bundles a Mesa libgbm in lib32/armeabi-v7a which sits
  # earlier on LD_LIBRARY_PATH and shadows it. Mesa GBM cannot interoperate
  # with Mali EGL, and SDL then dies with:
  #   what(): Can't load EGL/GL library on window creation.
  # When a Mali GBM blob is present, let the system libs win over the bundled
  # Mesa ones (version/ and bin32/ keep priority) and point SDL at the blob.
  # Force the old behaviour with MCPE_GL_DRIVER=mesa.
  MALI_GBM=""
  for d in /usr/lib/arm-linux-gnueabihf /lib/arm-linux-gnueabihf; do
    for f in "$d"/libmali*gbm*.so; do
      [ -e "$f" ] && { MALI_GBM="$f"; break 2; }
    done
  done
  if [ -n "$MALI_GBM" ] && [ "${MCPE_GL_DRIVER:-auto}" != mesa ]; then
    echo "  Mali GBM blob found: $MALI_GBM"
    echo "  -> preferring system GL libs over bundled Mesa gbm"
    export LD_LIBRARY_PATH="$GAMEDIR/versions/$MCVER/lib/armeabi-v7a:$GAMEDIR/versions/$MCVER/lib/native/armeabi-v7a:$GAMEDIR/bin32/lib/armeabi-v7a:/usr/lib/arm-linux-gnueabihf:/lib/arm-linux-gnueabihf:/usr/lib32:/lib32:/usr/lib:/lib:$GAMEDIR/lib32/armeabi-v7a:$GAMEDIR/lib32/optional"
    export SDL_VIDEO_EGL_DRIVER="$MALI_GBM"
    export SDL_VIDEO_GL_DRIVER="$MALI_GBM"
    echo "  SDL_VIDEO_EGL_DRIVER=$MALI_GBM"
  else
    echo "  no Mali GBM blob (or MCPE_GL_DRIVER=mesa): leaving GL setup as-is"
  fi
  echo "------------------------------"
fi

# --- Privilege -----------------------------------------------------------------
# The upstream R36S port (impressiveStay) runs the client as root, and on
# ArkOS-family CFWs that is the difference between working and not:
#   * KMS modesetting needs DRM master, which the unprivileged ES user does not
#     get while EmulationStation is still running;
#   * the Mali blob needs its device node (/dev/mali0), typically root-only.
# Note the upstream port also loses LD_LIBRARY_PATH here (its ESUDO is
# `sudo --preserve-env=<short list>`), so it never loads its own bundled Mesa
# libgbm and falls through to the system Mali GBM. Opt out: MCPE_RUN_AS_ROOT=0.
RUN_PREFIX=""
NEEDS_PRIVILEGE=0
[ "$SDL_VIDEODRIVER" = kmsdrm ] && [ ! -w "/dev/dri/card${SDL_VIDEO_KMSDRM_CARD_INDEX:-0}" ] && NEEDS_PRIVILEGE=1
[ -e /dev/mali0 ] && [ ! -r /dev/mali0 ] && NEEDS_PRIVILEGE=1
RUN_AS_ROOT="${MCPE_RUN_AS_ROOT:-auto}"
if { [ "$RUN_AS_ROOT" = 1 ] || { [ "$RUN_AS_ROOT" = auto ] && [ "$NEEDS_PRIVILEGE" = 1 ]; }; } && [ -n "${ESUDO:-}" ]; then
  RUN_PREFIX="$ESUDO env LD_LIBRARY_PATH=$LD_LIBRARY_PATH XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp/kmsdrm_runtime} XDG_DATA_HOME=$XDG_DATA_HOME MCPELAUNCHER_DATA_DIR=$MCPELAUNCHER_DATA_DIR LANG=${LANG:-C} LC_ALL=${LC_ALL:-C} SDL_VIDEODRIVER=$SDL_VIDEODRIVER SDL_VIDEO_KMSDRM_CARD_INDEX=${SDL_VIDEO_KMSDRM_CARD_INDEX:-0} SDL_AUDIODRIVER=${SDL_AUDIODRIVER:-alsa} SDL_VIDEO_KMSDRM_DOUBLE_BUFFER=${SDL_VIDEO_KMSDRM_DOUBLE_BUFFER:-1}"
  echo "Running client through scoped ESUDO (device permissions were not changed)"
else
  echo "Running client unprivileged"
fi

{
  printf 'timestamp=%q\n' "$(date -Iseconds 2>/dev/null || date)"
  printf 'abi=%q\n' armhf
  printf 'version=%q\n' "$MCVER"
  printf 'host_profile=%q\n' "${MCPE_HOST_PROFILE:-generic}"
  printf 'graphics_backend=%q\n' "${MCPE_GRAPHICS_BACKEND_RESOLVED:-unknown}"
  printf 'audio_backend=%q\n' "${MCPE_AUDIO_BACKEND_RESOLVED:-unknown}"
  printf 'sdl_video=%q\n' "$SDL_VIDEODRIVER"
  printf 'sdl_audio=%q\n' "${SDL_AUDIODRIVER:-alsa}"
  printf 'locale=%q\n' "${MCPE_LOCALE_RESOLVED:-${LC_ALL:-unknown}}"
  printf 'xdg_runtime=%q\n' "${XDG_RUNTIME_DIR:-}"
  printf 'xdg_runtime_mode=%q\n' "$(stat -c %a "${XDG_RUNTIME_DIR:-/nonexistent}" 2>/dev/null || echo unknown)"
  printf 'display_mode=%q\n' "${NATIVE_MODE:-unknown}"
  printf 'sway=%q\n' "$SWAY_MODE"
  printf 'needs_privilege=%q\n' "$NEEDS_PRIVILEGE"
  printf 'game_binary=%q\n' "$BIN"
  printf 'game_library=%q\n' "$GAMEDIR/versions/$MCVER/lib/$GAME_ABI/libminecraftpe.so"
} >"$GAMEDIR/logs/runtime-$SDL_CLIENT_ABI.env"

echo "=== launching SDL3 $SDL_CLIENT_ABI: version=$MCVER sdl=$SDL_VIDEODRIVER ==="
mcpe_stage client-exec
mcpe_report_set launch "abi=$SDL_CLIENT_ABI sdl_video=$SDL_VIDEODRIVER sdl_audio=${SDL_AUDIODRIVER:-alsa} alsoft=${ALSOFT_DRIVERS:-default} panel=${NATIVE_MODE:-unknown} privileged=$NEEDS_PRIVILEGE"
mcpe_report_print
# Start with an empty log so a readiness marker from the previous launch can
# never end a handoff early. The client appends to it below on every backend.
: >"$LOG"
if [ "$SWAY_MODE" = 1 ] && command -v swaymsg >/dev/null 2>&1; then
  # Keep Minecraft's empty bootstrap surface behind the fullscreen launcher.
  # Both commands affect future windows and are registered before the surface
  # exists. A sway-PID stamp avoids accumulating rules across game launches.
  SWAY_RULE_STAMP="/tmp/mcbedrock-sway-handoff-rule-v2.${SWAY_PID:-unknown}"
  if [ ! -e "$SWAY_RULE_STAMP" ]; then
    if swaymsg 'no_focus [app_id="mcpelauncher-client"]' >/dev/null 2>&1 &&
       swaymsg 'for_window [app_id="mcpelauncher-client"] border none, fullscreen disable' >/dev/null 2>&1; then
      : >"$SWAY_RULE_STAMP"
    fi
  fi

  sway_game_is_fullscreen() {
    if command -v jq >/dev/null 2>&1; then
      swaymsg -t get_tree -r 2>/dev/null |
        jq -e 'any(.. | objects; .app_id? == "mcpelauncher-client" and .fullscreen_mode == 1)' \
          >/dev/null 2>&1
    else
      # Older minimal Sway images may lack jq. A successful targeted command
      # plus a compositor round trip is the best available confirmation.
      swaymsg '[app_id="mcpelauncher-client"] fullscreen enable' >/dev/null 2>&1 || return 1
      sleep 0.2
    fi
  }

  # Keep polling after the surface maps. The first swap-interval request occurs
  # at Minecraft's initial presentation point on the pinned 1.16 client. Only
  # then focus/fullscreen the game and remove the Launching overlay.
  (
    attempts=0
    while [ "$attempts" -lt 1200 ]; do
      if swaymsg -t get_tree -r 2>/dev/null |
         grep -q '"app_id"[[:space:]]*:[[:space:]]*"mcpelauncher-client"'; then
        handoff_ready=0
        [ -z "${MCPE_MENU_HANDOFF_PID:-}" ] && handoff_ready=1
        grep -q 'Swap interval requested=' "$LOG" 2>/dev/null && handoff_ready=1
        if [ "$handoff_ready" = 1 ]; then
          swaymsg '[app_id="mcpelauncher-client"] focus, border none, fullscreen enable' >/dev/null 2>&1
        fi
        if [ "$handoff_ready" = 1 ] && sway_game_is_fullscreen; then
          if [ -n "${MCPE_MENU_HANDOFF_PID:-}" ]; then
            kill "$MCPE_MENU_HANDOFF_PID" 2>/dev/null || true
          fi
          exit 0
        fi
      fi
      attempts=$((attempts + 1))
      sleep 0.1
    done
  ) 9>&- &
  HANDOFF_WATCH_PID=$!
elif [ -n "${MCPE_MENU_HANDOFF_PID:-}" ]; then
  # Direct KMS needs the display itself, so it cannot overlap the menu surface.
  kill "$MCPE_MENU_HANDOFF_PID" 2>/dev/null || true
fi
# Run in the background so the startup watchdog has something to supervise. A
# hang before the first frame used to leave the device frozen with no frontend
# and no log (issue #2, seen on the 64-bit path but equally possible here).
if [ "${MCPE_32BIT_TEE_LOG:-0}" = 1 ]; then
  (
    set -o pipefail
    $RUN_PREFIX "$BIN" -dg "$GAMEDIR/versions/$MCVER" ${ARGS:-} 2>&1 | tee -a "$LOG"
  ) &
else
  $RUN_PREFIX "$BIN" -dg "$GAMEDIR/versions/$MCVER" ${ARGS:-} >>"$LOG" 2>&1 &
fi
LAUNCH_PID=$!
mcpe_watchdog_start "$LAUNCH_PID" "$LOG"
wait "$LAUNCH_PID"
status="$?"
LAUNCH_PID=""
mcpe_watchdog_stop

# PortMaster's pm_finish owns controller-helper finalization in the parent.
echo "--- exit: $status ---"
exit "$status"
