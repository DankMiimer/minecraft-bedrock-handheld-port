#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PORTS="$TMP/ports"
CURRENT="$PORTS/minecraftbedrock"
ENTRY="$PORTS"
mkdir -p "$CURRENT/lib" "$CURRENT/config" "$CURRENT/logs" "$CURRENT/runtime" "$CURRENT/profiles"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/"{update_port.sh,update_transaction.py} "$CURRENT/"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/release_select.py" "$CURRENT/"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/common.sh" "$CURRENT/lib/"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/migrate_data.sh" "$CURRENT/lib/"
cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/edition.json" "$CURRENT/edition.json"
printf '1.6.1\n' >"$CURRENT/PORT_VERSION"
printf 'testing\n' >"$CURRENT/config/update_channel"
printf 'keep-config\n' >"$CURRENT/config/user.cfg"
printf 'keep-world\n' >"$CURRENT/profiles/world"
printf 'old-entry\n' >"$ENTRY/Minecraft Bedrock.sh"

make_asset() {
  local version="$1" edition="$2" destination="$3"
  local stage="$TMP/stage-$version" payload_name="${4:-minecraftbedrock}"
  local entry_name="${5:-Minecraft Bedrock.sh}" payload="$stage/ports/${4:-minecraftbedrock}"
  mkdir -p "$payload/"{lib,config}
  cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/"{release_select.py,update_port.sh,update_transaction.py} "$payload/"
  cp "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/"{common.sh,migrate_data.sh} "$payload/lib/"
  printf '{\n  "id": "%s",\n  "schema": 1,\n  "name": "test",\n  "payload": "%s",\n  "entrypoint": "%s",\n  "channel": "testing",\n  "shared_data": "minecraftbedrock-data",\n  "host_abis": ["aarch64"],\n  "updater_schema": 2\n}\n' \
    "$edition" "$payload_name" "$entry_name" >"$payload/edition.json"
  printf '%s\n' "$version" >"$payload/PORT_VERSION"
  printf 'new-%s\n' "$version" >"$payload/new.marker"
  printf 'package-default\n' >"$payload/config/default.cfg"
  printf '#!/bin/bash\n' >"$stage/ports/$entry_name"
  (cd "$stage" && zip -qr "$destination" .)
}

ASSET="$TMP/update.zip"
make_asset 2.0.0 minecraftbedrock.standard "$ASSET"
SIZE="$(wc -c <"$ASSET" | tr -d ' ')"
HASH="$(sha256sum "$ASSET" | awk '{print $1}')"
INDEX="$TMP/index.json"
printf '{"schema":2,"releases":[{"edition":"minecraftbedrock.standard","channel":"testing","version":"2.0.0","asset":"update.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n' \
  "$ASSET" "$HASH" "$SIZE" >"$INDEX"
MCPE_RELEASE_INDEX_URL="file://$INDEX" MCPE_GAMEDIR="$CURRENT" MCPE_ENTRY_DIR="$ENTRY" \
  bash "$CURRENT/update_port.sh"
[ "$(cat "$CURRENT/new.marker")" = new-2.0.0 ]
[ "$(cat "$CURRENT/config/user.cfg")" = keep-config ]
[ "$(cat "$CURRENT/config/default.cfg")" = package-default ]
[ "$(cat "$PORTS/minecraftbedrock-data/profiles/world")" = keep-world ]
[ -L "$CURRENT/profiles" ]
[ -d "$PORTS/.minecraftbedrock.rollback" ]
[ -L "$PORTS/.minecraftbedrock.rollback/profiles" ]
[ "$(cat "$PORTS/.minecraftbedrock.rollback/config/user.cfg")" = keep-config ]

# A wrong-edition archive must be rejected before any swap.
WRONG="$TMP/wrong.zip"
make_asset 3.0.0 minecraftbedrock.rgds "$WRONG"
WSIZE="$(wc -c <"$WRONG" | tr -d ' ')"; WHASH="$(sha256sum "$WRONG" | awk '{print $1}')"
printf '{"schema":2,"releases":[{"edition":"minecraftbedrock.standard","channel":"testing","version":"3.0.0","asset":"wrong.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n' \
  "$WRONG" "$WHASH" "$WSIZE" >"$INDEX"
