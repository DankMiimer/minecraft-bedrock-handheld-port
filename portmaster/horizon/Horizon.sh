#!/bin/bash
# ==============================================================================
# Horizon (Rust Edition, Java 26.3) — cross-CFW PortMaster launcher (aarch64)
#
# Combines the measured Knulli (RG34XX-SP), ROCKNIX/Sway (RG DS), and muOS
# (H700) launch paths using PortMaster's controlfolder / CFW discovery.
# ==============================================================================

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
PM_DIR="$(printf '\120\157\162\164\115\141\163\164\145\162')"

pm_payload_score() {
  local root="$1" score=0 marker
  [ -d "$root" ] || { printf '0\n'; return; }
  for marker in runtimes libs funcs.txt device_info.txt PortMaster.sh; do
    [ -e "$root/$marker" ] && score=$((score + 1))
  done
  printf '%s\n' "$score"
}

controlfolder=""
for cf in "/opt/system/Tools/$PM_DIR" "/opt/tools/$PM_DIR" \
          "$XDG_DATA_HOME/$PM_DIR" "/userdata/system/.local/share/$PM_DIR" \
          "/storage/roms/ports/$PM_DIR" "/roms/ports/$PM_DIR" \
          "/roms/tools/$PM_DIR" "/roms2/tools/$PM_DIR" \
          "/mnt/mmc/MUOS/$PM_DIR" "/mnt/sdcard/MUOS/$PM_DIR" \
          "/mnt/mmc/ROMS/Ports/$PM_DIR" "/mnt/sdcard/ROMS/Ports/$PM_DIR"; do
  if [ -f "$cf/control.txt" ]; then
    controlfolder="$cf"
    source "$cf/control.txt" 2>/dev/null || true
    if [ -n "${controlfolder:-}" ] && [ "$controlfolder" != "$cf" ] &&
       [ -d "$controlfolder" ] &&
       [ "$(pm_payload_score "$controlfolder")" -gt "$(pm_payload_score "$cf")" ]; then
      :
    else
      controlfolder="$cf"
    fi
    [ -f "$controlfolder/device_info.txt" ] && source "$controlfolder/device_info.txt" 2>/dev/null || true
    [ -n "${CFW_NAME:-}" ] && [ -f "$controlfolder/mod_${CFW_NAME}.txt" ] && source "$controlfolder/mod_${CFW_NAME}.txt" 2>/dev/null || true
    break
  fi
done

if type get_controls >/dev/null 2>&1; then
  get_controls 2>/dev/null || true
fi

PORT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -d "$PORT_DIR/horizon" ]; then
  GAME_DIR="$PORT_DIR/horizon"
elif [ -n "${directory:-}" ] && [ -d "/$directory/ports/horizon" ]; then
  GAME_DIR="/$directory/ports/horizon"
else
  GAME_DIR="$PORT_DIR/horizon"
fi
BIN_DIR="${GAME_DIR}/bin"
LIBS_DIR="${GAME_DIR}/libs"
LOG_FILE="${GAME_DIR}/launch.log"

HORIZON_PRESENT_ENV=()
if [ -r "${GAME_DIR}/h700-present/launch.sh" ]; then
  # shellcheck disable=SC1091
  source "${GAME_DIR}/h700-present/launch.sh"
fi

cd "${GAME_DIR}" || exit 1
exec > "${LOG_FILE}" 2>&1

# ---- record kernel knobs so they can be restored on exit ---------------------
KNOBS="/tmp/horizon-knobs.$$"
: > "$KNOBS"
record() { [ -w "$1" ] && printf '%s\t%s\n' "$1" "$(cat "$1" 2>/dev/null)" >> "$KNOBS"; }
for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do record "$f"; done
GPU_DEVFREQ=""
for df in /sys/class/devfreq/*gpu* /sys/devices/platform/soc/*.gpu/devfreq/*; do
  [ -d "$df" ] && [ -w "$df/max_freq" ] && { GPU_DEVFREQ="$df"; break; }
done
[ -n "$GPU_DEVFREQ" ] && { record "$GPU_DEVFREQ/min_freq"; record "$GPU_DEVFREQ/max_freq"; }
for f in /proc/irq/[0-9]*/smp_affinity; do record "$f"; done
record /proc/sys/vm/swappiness
record /proc/sys/vm/min_free_kbytes

SWAY_MODE=0
PLACE_PID=""
if pidof sway >/dev/null 2>&1; then
  SWAY_MODE=1
fi

restore_knobs() {
  [ -n "$PLACE_PID" ] && kill "$PLACE_PID" 2>/dev/null || true
  if [ -f "$KNOBS" ]; then
    while IFS="$(printf '\t')" read -r path value; do
      [ -n "$value" ] && echo "$value" > "$path" 2>/dev/null
    done < "$KNOBS"
    rm -f "$KNOBS"
    echo "Kernel knobs restored."
  fi
}
trap restore_knobs EXIT

