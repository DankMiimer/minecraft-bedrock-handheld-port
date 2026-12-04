#!/bin/bash
# Trace on verified RAM storage, then export once after the client has exited.

mcpe_frame_metrics_begin() {
  MCPE_FRAME_METRICS_FINISHED=0
  [ "${MCPE_MEASURE_FPS:-0}" = 1 ] || return 0
  export MCPE_FRAME_METRICS_LIMIT="${MCPE_FRAME_METRICS_LIMIT:-3600}"
  [ -z "${MCPE_FRAME_METRICS:-}" ] || return 0
  local root
  for root in /tmp /dev/shm; do
    [ -d "$root" ] && [ -w "$root" ] || continue
    awk -v target="$root" '$2 == target && $3 == "tmpfs" { found=1 } END { exit !found }' /proc/mounts || continue
    MCPE_FRAME_METRICS="$(mktemp "$root/mcpe-frames.XXXXXX")" || continue
    export MCPE_FRAME_METRICS
    export MCPE_OWN_FRAME_TRACE="$MCPE_FRAME_METRICS"
    return 0
  done
  echo "Frame metrics disabled: no writable tmpfs was found."
}

mcpe_frame_metrics_finish() {
  [ "${MCPE_FRAME_METRICS_FINISHED:-0}" = 0 ] || return 0
  MCPE_FRAME_METRICS_FINISHED=1
  [ -n "${MCPE_FRAME_METRICS:-}" ] || return 0
  if [ -s "$MCPE_FRAME_METRICS" ]; then
    mkdir -p "$GAMEDIR/logs" || return 0
    python3 "$GAMEDIR/frame_summary.py" "$MCPE_FRAME_METRICS" \
      --out "$GAMEDIR/logs/frame-summary.json" || true
    cp "$MCPE_FRAME_METRICS" "$GAMEDIR/logs/last-frame-metrics.csv" 2>/dev/null || true
  fi
  if [ "${MCPE_OWN_FRAME_TRACE:-}" = "$MCPE_FRAME_METRICS" ]; then
    case "$MCPE_FRAME_METRICS" in /tmp/mcpe-frames.*|/dev/shm/mcpe-frames.*)
      rm -f -- "$MCPE_FRAME_METRICS" ;;
    esac
  fi
}
