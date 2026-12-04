#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
source "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/controls.sh"
GAMEDIR="$TEMP/game with spaces"
mkdir -p "$GAMEDIR/controls" "$GAMEDIR/config"
printf '# fallback\nfallback,pad,a:b0,\n' >"$GAMEDIR/controls/test.sdl.gamecontrollerdb.txt"
printf 'never,evdev,a:b99,\n' >"$GAMEDIR/controls/test.gamecontrollerdb.txt"
printf 'user,pad,a:b4,\n' >"$GAMEDIR/config/controller-overrides.sdl.txt"
sdl_controllerconfig=$'first,pad,a:b1,\nsecond,pad,b:b2,'
mcpe_prepare_controls
expected=$'fallback,pad,a:b0,\nfirst,pad,a:b1,\nsecond,pad,b:b2,\nuser,pad,a:b4,'
[ "$SDL_GAMECONTROLLERCONFIG" = "$expected" ]
[ "$(cat "$SDL_GAMECONTROLLERCONFIG_FILE")" = "$expected" ]
mcpe_prepare_controls
[ "$SDL_GAMECONTROLLERCONFIG" = "$expected" ]
printf 'user,pad,a:b5,\n' >"$GAMEDIR/config/controller-overrides.sdl.txt"
mcpe_prepare_controls
[ "${SDL_GAMECONTROLLERCONFIG##*$'\n'}" = 'user,pad,a:b5,' ]

# File-only PortMaster exports, including CRLF and comment filtering.
unset sdl_controllerconfig SDL_GAMECONTROLLERCONFIG MCPE_CONTROLS_PREPARED
printf '# firmware\nfile,pad,a:b6,\r\n' >"$TEMP/firmware.txt"
SDL_GAMECONTROLLERCONFIG_FILE="$TEMP/firmware.txt"
mcpe_prepare_controls
grep -Fxq 'file,pad,a:b6,' "$MCPE_CONTROLLER_MAPPING_FILE"
[ "$(cat "$TEMP/firmware.txt")" = $'# firmware\nfile,pad,a:b6,\r' ]

# Generic GPIO GUIDs must not acquire the RG34XX-SP layout on an unknown pad.
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/controls/rg34xxsp.sdl.gamecontrollerdb.txt" "$GAMEDIR/controls/"
MCPE_CFW=knulli MCPE_HOST_PROFILE=h700 MCPE_PROBE_ROOT="$TEMP/root"
mkdir -p "$MCPE_PROBE_ROOT/proc/bus/input"
printf 'N: Name="unrelated GPIO pad"\n' >"$MCPE_PROBE_ROOT/proc/bus/input/devices"
mcpe_prepare_controls
! grep -q 'Anbernic RG34XX-SP Controller' "$MCPE_CONTROLLER_MAPPING_FILE"
printf 'N: Name="Anbernic RG34XX-SP Controller"\n' >"$MCPE_PROBE_ROOT/proc/bus/input/devices"
mcpe_prepare_controls
grep -q 'Anbernic RG34XX-SP Controller' "$MCPE_CONTROLLER_MAPPING_FILE"
# The fallback must give the face buttons the roles Knulli's configgen gives
# them for ES launches, or a launch without its export swaps confirm and back.
line="$(grep 'Anbernic RG34XX-SP Controller' "$MCPE_CONTROLLER_MAPPING_FILE")"
for role in a:b4 b:b3 x:b5 y:b6; do
  case ",$line," in *",$role,"*) ;; *) echo "RG34XX-SP fallback lacks $role: $line" >&2; exit 1 ;; esac
done

# Issue #44: RG35XX-H on Knulli H700 shares the generic GPIO GUID with RG34XX-SP
# and must receive its own named SDL fallback when present, never on other pads.
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/controls/rg35xxh.sdl.gamecontrollerdb.txt" "$GAMEDIR/controls/"
mcpe_prepare_controls
! grep -q 'Anbernic RG35XX-H Controller' "$MCPE_CONTROLLER_MAPPING_FILE"
printf 'N: Name="Anbernic RG35XX-H Controller"\n' >"$MCPE_PROBE_ROOT/proc/bus/input/devices"
mcpe_prepare_controls
grep -q 'Anbernic RG35XX-H Controller' "$MCPE_CONTROLLER_MAPPING_FILE"
! grep -q 'Anbernic RG34XX-SP Controller' "$MCPE_CONTROLLER_MAPPING_FILE"
line35h="$(grep 'Anbernic RG35XX-H Controller' "$MCPE_CONTROLLER_MAPPING_FILE")"
for role in a:b4 b:b3 x:b5 y:b6; do
  case ",$line35h," in *",$role,"*) ;; *) echo "RG35XX-H fallback lacks $role: $line35h" >&2; exit 1 ;; esac
done

# Empty firmware mappings are idempotent too.
unset sdl_controllerconfig SDL_GAMECONTROLLERCONFIG MCPE_CONTROLS_PREPARED
SDL_GAMECONTROLLERCONFIG_FILE="$TEMP/absent"
mcpe_prepare_controls
first="$SDL_GAMECONTROLLERCONFIG"
mcpe_prepare_controls
[ "$first" = "$SDL_GAMECONTROLLERCONFIG" ]
echo "controller mapping precedence tests passed"
