#!/bin/bash
# Edition-aware, checksummed, atomic updater/installer (schema 2).
set -u
UPDATER_SCHEMA=2
UPDATE_REPO="${MCPE_UPDATE_REPO:-DankMiimer/minecraft-bedrock-handheld-port}"
INDEX_URL="${MCPE_RELEASE_INDEX_URL:-https://raw.githubusercontent.com/$UPDATE_REPO/main/release-index.json}"

show_msg() {
  echo "$*"
  if ! pidof sway >/dev/null 2>&1 && [ -w /dev/tty1 ]; then
    { clear; echo; echo "  ===== MINECRAFT BEDROCK UPDATE ====="; printf '  %s\n' "$@"; echo; } >/dev/tty1 2>/dev/null
    sleep 4
  fi
}

fail() { show_msg "Update failed:" "$*"; exit 1; }

GAMEDIR="${MCPE_GAMEDIR:-$(cd "$(dirname "$0")" && pwd)}"
[ -f "$GAMEDIR/lib/common.sh" ] || fail "common runtime helper is missing"
# shellcheck disable=SC1091
source "$GAMEDIR/lib/common.sh"
mcpe_load_edition "$GAMEDIR/edition.json" || fail "invalid current edition manifest"

TARGET_EDITION="${MCPE_UPDATE_TARGET_EDITION:-$MCPE_EDITION_ID}"
case "$TARGET_EDITION" in
  minecraftbedrock.standard) TARGET_PAYLOAD=minecraftbedrock; TARGET_ENTRY="Minecraft Bedrock.sh"; MUTABLE_SET=bedrock ;;
  minecraftbedrock.rgds) TARGET_PAYLOAD=minecraftbedrock-rgds; TARGET_ENTRY="Minecraft Bedrock RGDS.sh"; MUTABLE_SET=bedrock ;;
  horizon.aarch64) TARGET_PAYLOAD=horizon; TARGET_ENTRY="Horizon.sh"; MUTABLE_SET=horizon ;;
  *) fail "unknown target edition: $TARGET_EDITION" ;;
esac

TARGET_DIR="$(dirname "$GAMEDIR")/$TARGET_PAYLOAD"
if [ "$TARGET_EDITION" = "$MCPE_EDITION_ID" ]; then TARGET_DIR="$GAMEDIR"; fi
command -v python3 >/dev/null 2>&1 || fail "Python 3 is required to update the port"
if [ "${1:-}" != --locked ]; then
  # A single lock covers legacy migration, download, activation and recovery.
  exec python3 "$GAMEDIR/update_transaction.py" run "$TARGET_DIR" "$0"
fi
CHANNEL_FILE="$TARGET_DIR/config/update_channel"
settings_channel() {
  local settings="$1/config/settings.cfg"
  [ -f "$settings" ] || return 1
  sed -n 's/^update_channel=//p' "$settings" | tail -1
}
if [ -n "${MCPE_UPDATE_CHANNEL:-}" ]; then
  CHANNEL="$MCPE_UPDATE_CHANNEL"
elif [ -s "$CHANNEL_FILE" ]; then
  CHANNEL="$(cat "$CHANNEL_FILE")"
elif [ "$TARGET_EDITION" = "$MCPE_EDITION_ID" ]; then
  CHANNEL="$(settings_channel "$TARGET_DIR" || echo stable)"
else
  # A newly installed edition starts on stable. Its channel is independent
  # from whichever edition initiated the install.
  CHANNEL=stable
fi
case "$CHANNEL" in stable|testing) ;; *) fail "invalid update channel: $CHANNEL" ;; esac

# Legacy 1.x packages kept user data inside the code directory. Complete that
# independently recoverable migration before moving any code so the rollback
# tree and the replacement payload can both point at the same shared data.
# This is deliberately separate from the code swap transaction below.
if [ "$TARGET_EDITION" = "$MCPE_EDITION_ID" ] && [ "$TARGET_DIR" = "$GAMEDIR" ]; then
  [ -f "$GAMEDIR/lib/migrate_data.sh" ] || fail "shared-data migration helper is missing"
  # shellcheck disable=SC1091
  source "$GAMEDIR/lib/migrate_data.sh" || fail "could not load shared-data migration helper"
  mcpe_migrate_shared_data || fail "shared-data migration failed; code was not changed"
fi

PARENT="$(dirname "$TARGET_DIR")"
WORK="$(mktemp -d "$PARENT/.${TARGET_PAYLOAD}.update-XXXXXX")" || fail "cannot create update staging directory"
trap 'rm -rf -- "$WORK"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