if MCPE_RELEASE_INDEX_URL="file://$INDEX" MCPE_GAMEDIR="$CURRENT" MCPE_ENTRY_DIR="$ENTRY" \
   bash "$CURRENT/update_port.sh"; then
  echo "wrong-edition update unexpectedly succeeded" >&2; exit 1
fi
[ "$(cat "$CURRENT/new.marker")" = new-2.0.0 ]

# Inject host-only failures in the real update process. The fixtures use a
# package-supplied config directory, which triggers the original loss case.
mkdir "$TMP/faults" "$TMP/bin"
cat >"$TMP/faults/sitecustomize.py" <<'PY'
import os
from pathlib import Path
import shutil

fault = os.environ.get("UPDATE_TEST_FAULT")
copytree = shutil.copytree
rename = Path.rename
replace = os.replace


def fault_copytree(src, dst, *args, **kwargs):
    if fault == "config-copy" and Path(src).name == "config":
        (Path(dst) / "partial-copy").write_text("incomplete")
        raise OSError("simulated settings write failure")
    return copytree(src, dst, *args, **kwargs)


def fault_rename(src, dst):
    result = rename(src, dst)
    name = Path(dst).name
    interrupted = (
        (fault == "after-old-payload" and name == "previous-payload")
        or (fault == "after-new-payload" and name in ("minecraftbedrock", "horizon") and "extract" in src.parts)
        or (fault == "after-older-rollback" and name == "older-rollback")
    )
    if interrupted:
        os._exit(82)
    return result


def fault_replace(src, dst, *args, **kwargs):
    is_entry = Path(dst).name in ("Minecraft Bedrock.sh", "Minecraft Bedrock RGDS.sh", "Horizon.sh")
    if fault == "entry-write" and is_entry:
        raise OSError("simulated entrypoint rename failure")
    result = replace(src, dst, *args, **kwargs)
    if fault == "after-entry" and is_entry:
        os._exit(82)
    return result


shutil.copytree = fault_copytree
Path.rename = fault_rename
os.replace = fault_replace
PY
cat >"$TMP/bin/uname" <<'SH'
#!/bin/sh
[ "${1:-}" = -m ] && { echo aarch64; exit 0; }
exec /usr/bin/uname "$@"
SH
chmod +x "$TMP/bin/uname"

NEXT="$TMP/next.zip"
make_asset 2.1.0 minecraftbedrock.standard "$NEXT"
NEXT_SIZE="$(wc -c <"$NEXT" | tr -d ' ')"; NEXT_HASH="$(sha256sum "$NEXT" | awk '{print $1}')"
printf '{"schema":2,"releases":[{"edition":"minecraftbedrock.standard","channel":"testing","version":"2.1.0","asset":"next.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n' \
  "$NEXT" "$NEXT_HASH" "$NEXT_SIZE" >"$INDEX"

PENDING="$PORTS/.minecraftbedrock.update-pending"
check_state() {
  local version="$1"
  [ "$(cat "$CURRENT/PORT_VERSION")" = "$version" ]
  [ "$(cat "$CURRENT/config/user.cfg")" = keep-config ]
  [ "$(cat "$PORTS/minecraftbedrock-data/profiles/world")" = keep-world ]
  [ -L "$CURRENT/profiles" ]
  [ ! -e "$PENDING" ]
}

attempt_update() {
  MCPE_RELEASE_INDEX_URL="file://$INDEX" MCPE_GAMEDIR="$CURRENT" MCPE_ENTRY_DIR="$ENTRY" \
    UPDATE_TEST_FAULT="$1" PYTHONPATH="$TMP/faults" bash "$CURRENT/update_port.sh"
}

attempt_update config-copy && { echo "failed copy unexpectedly succeeded" >&2; exit 1; }
check_state 2.0.0
[ ! -e "$CURRENT/config/partial-copy" ]
[ "$(cat "$PORTS/.minecraftbedrock.rollback/PORT_VERSION")" = 1.6.1 ]

printf '#!/bin/bash\n# previous entry\n' >"$ENTRY/Minecraft Bedrock.sh"
attempt_update entry-write && { echo "failed entrypoint write unexpectedly succeeded" >&2; exit 1; }
check_state 2.0.0
grep -Fxq '# previous entry' "$ENTRY/Minecraft Bedrock.sh"

