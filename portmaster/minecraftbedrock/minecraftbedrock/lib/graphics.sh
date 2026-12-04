#!/bin/bash
# Pure backend policy shared by launch and self-test. Discovery is platform.sh.

mcpe_video_driver() { # resolved backend [explicit driver]
  local driver="${2:-$1}"
  case "$driver" in
    mali|wayland|kmsdrm|x11) printf '%s\n' "$driver" ;;
    *) return 1 ;;
  esac
}

mcpe_client_display_available() { # abi backend
  case "$1:$2" in
    arm64:mali|arm64:wayland|arm64:kmsdrm|arm64:x11|armhf:wayland|armhf:kmsdrm|armhf:x11) return 0 ;;
    *) return 1 ;;
  esac
}
