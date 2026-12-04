#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
find portmaster/minecraftbedrock portmaster/horizon scripts tests tools/ondevice-downloader \
  -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
python3 -m py_compile \
  portmaster/minecraftbedrock/minecraftbedrock/apkmeta.py \
  portmaster/minecraftbedrock/minecraftbedrock/apk_groups.py \
  portmaster/minecraftbedrock/minecraftbedrock/controller_diag.py \
  portmaster/minecraftbedrock/minecraftbedrock/release_select.py \
  portmaster/minecraftbedrock/minecraftbedrock/runtime_select.py \
  portmaster/minecraftbedrock/minecraftbedrock/version_env.py \
  portmaster/minecraftbedrock/minecraftbedrock/screenshot_watch.py \
  portmaster/minecraftbedrock/minecraftbedrock/failsafe_state.py \
  portmaster/minecraftbedrock/minecraftbedrock/migrate_version_metadata.py \
  portmaster/minecraftbedrock/minecraftbedrock/downloader/credentials.py \
  portmaster/minecraftbedrock/minecraftbedrock/downloader/deb_extract.py \
  portmaster/minecraftbedrock/minecraftbedrock/downloader/validate_download.py \
  scripts/build_releases.py scripts/gplay_catalog.py \
  scripts/update_gplay_version_catalog.py \
  scripts/build_portmaster_package.py scripts/check_client_requirements.py \
  tests/test_apkmeta.py tests/test_downloader.py \
  tests/test_release_builder.py tests/test_docs.py \
  tests/test_portability_contracts.py tests/test_downloader_policy.py \
  tests/test_failsafe.py \
  tests/test_screenshot_watch.py \
  tests/test_cfw_contracts.py \
  tests/test_failsafes.py \
  scripts/check_downloader_policy.py
for patch in source_release/*.patch; do git apply --recount --numstat "$patch" >/dev/null; done
bash tests/test_migration.sh
bash tests/test_performance.sh
bash tests/test_platform.sh
bash tests/test_selftest_runs.sh
bash tests/test_launcher_early_exit.sh
bash tests/test_message_reaches_player.sh
bash tests/test_abi.sh
bash tests/test_controls.sh
bash tests/test_graphics.sh
bash tests/test_sdl2_input.sh
bash tests/test_frame_metrics.sh
bash tests/test_sdl_launch.sh
bash tests/test_failsafe_apply.sh
bash tests/test_audio.sh
bash tests/test_message.sh
bash tests/test_redaction.sh
bash tests/test_watchdog.sh
bash tests/test_update.sh
python3 tests/test_apkmeta.py
python3 tests/test_capability_report.py
python3 tests/test_frame_summary.py
python3 tests/test_downloader.py
python3 tests/test_downloader_policy.py
python3 scripts/check_downloader_policy.py
python3 tests/test_version_selection.py
python3 tests/test_failsafe.py
python3 tests/test_failsafes.py
python3 tests/test_screenshot_watch.py
python3 tests/test_handheld_ui.py
python3 tests/test_docs.py
python3 tests/test_portability_contracts.py
python3 tests/test_cfw_contracts.py
python3 tests/test_release_builder.py
gcc -Wall -Wextra -Werror source_release/runtime/test_crusty_context_v1.c \
  -ldl -o /tmp/minecraftbedrock-test-context-v1
/tmp/minecraftbedrock-test-context-v1
echo "all host-side tests passed"