show_msg "Checking $TARGET_EDITION ($CHANNEL)..."
mcpe_fetch "$INDEX_URL" "$WORK/release-index.json" || fail "could not download the release index; check WiFi"
# Keep stderr out of the value: it is eval'd, and on muOS python3 prints a
# sitecustomize warning on every run even when it succeeds.
SELECTED="$(python3 "$GAMEDIR/release_select.py" "$WORK/release-index.json" "$TARGET_EDITION" "$CHANNEL" 2>"$WORK/release_select.err")" || fail "$(cat "$WORK/release_select.err" 2>/dev/null)"
eval "$SELECTED"
[ "${RELEASE_MINIMUM_UPDATER:-99}" -le "$UPDATER_SCHEMA" ] || fail "this release requires a newer updater"

CURRENT="$(cat "$TARGET_DIR/PORT_VERSION" 2>/dev/null || echo none)"
if [ "$CURRENT" = "$RELEASE_VERSION" ]; then
  show_msg "$TARGET_EDITION is already $CURRENT ($CHANNEL)."
  exit 0
fi

show_msg "Downloading $RELEASE_ASSET" "$CURRENT -> $RELEASE_VERSION"
mcpe_fetch "$RELEASE_URL" "$WORK/update.zip" || fail "download failed"
[ "$(wc -c <"$WORK/update.zip" | tr -d ' ')" = "$RELEASE_SIZE" ] || fail "download size does not match the release index"
ACTUAL_HASH="$(mcpe_sha256 "$WORK/update.zip")" || fail "no SHA-256 implementation is available"
[ "$(printf '%s' "$ACTUAL_HASH" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$RELEASE_SHA256" | tr '[:upper:]' '[:lower:]')" ] || fail "download checksum does not match the release index"
unzip -t "$WORK/update.zip" >/dev/null 2>&1 || fail "downloaded archive is corrupt"
mcpe_archive_is_safe "$WORK/update.zip" || fail "archive contains an unsafe path"
mkdir "$WORK/extract" && unzip -q "$WORK/update.zip" -d "$WORK/extract" || fail "archive extraction failed"
[ -z "$(find "$WORK/extract" -type l -print -quit)" ] || fail "archive contains symbolic links"

NEW_PAYLOAD="$WORK/extract/ports/$TARGET_PAYLOAD"
[ -d "$NEW_PAYLOAD" ] || fail "archive does not contain ports/$TARGET_PAYLOAD"
[ -f "$NEW_PAYLOAD/edition.json" ] || fail "new payload has no edition manifest"
NEW_ID="$(mcpe_json_string "$NEW_PAYLOAD/edition.json" id)"
[ "$NEW_ID" = "$TARGET_EDITION" ] || fail "wrong-edition archive: expected $TARGET_EDITION, got $NEW_ID"
[ -f "$WORK/extract/ports/$TARGET_ENTRY" ] || fail "archive is missing $TARGET_ENTRY"

ENTRY_DIR="${MCPE_ENTRY_DIR:-$PARENT}"
# On filesystems without symlinks, migration attaches the shared directories
# as bind mounts. Detach only mounts proven to point at our shared data. The
# next launch reattaches them. The transaction refuses any remaining mounts.
if [ "$MUTABLE_SET" = bedrock ]; then
  source "$GAMEDIR/lib/migrate_data.sh" || fail "could not load shared-data migration helper"
  for root in "$TARGET_DIR" "$PARENT/.$(basename "$TARGET_DIR").rollback"; do
    for item in apk versions profiles backups; do
      path="$root/$item"
      mcpe_path_is_mountpoint "$path" || continue
      if [ -z "${MCPE_SHARED_ROOT:-}" ] || [ ! "$path" -ef "$MCPE_SHARED_ROOT/$item" ] ||
         ! mcpe_migration_privileged umount "$path"; then
        fail "could not detach the shared mount at $path"
      fi
    done
  done
fi

python3 "$GAMEDIR/update_transaction.py" install "$TARGET_DIR" "$ENTRY_DIR/$TARGET_ENTRY" \
  "$NEW_PAYLOAD" "$WORK/extract/ports/$TARGET_ENTRY" "$CHANNEL" "$WORK" \
  --mutable-set "$MUTABLE_SET" ||
  fail "could not activate the update. Relaunch to finish any pending recovery."

show_msg "$TARGET_EDITION installed: $RELEASE_VERSION ($CHANNEL)." \
         "Previous installation, if any, is retained at .$(basename "$TARGET_DIR").rollback." \
         "Shared APKs and worlds were not touched."
exit 0