# ---- display geometry --------------------------------------------------------
if [ -z "${DISPLAY_WIDTH:-}" ] || [ -z "${DISPLAY_HEIGHT:-}" ]; then
  if [ "$SWAY_MODE" = 1 ] && [ "${DEVICE_NAME:-}" = "RG DS" ]; then
    FB_W=640
    FB_H=480
  elif [ -r /sys/class/graphics/fb0/modes ]; then
    FB_MODE="$(head -n 1 /sys/class/graphics/fb0/modes 2>/dev/null | sed -E 's/^[^:]*:([0-9]+)x([0-9]+).*/\1 \2/')"
    read -r FB_W FB_H <<< "$FB_MODE"
  fi
  if { [ -z "${FB_W:-}" ] || [ -z "${FB_H:-}" ]; } && [ -r /sys/class/graphics/fb0/virtual_size ]; then
    IFS=',' read -r FB_W FB_H < /sys/class/graphics/fb0/virtual_size
    [ "${FB_H:-0}" -ge 480 ] && FB_H=480
  fi
  DISPLAY_WIDTH="${DISPLAY_WIDTH:-${FB_W:-720}}"
  DISPLAY_HEIGHT="${DISPLAY_HEIGHT:-${FB_H:-480}}"
fi
WIDTH="${DISPLAY_WIDTH}"
HEIGHT="${DISPLAY_HEIGHT}"

# ---- performance knobs (skipped on Sway/ROCKNIX unless requested) ------------
if [ "$SWAY_MODE" = 0 ] || [ "${HORIZON_TUNE_KERNEL:-0}" = 1 ]; then
  if declare -F horizon_h700_power_budget >/dev/null; then
    horizon_h700_power_budget
  fi
  for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    [ -w "$gov" ] && echo performance > "$gov" 2>/dev/null
  done
  if [ -n "$GPU_DEVFREQ" ]; then
    MAX_GPU_FREQ="$(tr ' ' '\n' < "$GPU_DEVFREQ/available_frequencies" 2>/dev/null | sort -n | tail -n 1)"
    if [ -n "$MAX_GPU_FREQ" ]; then
      echo "$MAX_GPU_FREQ" > "$GPU_DEVFREQ/max_freq" 2>/dev/null
      echo "$MAX_GPU_FREQ" > "$GPU_DEVFREQ/min_freq" 2>/dev/null
    fi
  fi
  for f in /proc/irq/[0-9]*/smp_affinity; do echo f > "$f" 2>/dev/null; done
  sync
  echo 0 > /proc/sys/vm/swappiness 2>/dev/null
  echo 3 > /proc/sys/vm/drop_caches 2>/dev/null
  echo 32768 > /proc/sys/vm/min_free_kbytes 2>/dev/null
fi

echo "========================================================"
echo "Starting Horizon (Rust Edition, Java 26.3)"
echo "Launch time    : $(date)"
echo "Game directory : ${GAME_DIR}"
echo "CFW / device   : ${CFW_NAME:-?} / ${DEVICE_NAME:-?}"
echo "Display        : ${WIDTH}x${HEIGHT} (sway=${SWAY_MODE})"
echo "GPU devfreq    : ${GPU_DEVFREQ:-none} -> ${MAX_GPU_FREQ:-unchanged}"
echo "========================================================"

chmod +x "${BIN_DIR}/horizon-client" "${BIN_DIR}/horizon-ctl" "${BIN_DIR}/horizon-prepare" 2>/dev/null || true

if [ ! -f "${GAME_DIR}/resources/asset-index.json" ] || [ ! -d "${GAME_DIR}/resources/assets" ]; then
  echo "ERROR: Minecraft 26.3 assets not found in ${GAME_DIR}/resources."
  echo "Run horizon-prepare or Install_Assets from a PC first."
  exit 1
fi

export MIMALLOC_PURGE_DELAY=0
export MIMALLOC_ARENA_RESERVE=0
export WESTON_DRM_PAGEFLIP_TIMEOUT=1
export WESTON_REPAINT_WINDOW=16

APP_LIBS=""
for lib in libasound.so.2 libudev.so.1; do
  [ -e "/usr/lib/$lib" ] || [ -e "/lib/$lib" ] || [ -e "/usr/lib/aarch64-linux-gnu/$lib" ] || APP_LIBS="${LIBS_DIR}"
done
[ -n "$APP_LIBS" ] && export LD_LIBRARY_PATH="${APP_LIBS}:${LD_LIBRARY_PATH:-/usr/lib:/lib}"
export WRAPPED_LIBRARY_PATH="${APP_LIBS}"

