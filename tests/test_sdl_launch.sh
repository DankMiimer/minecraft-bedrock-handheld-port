#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d)"
RUNNING=""
trap 'if [ -n "$RUNNING" ]; then kill "$RUNNING" 2>/dev/null || true; fi; rm -rf "$TEMP"' EXIT
GAME="$TEMP/game"
PROFILE="$TEMP/profile"
mkdir -p "$GAME"/{lib,config,logs,controls,bin32,bin-sdl3} "$GAME/versions/test/lib/"{armeabi-v7a,arm64-v8a}
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/"*.sh "$GAME/lib/"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/run_bedrock32.sh" "$GAME/"
touch "$GAME/versions/test/lib/armeabi-v7a/libminecraftpe.so" "$GAME/versions/test/lib/arm64-v8a/libminecraftpe.so"
cat >"$GAME/bin32/mcpelauncher-client" <<'CLIENT'
#!/bin/bash
printf '%s\n' "$HOME" "$XDG_DATA_HOME" "$LD_LIBRARY_PATH" "$SDL_GAMECONTROLLERCONFIG" >"$GAMEDIR/observed"
echo $$ >"$GAMEDIR/client-pid"
if [ "${TEST_HOLD:-0}" = 1 ]; then exec sleep 30; fi
exit 0
CLIENT
cp "$GAME/bin32/mcpelauncher-client" "$GAME/bin-sdl3/"
chmod +x "$GAME/bin32/mcpelauncher-client" "$GAME/bin-sdl3/mcpelauncher-client"
mkdir -p "$TEMP/user-home/.local/share/mcpelauncher"
echo preserve >"$TEMP/user-home/.local/share/mcpelauncher/sentinel"
export GAMEDIR="$GAME" MCVER_OVERRIDE=test MCPE_DATA_ROOT_OVERRIDE="$PROFILE"
export HOME="$TEMP/user-home" MCPE_SDL_VIDEODRIVER=x11 MCPE_PERFORMANCE_MODE=0
export MCPE_MEASURE_FPS=0 MCPE_INSTANCE_LOCK="$TEMP/instance.lock"
export sdl_controllerconfig=$'first,pad,a:b1,\nsecond,pad,b:b2,'
for abi in armhf arm64; do
  MCPE_SDL_CLIENT_ABI="$abi" bash "$GAME/run_bedrock32.sh" >"$TEMP/$abi.log" 2>&1
  [ "$(head -1 "$GAME/observed")" = "$PROFILE/home" ]
  grep -Fxq 'second,pad,b:b2,' "$GAME/observed"
  [ "$(cat "$TEMP/user-home/.local/share/mcpelauncher/sentinel")" = preserve ]
  [ ! -L "$TEMP/user-home/.local/share/mcpelauncher" ]
  [ -s "$GAME/logs/runtime-$abi.env" ]
done
! sed -n '3p' "$GAME/observed" | grep -q '/usr/lib32'

# Terminating the launcher must release only its own live client.
rm -f "$GAME/client-pid"
TEST_HOLD=1 MCPE_SDL_CLIENT_ABI=arm64 bash "$GAME/run_bedrock32.sh" >"$TEMP/held.log" 2>&1 &
RUNNING=$!
for _ in $(seq 1 50); do
  [ -s "$GAME/client-pid" ] && kill -0 "$(cat "$GAME/client-pid")" 2>/dev/null && break
  sleep 0.1
done
child="$(cat "$GAME/client-pid")"
kill -TERM "$RUNNING"
wait "$RUNNING" && { echo "terminated SDL launcher returned success" >&2; exit 1; }
RUNNING=""
! kill -0 "$child" 2>/dev/null
echo "SDL launch ABI, storage and shutdown tests passed"
