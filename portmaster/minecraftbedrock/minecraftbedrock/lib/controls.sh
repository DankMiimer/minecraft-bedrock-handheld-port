#!/bin/bash
# SDL consumers share one database. The legacy evdev database is separate.

mcpe_has_input_device() {
  local expected="$1" ev_name
  if grep -Fxq "N: Name=\"$expected\"" "${MCPE_PROBE_ROOT:-}/proc/bus/input/devices" 2>/dev/null; then
    return 0
  fi
  for ev_name in "${MCPE_PROBE_ROOT:-}"/sys/class/input/event*/device/name; do
    [ -r "$ev_name" ] && [ "$(cat "$ev_name" 2>/dev/null)" = "$expected" ] && return 0
  done
  return 1
}

mcpe_sdl_mappings() { # ordered mapping lines; later entries override earlier ones
  local mapping expected_pad
  for mapping in "${GAMEDIR:?}"/controls/*.sdl.gamecontrollerdb.txt; do
    # This GPIO GUID is shared by unrelated pads. Measured Knulli H700 maps
    # belong only to the matching named controller, never to every H700 device.
    expected_pad=""
    case "$mapping" in
      */rg34xxsp.sdl.gamecontrollerdb.txt) expected_pad="Anbernic RG34XX-SP Controller" ;;
      */rg35xxh.sdl.gamecontrollerdb.txt)  expected_pad="Anbernic RG35XX-H Controller" ;;
    esac
    if [ -n "$expected_pad" ]; then
      [ "${MCPE_CFW:-}" = knulli ] && [ "${MCPE_HOST_PROFILE:-}" = h700 ] || continue
      mcpe_has_input_device "$expected_pad" || continue
    fi
    [ -f "$mapping" ] && cat "$mapping"
  done
  if [ -n "${sdl_controllerconfig:-}" ]; then
    printf '%s\n' "$sdl_controllerconfig"
  elif [ "${MCPE_CONTROLS_PREPARED:-0}" != 1 ] && [ -n "${SDL_GAMECONTROLLERCONFIG:-}" ]; then
    printf '%s\n' "$SDL_GAMECONTROLLERCONFIG"
  elif [ "${MCPE_CONTROLS_PREPARED:-0}" != 1 ] && [ -r "${SDL_GAMECONTROLLERCONFIG_FILE:-}" ]; then
    cat "$SDL_GAMECONTROLLERCONFIG_FILE"
  fi
  mapping="${GAMEDIR}/config/controller-overrides.sdl.txt"
  [ ! -f "$mapping" ] || cat "$mapping"
  return 0
}

mcpe_prepare_controls() {
  local effective
  effective="$(mcpe_sdl_mappings | awk 'NF && $1 !~ /^#/ { sub(/\r$/, ""); print }')" || return 1
  # Keep PortMaster's original mapping separate from the merged environment.
  # Repeated calls must not accumulate fallback mappings.
  if [ "${MCPE_CONTROLS_PREPARED:-0}" != 1 ]; then
    if [ -z "${sdl_controllerconfig:-}" ]; then
      sdl_controllerconfig="${SDL_GAMECONTROLLERCONFIG:-}"
      if [ -z "$sdl_controllerconfig" ] && [ -r "${SDL_GAMECONTROLLERCONFIG_FILE:-}" ]; then
        sdl_controllerconfig="$(cat "$SDL_GAMECONTROLLERCONFIG_FILE")"
      fi
    fi
    export sdl_controllerconfig
  fi
  export SDL_GAMECONTROLLERCONFIG="$effective"
  export MCPE_CONTROLLER_MAPPING_FILE="$GAMEDIR/config/effective-sdl-gamecontrollerdb.txt"
  mkdir -p "$GAMEDIR/config" || return 1
  (umask 077; printf '%s\n' "$effective" >"$MCPE_CONTROLLER_MAPPING_FILE.tmp") &&
    mv -f "$MCPE_CONTROLLER_MAPPING_FILE.tmp" "$MCPE_CONTROLLER_MAPPING_FILE" || return 1
  export SDL_GAMECONTROLLERCONFIG_FILE="$MCPE_CONTROLLER_MAPPING_FILE"
  export MCPE_CONTROLLER_MAPPING_SOURCE="fallback+portmaster+user"
  export MCPE_CONTROLS_PREPARED=1
}
