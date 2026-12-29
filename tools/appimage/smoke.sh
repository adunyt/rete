#!/usr/bin/env bash
set -euo pipefail

APP_ID=io.github.nanorele.Rete
SETTLE_SECONDS=10

appimage=$(realpath "${1:?usage: smoke.sh <path-to-AppImage>}")
work=$(mktemp -d)
background_pids=()
failed=0
detail=
app_pid=

cleanup() {
    for pid in "${background_pids[@]}"; do
        kill "$pid" 2>/dev/null || true
    done
    wait
    rm -rf "$work"
}
trap cleanup EXIT

export HOME="$work/home"
export XDG_RUNTIME_DIR="$work/runtime"
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

extract() {
    chmod +x "$appimage"
    (cd "$work" && "$appimage" --appimage-extract >/dev/null)
}

wait_for_socket() {
    for _ in $(seq 50); do
        [ -S "$1" ] && return 0
        sleep 0.2
    done
    return 1
}

# Takes env(1) arguments that select the display server.
start_app() {
    local log=$1
    shift
    env "$@" timeout 30 "$work/squashfs-root/AppRun" >"$log" 2>&1 &
    app_pid=$!
    background_pids+=("$app_pid")
    sleep "$SETTLE_SECONDS"

    if ! kill -0 "$app_pid" 2>/dev/null; then
        detail="app exited within ${SETTLE_SECONDS}s"
        tail -n 30 "$log" >&2
        return 1
    fi
}

check_libs() {
    local output missing
    if ! output=$(ldd "$work/squashfs-root/usr/bin/rete" 2>&1); then
        detail="ldd failed: $output"
        return 1
    fi
    missing=$(grep 'not found' <<<"$output" || true)
    if [ -n "$missing" ]; then
        detail=$missing
        return 1
    fi
    detail="$(wc -l <<<"$output") ldd entries, none missing"
}

check_x11() {
    Xvfb :99 -screen 0 1280x800x24 >"$work/xvfb.log" 2>&1 &
    background_pids+=($!)
    if ! wait_for_socket /tmp/.X11-unix/X99; then
        detail="Xvfb did not start"
        cat "$work/xvfb.log" >&2
        return 1
    fi

    start_app "$work/x11.log" -u WAYLAND_DISPLAY DISPLAY=:99 || return 1

    local window
    window=$(DISPLAY=:99 xwininfo -root -tree | grep -F "\"$APP_ID\"" | head -n 1 || true)
    kill "$app_pid" 2>/dev/null || true
    if [ -z "$window" ]; then
        detail="no top-level window with class $APP_ID"
        DISPLAY=:99 xwininfo -root -tree >&2
        return 1
    fi
    detail="alive after ${SETTLE_SECONDS}s, window: $(sed 's/^ *//' <<<"$window")"
}

check_wayland() {
    local socket=wayland-smoke log="$work/wayland.log"
    weston --backend=headless-backend.so --socket="$socket" --idle-time=0 >"$work/weston.log" 2>&1 &
    background_pids+=($!)
    if ! wait_for_socket "$XDG_RUNTIME_DIR/$socket"; then
        detail="weston did not start"
        cat "$work/weston.log" >&2
        return 1
    fi

    start_app "$log" -u DISPLAY WAYLAND_DISPLAY="$socket" WAYLAND_DEBUG=client || return 1
    kill "$app_pid" 2>/dev/null || true

    local app_id_line
    app_id_line=$(grep -F "set_app_id(\"$APP_ID\")" "$log" | head -n 1 || true)
    if [ -z "$app_id_line" ]; then
        detail="set_app_id(\"$APP_ID\") not sent"
        tail -n 30 "$log" >&2
        return 1
    fi

    # Cursor surfaces attach buffers too, so only the toplevel window's surface proves a rendered frame.
    local surface from_first_attach
    surface=$(sed -nE 's/.*get_xdg_surface\(new id xdg_surface[@#][0-9]+, wl_surface[@#]([0-9]+)\).*/\1/p' "$log" | head -n 1)
    from_first_attach=$(sed -n "/wl_surface[@#]${surface:-none}\.attach(wl_buffer[@#]/,\$p" "$log")
    if ! grep -q "wl_surface[@#]${surface}\.commit(" <<<"$from_first_attach"; then
        detail="no buffer attached and committed on the window surface"
        tail -n 30 "$log" >&2
        return 1
    fi
    detail="app_id set, frame committed: $(head -n 1 <<<"$from_first_attach" | sed 's/^.*-> *//')"
}

run_check() {
    local name=$1
    detail=
    if "check_$name"; then
        echo "PASS $name: $detail"
    else
        echo "FAIL $name: $detail"
        failed=1
    fi
}

extract
run_check libs
run_check x11
run_check wayland
exit "$failed"