for fault in after-old-payload after-new-payload after-entry after-older-rollback; do
  # Simulate the old launcher whose contents must be restored on rollback.
  printf '#!/bin/bash\n# previous entry\n' >"$ENTRY/Minecraft Bedrock.sh"
  chmod 750 "$ENTRY/Minecraft Bedrock.sh"
  attempt_update "$fault" && { echo "interruption unexpectedly succeeded" >&2; exit 1; }
  [ -d "$PENDING" ]
  if [ "$fault" = after-old-payload ]; then
    [ ! -e "$CURRENT" ]
    # Execute the normal discovery path even though the payload directory is
    # absent. The test payload itself has no game or menu runtime.
    PATH="$TMP/bin:$PATH" MCPE_ENTRY_DIR_OVERRIDE="$ENTRY" MCPE_MENU=0 \
      bash "$ROOT/portmaster/minecraftbedrock/Minecraft Bedrock.sh" >"$TMP/relaunch.log" 2>&1 || true
    grep -Fq 'Restored minecraftbedrock after an interrupted update.' "$TMP/relaunch.log"
  else
    python3 "$PENDING/recover.py" recover "$CURRENT"
  fi
  if [ "$fault" = after-older-rollback ]; then
    check_state 2.1.0
    [ "$(cat "$PORTS/.minecraftbedrock.rollback/PORT_VERSION")" = 2.0.0 ]
    continue
  fi
  check_state 2.0.0
  grep -Fxq '# previous entry' "$ENTRY/Minecraft Bedrock.sh"
  [ "$(stat -c %a "$ENTRY/Minecraft Bedrock.sh")" = 750 ]
done

# A second updater must respect the first updater's lock.
(
  flock -n 8
  attempt_update '' && { echo "concurrent updater unexpectedly acquired the lock" >&2; exit 1; }
  exit 0
) 8>"$PORTS/.minecraftbedrock.update-lock"
check_state 2.1.0

# An interrupted first RGDS install has no previous payload or entrypoint.
# Recover it from its installed entrypoint, then retry from Standard.
RGDS_ZIP="$TMP/rgds.zip"
RGDS_PAYLOAD="$PORTS/minecraftbedrock-rgds"
RGDS_ENTRY="$ENTRY/Minecraft Bedrock RGDS.sh"
RGDS_PENDING="$PORTS/.minecraftbedrock-rgds.update-pending"
make_asset 2.2.0 minecraftbedrock.rgds "$RGDS_ZIP" minecraftbedrock-rgds 'Minecraft Bedrock RGDS.sh'
RGDS_SIZE="$(wc -c <"$RGDS_ZIP" | tr -d ' ')"; RGDS_HASH="$(sha256sum "$RGDS_ZIP" | awk '{print $1}')"
printf '{"schema":2,"releases":[{"edition":"minecraftbedrock.rgds","channel":"testing","version":"2.2.0","asset":"rgds.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n' \
  "$RGDS_ZIP" "$RGDS_HASH" "$RGDS_SIZE" >"$INDEX"
MCPE_UPDATE_TARGET_EDITION=minecraftbedrock.rgds MCPE_UPDATE_CHANNEL=testing attempt_update after-entry &&
  { echo "interrupted first RGDS install unexpectedly succeeded" >&2; exit 1; }
