#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
c++ -std=c++11 -Wall -Wextra -Werror -I"$ROOT/source_release/runtime" \
  "$ROOT/tests/native/test_frame_metrics.cpp" -o "$TEMP/test-frame-metrics"
"$TEMP/test-frame-metrics" "$TEMP/frames.csv"
echo "bounded frame metrics tests passed"
