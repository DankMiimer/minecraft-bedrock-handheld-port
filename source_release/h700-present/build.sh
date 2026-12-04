#!/usr/bin/env bash
# vendor/ comes from Producdevity/portmaster-unity-toolkit, 6a243dc6eb41396efbe9e42bd9b31ebec747f3ca (MIT).
set -euo pipefail
cd -- "$(dirname -- "$0")"
compiler="${CC:-aarch64-linux-gnu-gcc}"
"$compiler" -O2 -Wall -Wextra -Werror -Wl,--export-dynamic fbdev-probe.c -o fbdev-probe -pthread -ldl
"$compiler" -O2 -Wall -Wextra -Werror -fPIC -Dioctl=horizon_fb_ioctl -c vendor/fbdev.c -o fbdev-arm64.o
"$compiler" -O2 -Wall -Wextra -Werror -fPIC -shared -Wl,-z,defs -Ivendor -o horizon-audit.so horizon_audit.c fbdev-arm64.o -pthread -ldl