[ -f "$RGDS_ENTRY" ] && [ -d "$RGDS_PENDING" ]
cp "$ROOT/bottomscreen/release/Minecraft Bedrock RGDS.sh" "$RGDS_ENTRY"
bash "$RGDS_ENTRY" >"$TMP/rgds-relaunch.log" 2>&1 || true
grep -Fq 'Restored minecraftbedrock-rgds after an interrupted update.' "$TMP/rgds-relaunch.log"
[ ! -e "$RGDS_ENTRY" ] && [ ! -e "$RGDS_PAYLOAD" ] && [ ! -e "$RGDS_PENDING" ]
MCPE_UPDATE_TARGET_EDITION=minecraftbedrock.rgds MCPE_UPDATE_CHANNEL=testing attempt_update ''
[ "$(cat "$RGDS_PAYLOAD/PORT_VERSION")" = 2.2.0 ]
[ -x "$RGDS_ENTRY" ] && [ ! -e "$RGDS_PENDING" ]
check_state 2.1.0
# Horizon edition install, upgrade preserving resources/saves, and interrupted recovery
HZ_ZIP1="$TMP/horizon-1.zip"
HZ_ZIP2="$TMP/horizon-2.zip"
HZ_PAYLOAD="$PORTS/horizon"
HZ_ENTRY="$ENTRY/Horizon.sh"
HZ_PENDING="$PORTS/.horizon.update-pending"
make_horizon_asset() {
  local version="$1" destination="$2"
  local stage="$TMP/hz-stage-$version"
  local payload="$stage/ports/horizon"
  mkdir -p "$payload/"{bin,h700-present,config}
  cp "$ROOT/portmaster/horizon/horizon/edition.json" "$payload/edition.json"
  printf '%s\n' "$version" >"$payload/PORT_VERSION"
  printf '#!/bin/sh\necho hz-%s\n' "$version" >"$payload/bin/horizon-client"
  printf 'horizon-%s\n' "$version" >"$payload/marker.txt"
  printf '#!/bin/bash\n# horizon %s\n' "$version" >"$stage/ports/Horizon.sh"
  (cd "$stage" && zip -qr "$destination" .)
}
make_horizon_asset 2.1.0 "$HZ_ZIP1"
make_horizon_asset 2.2.0 "$HZ_ZIP2"
HZ1_SIZE="$(wc -c <"$HZ_ZIP1" | tr -d ' ')"; HZ1_HASH="$(sha256sum "$HZ_ZIP1" | awk '{print $1}')"
printf '{"schema":2,"releases":[{"edition":"horizon.aarch64","channel":"testing","version":"2.1.0","asset":"horizon-1.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n'   "$HZ_ZIP1" "$HZ1_HASH" "$HZ1_SIZE" >"$INDEX"
MCPE_UPDATE_TARGET_EDITION=horizon.aarch64 MCPE_UPDATE_CHANNEL=testing attempt_update ''
[ "$(cat "$HZ_PAYLOAD/PORT_VERSION")" = 2.1.0 ]
[ -x "$HZ_ENTRY" ] && [ ! -e "$HZ_PENDING" ]

# Populate user-owned Horizon resources, saves, and configs; verify upgrade + recovery preserve them.
mkdir -p "$HZ_PAYLOAD/resources/assets" "$HZ_PAYLOAD/saves/TestWorld"
printf 'keep-asset\n' >"$HZ_PAYLOAD/resources/assets/dummy.txt"
printf 'keep-save\n' >"$HZ_PAYLOAD/saves/TestWorld/data.bin"
printf 'sky:false\n' >"$HZ_PAYLOAD/horizon-graphics.txt"
HZ2_SIZE="$(wc -c <"$HZ_ZIP2" | tr -d ' ')"; HZ2_HASH="$(sha256sum "$HZ_ZIP2" | awk '{print $1}')"
printf '{"schema":2,"releases":[{"edition":"horizon.aarch64","channel":"testing","version":"2.2.0","asset":"horizon-2.zip","url":"file://%s","sha256":"%s","size":%s,"minimum_updater":2}]}\n'   "$HZ_ZIP2" "$HZ2_HASH" "$HZ2_SIZE" >"$INDEX"
MCPE_UPDATE_TARGET_EDITION=horizon.aarch64 MCPE_UPDATE_CHANNEL=testing attempt_update after-new-payload &&
  { echo "interrupted Horizon update unexpectedly succeeded" >&2; exit 1; }
[ -d "$HZ_PENDING" ]
python3 "$HZ_PENDING/recover.py" recover "$HZ_PAYLOAD"
[ "$(cat "$HZ_PAYLOAD/PORT_VERSION")" = 2.1.0 ]
[ "$(cat "$HZ_PAYLOAD/resources/assets/dummy.txt")" = keep-asset ]
[ "$(cat "$HZ_PAYLOAD/saves/TestWorld/data.bin")" = keep-save ]
[ "$(cat "$HZ_PAYLOAD/horizon-graphics.txt")" = sky:false ]
MCPE_UPDATE_TARGET_EDITION=horizon.aarch64 MCPE_UPDATE_CHANNEL=testing attempt_update ''
[ "$(cat "$HZ_PAYLOAD/PORT_VERSION")" = 2.2.0 ]
[ "$(cat "$HZ_PAYLOAD/resources/assets/dummy.txt")" = keep-asset ]
[ "$(cat "$HZ_PAYLOAD/saves/TestWorld/data.bin")" = keep-save ]
[ "$(cat "$HZ_PAYLOAD/horizon-graphics.txt")" = sky:false ]

echo "updater tests passed"
