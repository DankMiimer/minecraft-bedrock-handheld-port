#!/usr/bin/env python3
"""Add the H700 presentation hook to the known KNULLI Horizon wrapper."""
from pathlib import Path
import argparse

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("original", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
original = args.original.read_text(encoding="utf-8")

before_start = 'cd "${GAME_DIR}" || exit 1\n'
with_start = '''HORIZON_PRESENT_ENV=()
if [[ -r "${GAME_DIR}/h700-present/launch.sh" ]]; then
  source "${GAME_DIR}/h700-present/launch.sh"
fi

''' + before_start
before_env = '  env WAYLAND_DISPLAY= XDG_SESSION_TYPE="x11"'
with_env = '  env "${HORIZON_PRESENT_ENV[@]}" WAYLAND_DISPLAY= XDG_SESSION_TYPE="x11"'

before_governor = 'for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do\n'
with_governor = 'if declare -F horizon_h700_power_budget >/dev/null; then\n  horizon_h700_power_budget\nfi\n' + before_governor

for before, after in ((before_start, with_start), (before_env, with_env),
                      (before_governor, with_governor)):
    if original.count(before) != 1:
        parser.error("the launcher does not match the tested KNULLI wrapper")
    original = original.replace(before, after)
args.output.write_text(original, encoding="utf-8")
