#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/portmaster/minecraftbedrock/minecraftbedrock/lib/graphics.sh"
for backend in mali wayland kmsdrm x11; do
  [ "$(mcpe_video_driver "$backend")" = "$backend" ]
done
! mcpe_video_driver none
! mcpe_video_driver unknown
! mcpe_video_driver kmsdrm bogus
[ "$(mcpe_video_driver none wayland)" = wayland ]
mcpe_client_display_available arm64 kmsdrm
mcpe_client_display_available armhf wayland
! mcpe_client_display_available armhf mali
! mcpe_client_display_available arm64 none
echo "graphics backend policy tests passed"
