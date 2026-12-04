#!/usr/bin/env bash
# Sourced by the RG34XX-SP Horizon launcher before Weston or EGL opens the framebuffer.
HORIZON_PRESENT_ENV=()

horizon_h700_present() {
    local presenter="$GAME_DIR/h700-present"
    local geometry result

    [[ "${HORIZON_ASYNC_FBDEV:-1}" == 1 && "${CFW_NAME:-}" == knulli &&
       "${DEVICE_NAME:-}" == RG34XX-SP &&
       "${HORIZON_GFX_MODE:-crusty_x11egl}" == crusty_x11egl &&
       "${HORIZON_WESTON_BACKEND:-headless}" == headless &&
       "${HORIZON_WESTON_RENDERER:-noop}" == noop ]] || return 0
    [[ -x "$presenter/fbdev-probe" && -r "$presenter/horizon-audit.so" &&
       "$presenter" != *[[:space:]:]* ]] || return 0
    geometry="$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null)" || return 0

    if [[ "${HORIZON_ASYNC_FBDEV_ACTIVE:-0}" == 1 ]]; then
        [[ "$geometry" == 720,1920 ]] || return 0
        export HORIZON_SUBMIT_THREAD=0
        HORIZON_PRESENT_ENV=(
            "LD_AUDIT=$presenter/horizon-audit.so"
            HORIZON_TEST_FB_FLIPS=1 ANDROID_FBDEV=/dev/fb0
            UA_FB_FLIP=host UA_FB_BUFFERS=4 UA_FB_QUEUE= UA_FB_TRACE=0
            UA_RENDER_SIZE= UA_RENDER_SCALE= UA_RENDER_RAM=
        )
        return 0
    fi

    [[ "$geometry" == 720,960 ]] || return 0
    if "$presenter/fbdev-probe" --with-pages 4 \
        env HORIZON_ASYNC_FBDEV_ACTIVE=1 bash "$0" "$@" \
        > "$GAME_DIR/presentation.log" 2>&1; then
        exit 0
    else
        result=$?
    fi
    (( result < 128 )) || exit "$result"

    printf 'The asynchronous launcher exited unsuccessfully. Starting with the standard presenter.\n' \
        >> "$GAME_DIR/presentation.log"
}

# Called after the main launcher has installed its kernel-knob restore trap.
horizon_h700_power_budget() {
    (( ${#HORIZON_PRESENT_ENV[@]} > 0 )) || return 0
    local policy=/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq
    local limit="${HORIZON_H700_CPU_MAX_KHZ:-1320000}"
    local current

    case "$limit" in
        1320000|1416000) ;;
        *) return 0 ;;
    esac
    [[ -w "$policy" ]] || return 0
    current="$(cat "$policy" 2>/dev/null)" || return 0
    [[ "$current" =~ ^[0-9]+$ ]] && (( current > limit )) || return 0

    record "$policy"
    if printf '%s\n' "$limit" > "$policy"; then
        printf 'H700 CPU ceiling: %s kHz (restored to %s kHz on exit)\n' "$limit" "$current"
    fi
}

horizon_h700_present "$@"