if [ -e "/usr/lib/libEGL.so.1" ] && [ "$SWAY_MODE" = 1 ]; then
  export CRUSTY_LIBEGL="/usr/lib/libEGL.so.1"
else
  export CRUSTY_LIBEGL="/usr/lib/libEGL.so"
fi
export CRUSTY_LIBSDL="/usr/lib/libSDL2.so"
export CRUSTY_SHOW_CURSOR=0

if [ -f "${GAME_DIR}/launch.env" ]; then
  echo "Loading ${GAME_DIR}/launch.env"
  set -a
  # shellcheck disable=SC1091
  . "${GAME_DIR}/launch.env"
  set +a
fi

# Controller mapping for gilrs: bind measured label-by-printed-face maps strictly
# to their matching controller identity; fall back to PortMaster's sdl_controllerconfig.
HORIZON_PAD_MAP_RG34XXSP="19000000010000000100000000010000,Anbernic RG34XX-SP Controller,a:b0,b:b1,y:b2,x:b3,leftshoulder:b4,rightshoulder:b5,back:b6,start:b7,guide:b8,leftstick:b9,lefttrigger:b10,righttrigger:b11,rightstick:b12,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"
HORIZON_PAD_MAP_RGDS="190000004b4800000111000000010000,retrogame_joypad,a:b1,b:b0,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,back:b8,start:b9,guide:b10,leftstick:b11,rightstick:b12,dpup:b13,dpdown:b14,dpleft:b15,dpright:b16,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"
input_has_name() {
  local wanted="$1"
  grep -Fxq "N: Name=\"$wanted\"" /proc/bus/input/devices 2>/dev/null && return 0
  local n
  for n in /sys/class/input/event*/device/name; do
    [ -r "$n" ] && [ "$(cat "$n" 2>/dev/null)" = "$wanted" ] && return 0
  done
  return 1
}
if [ -n "${HORIZON_PAD_MAP:-}" ]; then
  export SDL_GAMECONTROLLERCONFIG="$HORIZON_PAD_MAP"
elif input_has_name "Anbernic RG34XX-SP Controller"; then
  export SDL_GAMECONTROLLERCONFIG="$HORIZON_PAD_MAP_RG34XXSP"
elif [ "$SWAY_MODE" = 1 ] && input_has_name "retrogame_joypad"; then
  export SDL_GAMECONTROLLERCONFIG="$HORIZON_PAD_MAP_RGDS"
elif [ -n "${sdl_controllerconfig:-}" ]; then
  export SDL_GAMECONTROLLERCONFIG="$sdl_controllerconfig"
fi

export WGPU_BACKEND="${HORIZON_WGPU_BACKEND:-gl}"
export WGPU_POWER_PREF=low
export HORIZON_GPU_CULL=all
export HORIZON_NO_DISCORD=1
[ "${HORIZON_AUDIO:-1}" = "0" ] && export HORIZON_NO_AUDIO=1

# Point PipeWire to the real socket before westonwrap overrides XDG_RUNTIME_DIR.
if [ "$SWAY_MODE" = 1 ]; then
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/var/run/0-runtime-dir}"
  export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
  export SWAYSOCK="${SWAYSOCK:-${XDG_RUNTIME_DIR}/sway-ipc.0.sock}"
fi
for d in "${PIPEWIRE_RUNTIME_DIR:-}" "${XDG_RUNTIME_DIR:-}" /run/pipewire /var/run /run; do
  [ -n "$d" ] && [ -S "$d/pipewire-0" ] && { export PIPEWIRE_RUNTIME_DIR="$d"; break; }
done
echo "PipeWire       : ${PIPEWIRE_RUNTIME_DIR:-not found} (audio ${HORIZON_NO_AUDIO:+off}${HORIZON_NO_AUDIO:-on})"

# Crusty's background post-effects thread lacks a usable GL context and aborts
# 3-10 s after world load. Move spectator chains aside unless explicitly kept.
PE_DIR="${GAME_DIR}/resources/assets/minecraft/post_effect"
PE_OFF="${GAME_DIR}/resources/post_effect-disabled"
for n in creeper spider invert; do
  if [ "${HORIZON_KEEP_SPECTATOR_CHAINS:-0}" = "1" ]; then
    [ -f "$PE_OFF/$n.json" ] && mv -f "$PE_OFF/$n.json" "$PE_DIR/"
  elif [ -f "$PE_DIR/$n.json" ]; then
    mkdir -p "$PE_OFF" && mv -f "$PE_DIR/$n.json" "$PE_OFF/" && echo "Spectator chain $n.json moved aside"
  fi
done

HZ_ARGS=(--game-dir "${GAME_DIR}" --home "${GAME_DIR}" --resources "${GAME_DIR}/resources"
         --width "${WIDTH}" --height "${HEIGHT}" --fullscreen)
