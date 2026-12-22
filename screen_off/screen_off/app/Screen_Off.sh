#!/bin/bash
# ==============================================================================
# Tool: Screen Off / Screen Saver for R36H (playOS)
# Description: Turns off LCD backlight to preserve display and save battery
#              while keeping CPU, downloads, and network connections active.
# Author: playOS Tools Suite
# Archetype: Archetype 3 (One-Shot Interactive)
# ==============================================================================

# Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

print_msg() {
    if [ -t 0 ]; then
        echo -e "$1"
    fi
}

# 0. Fast-Path: Turn off backlight immediately (no flicker), then delegate
#    wake/governor handling to auto_screen_off_daemon.py via SIGUSR1.
DAEMON_PID=$(pgrep -f "auto_screen_off_daemon.py" | head -n 1)
if [ -n "$DAEMON_PID" ]; then
    for b_path in /sys/class/backlight/*; do
        if [ -d "$b_path" ] && [ -w "$b_path/brightness" ]; then
            echo 0 > "$b_path/brightness" 2>/dev/null || true
            break
        fi
    done
    if [ ! -t 0 ] && [ -w /dev/tty1 ]; then
        printf '\033[3J\033[2J\033[H\033[?25l' > /dev/tty1 2>/dev/null || true
    fi
    kill -USR1 "$DAEMON_PID" 2>/dev/null && {
        print_msg "[✓] สั่งปิดหน้าจอผ่าน Auto Screen Off Daemon แล้ว"
        exit 0
    }
fi

# 1. Locate backlight controller and read current brightness
BACKLIGHT_DIR=""
SAVED_BRIGHTNESS=100

for b_path in /sys/class/backlight/*; do
    if [ -d "$b_path" ] && [ -w "$b_path/brightness" ]; then
        BACKLIGHT_DIR="$b_path"
        break
    fi
done

if [ -n "$BACKLIGHT_DIR" ]; then
    VAL=$(cat "$BACKLIGHT_DIR/brightness" 2>/dev/null)
    if [ -n "$VAL" ] && [ "$VAL" -gt 0 ] 2>/dev/null; then
        SAVED_BRIGHTNESS="$VAL"
    else
        MAX_VAL=$(cat "$BACKLIGHT_DIR/max_brightness" 2>/dev/null)
        if [ -n "$MAX_VAL" ] && [ "$MAX_VAL" -gt 0 ] 2>/dev/null; then
            SAVED_BRIGHTNESS="$MAX_VAL"
        else
            SAVED_BRIGHTNESS=100
        fi
    fi
fi

# 2. CPU Governor Power-Saving & Safety Restore
GOVERNOR_STATE_FILE="/run/screen_off_governor.state"
SAVED_GOVERNORS=""

discover_governor_paths() {
    local candidates=""
    local seen=""
    local p real

    for p in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
        [ -e "$p" ] && candidates="$candidates $p"
    done
    if [ -z "$candidates" ]; then
        for p in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
            [ -e "$p" ] && candidates="$candidates $p"
        done
    fi

    for p in $candidates; do
        real=$(readlink -f "$p" 2>/dev/null || echo "$p")
        if [ -w "$real" ] && [[ " $seen " != *" $real "* ]]; then
            seen="$seen $real"
            echo "$real"
        fi
    done
}

pick_target_governor() {
    local gov_path="$1"
    local avail_file="$(dirname "$gov_path")/scaling_available_governors"
    local avail=""
    [ -r "$avail_file" ] && avail=$(cat "$avail_file" 2>/dev/null)
    for g in conservative schedutil powersave; do
        if [[ " $avail " == *" $g "* ]]; then
            echo "$g"
            return 0
        fi
    done
    return 1
}

set_powersave_governor() {
    local paths gov_path target current tmp_state
    paths=$(discover_governor_paths)
    [ -z "$paths" ] && return

    # Preserve existing state file if already created (e.g. by daemon)
    if [ ! -s "$GOVERNOR_STATE_FILE" ]; then
        tmp_state="${GOVERNOR_STATE_FILE}.tmp.$$"
        : > "$tmp_state" 2>/dev/null || true
        for gov_path in $paths; do
            target=$(pick_target_governor "$gov_path") || continue
            current=$(cat "$gov_path" 2>/dev/null)
            if [ -n "$current" ] && [ "$current" != "$target" ]; then
                echo "${gov_path}=${current}" >> "$tmp_state" 2>/dev/null || true
                SAVED_GOVERNORS="${SAVED_GOVERNORS}${gov_path}=${current}"$'\n'
            fi
        done
        if [ -s "$tmp_state" ]; then
            mv -f "$tmp_state" "$GOVERNOR_STATE_FILE" 2>/dev/null || rm -f "$tmp_state" 2>/dev/null
        else
            rm -f "$tmp_state" 2>/dev/null
        fi
    fi

    for gov_path in $paths; do
        target=$(pick_target_governor "$gov_path") || continue
        echo "$target" > "$gov_path" 2>/dev/null || true
    done
}

restore_governor() {
    local line gov_path orig_gov
    if [ -s "$GOVERNOR_STATE_FILE" ]; then
        while IFS='=' read -r gov_path orig_gov; do
            if [ -n "$gov_path" ] && [ -n "$orig_gov" ] && [ -w "$gov_path" ]; then
                echo "$orig_gov" > "$gov_path" 2>/dev/null || true
            fi
        done < "$GOVERNOR_STATE_FILE"
        rm -f "$GOVERNOR_STATE_FILE" 2>/dev/null || true
    elif [ -n "$SAVED_GOVERNORS" ]; then
        while IFS='=' read -r gov_path orig_gov; do
            if [ -n "$gov_path" ] && [ -n "$orig_gov" ] && [ -w "$gov_path" ]; then
                echo "$orig_gov" > "$gov_path" 2>/dev/null || true
            fi
        done <<< "$SAVED_GOVERNORS"
    fi
    SAVED_GOVERNORS=""
}

RESTORED=0
INPUT_PIDS=""

restore_screen() {
    if [ "$RESTORED" -eq 1 ]; then
        return
    fi
    RESTORED=1

    # Terminate background input watchers if still active
    if [ -n "$INPUT_PIDS" ]; then
        kill -9 $INPUT_PIDS 2>/dev/null || true
    fi

    # Restore CPU governor and backlight immediately (no fb0/blank panel re-init lag)
    restore_governor

    # Clear tty1 text/cursor when launched from playfe
    if [ ! -t 0 ] && [ -w /dev/tty1 ]; then
        printf '\033[3J\033[2J\033[H\033[?25l' > /dev/tty1 2>/dev/null || true
    fi

    if [ -n "$BACKLIGHT_DIR" ] && [ -w "$BACKLIGHT_DIR/brightness" ]; then
        echo "$SAVED_BRIGHTNESS" > "$BACKLIGHT_DIR/brightness" 2>/dev/null || true
    fi

    print_msg "\n[✓] หน้าจอเปิดแล้ว"
}
trap restore_screen EXIT INT TERM HUP

# 3. Clear terminal (if interactive) or blank tty1 text & cursor (if playfe)
if [ -t 0 ]; then
    clear 2>/dev/null || true
elif [ -w /dev/tty1 ]; then
    printf '\033[3J\033[2J\033[H\033[?25l' > /dev/tty1 2>/dev/null || true
fi

# 4. Turn off screen (Backlight = 0 & CPU governor powersave)
if [ -n "$BACKLIGHT_DIR" ] && [ -w "$BACKLIGHT_DIR/brightness" ]; then
    echo 0 > "$BACKLIGHT_DIR/brightness" 2>/dev/null || true
fi

set_powersave_governor

# Debounce 0.8s so releasing the launch button in playOS does not immediately wake the screen
sleep 0.8

# 5. Dual-Input Listener: Python stdlib evdev (EV_KEY press only) + Fallback
INPUT_PIDS=""

# 5.1 Keyboard / TTY listener (only when running interactively on a real TTY, e.g. SSH)
if [ -t 0 ]; then
    (
        read -s -n 1 -r 2>/dev/null || sleep 86400
    ) &
    INPUT_PIDS="$INPUT_PIDS $!"
fi

# 5.2 Python stdlib /dev/input/event* watcher (wakes ONLY on real button press, ignores analog drift & key-release)
PYTHON_WATCHER_STARTED=0
if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import glob, os, select, signal, struct, sys, time

def handle_exit(sig, frame):
    sys.exit(0)

signal.signal(signal.SIGINT, handle_exit)
signal.signal(signal.SIGTERM, handle_exit)
try:
    signal.signal(signal.SIGHUP, handle_exit)
except Exception:
    pass

fds = []
for p in sorted(glob.glob("/dev/input/event*")):
    try:
        fds.append(os.open(p, os.O_RDONLY | os.O_NONBLOCK))
    except Exception:
        pass

if not fds:
    time.sleep(86400)
    sys.exit(0)

# Drain any buffered events from before/during debounce
for fd in fds:
    while True:
        r, _, _ = select.select([fd], [], [], 0)
        if not r:
            break
        try:
            if not os.read(fd, 24):
                break
        except Exception:
            break

# Wait for EV_KEY press (type=1, val=1), D-Pad HAT (type=3, code 16/17), or Analog >= 30% (|val|>=540)
while True:
    r, _, _ = select.select(fds, [], [])
    for fd in r:
        while True:
            try:
                data = os.read(fd, 24)
            except BlockingIOError:
                break
            except Exception:
                break
            if not data or len(data) < 24:
                break
            _, _, ev_type, ev_code, ev_val = struct.unpack("llHHi", data[:24])
            if (
                (ev_type == 1 and ev_val == 1)
                or (ev_type == 3 and ev_code in (16, 17) and ev_val != 0)
                or (ev_type == 3 and ev_code in (0, 1, 3, 4) and abs(ev_val) >= 540)
            ):
                sys.exit(0)
' 2>/dev/null &
    INPUT_PIDS="$INPUT_PIDS $!"
    PYTHON_WATCHER_STARTED=1
fi

# 5.3 Fallback dd listener ONLY if python3 is unavailable
if [ "$PYTHON_WATCHER_STARTED" -eq 0 ]; then
    for ev in /dev/input/event*; do
        if [ -r "$ev" ]; then
            ( dd if="$ev" of=/dev/null bs=24 count=1 2>/dev/null ) &
            INPUT_PIDS="$INPUT_PIDS $!"
        fi
    done
fi

# Wait for any input source to trigger
wait -n $INPUT_PIDS 2>/dev/null || sleep 2

# Cleanup and restore
kill -9 $INPUT_PIDS 2>/dev/null || true
restore_screen

exit 0
