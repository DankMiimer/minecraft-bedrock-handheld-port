#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
c++ -std=c++11 -Wall -Wextra -Werror -fPIC -shared \
  "$ROOT/tests/native/fake_sdl2.cpp" -o "$TEMP/fake-sdl2.so"
c++ -std=c++11 -Wall -Wextra -Werror -I"$ROOT/source_release/runtime" \
  "$ROOT/source_release/runtime/sdl2_gamepad_input.cpp" \
  "$ROOT/tests/native/test_sdl2_gamepad_input.cpp" -ldl -o "$TEMP/test-sdl2-input"
"$TEMP/test-sdl2-input" "$TEMP/fake-sdl2.so"
echo "SDL2 semantic input lifecycle tests passed"