HZ_SOCK="${HORIZON_CONTROL:-/tmp/horizon-control.sock}"
if [ "${HORIZON_CTL:-0}" = "1" ] || [ "$SWAY_MODE" = 1 ]; then
  HZ_ARGS+=(--control-socket "$HZ_SOCK")
fi

# On Bifrost/Sway (RG DS), disabling section-sides reduces GL draw-call overhead.
if [ "$SWAY_MODE" = 1 ] && [ "${HORIZON_SECTION_SIDES:-off}" = "off" ] && [ -x "${BIN_DIR}/horizon-ctl" ]; then
  (
    for i in $(seq 1 240); do
      pidof horizon-client >/dev/null || { sleep 0.5; continue; }
      if "${BIN_DIR}/horizon-ctl" --socket "$HZ_SOCK" --timeout 3 section-sides off >/dev/null 2>&1; then
        echo "Section sides  : off (applied after ${i}x0.5 s)"
        exit 0
      fi
      sleep 0.5
    done
  ) &
fi

# On multi-panel Sway (RG DS), place Horizon onto the configured top output.
if [ "$SWAY_MODE" = 1 ] && command -v swaymsg >/dev/null 2>&1; then
  OUTPUT="${HORIZON_OUTPUT:-DSI-2}"
  (
    for i in $(seq 1 480); do
      pid=$(pidof horizon-client)
      if [ -n "$pid" ] &&
         swaymsg "[pid=${pid}] move window to output ${OUTPUT}, focus, fullscreen enable" >/dev/null 2>&1; then
        echo "Window placed on ${OUTPUT} after ${i}x0.5 s"
        exit 0
      fi
      sleep 0.5
    done
  ) &
  PLACE_PID=$!
fi

weston_runtime="weston_pkg_0.2"
weston_dir=/tmp/weston
weston_squashfs=""
if [ -f "${LIBS_DIR}/${weston_runtime}.squashfs" ]; then
  weston_squashfs="${LIBS_DIR}/${weston_runtime}.squashfs"
elif [ -n "$controlfolder" ] && [ -f "$controlfolder/libs/${weston_runtime}.squashfs" ]; then
  weston_squashfs="$controlfolder/libs/${weston_runtime}.squashfs"
fi

if [ -z "$weston_squashfs" ]; then
  echo "ERROR: ${weston_runtime}.squashfs not found. Install or update PortMaster runtimes."
  exit 1
fi

echo "Weston runtime : ${weston_squashfs}"
$ESUDO mkdir -p "${weston_dir}"
[[ "${PM_CAN_MOUNT:-Y}" != "N" ]] && $ESUDO umount "${weston_dir}" 2>/dev/null
$ESUDO mount -o loop "${weston_squashfs}" "${weston_dir}"

mkdir -p /tmp/weston_runtime
chmod 700 /tmp/weston_runtime 2>/dev/null || true

GFX_MODE="${HORIZON_GFX_MODE:-crusty_x11egl}"
WESTON_BACKEND="${HORIZON_WESTON_BACKEND:-headless}"
WESTON_RENDERER="${HORIZON_WESTON_RENDERER:-noop}"
export HORIZON_SUBMIT_THREAD="${HORIZON_SUBMIT_THREAD:-0}"
echo "Weston         : ${WESTON_BACKEND}/${WESTON_RENDERER}/${GFX_MODE} (Xwayland)"

if command -v pm_platform_helper >/dev/null 2>&1; then
  pm_platform_helper "${BIN_DIR}/horizon-client" >/dev/null 2>&1 || true
fi

$ESUDO env WRAPPED_LIBRARY_PATH="${APP_LIBS}" CRUSTY_SHOW_CURSOR=0 HORIZON_SUBMIT_THREAD="${HORIZON_SUBMIT_THREAD}" \
  "${weston_dir}/westonwrap.sh" "${WESTON_BACKEND}" "${WESTON_RENDERER}" kiosk "${GFX_MODE}" \
  env "${HORIZON_PRESENT_ENV[@]}" WAYLAND_DISPLAY= XDG_SESSION_TYPE="x11" HORIZON_SUBMIT_THREAD="${HORIZON_SUBMIT_THREAD}" \
  "${BIN_DIR}/horizon-client" "${HZ_ARGS[@]}"
STATUS=$?
echo "Horizon exited with code: ${STATUS}"

$ESUDO "${weston_dir}/westonwrap.sh" cleanup
[[ "${PM_CAN_MOUNT:-Y}" != "N" ]] && $ESUDO umount "${weston_dir}" 2>/dev/null

[ -n "$(type -t pm_finish)" ] && pm_finish
printf "\033c" > /dev/tty0 2>/dev/null || true
exit ${STATUS}
