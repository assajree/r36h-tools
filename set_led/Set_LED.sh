#!/bin/bash
# ==============================================================================
# Tool: Set LED Manager v2.2 (R36H / playOS / ArkOS)
# Description: Zero-flicker embedded Python curses TUI (Classic dialog theme)
#              to switch the Power Indicator LED between Green/Blue (Default)
#              and Red (Night Mode), with automatic first-change OS backup
#              (/etc/set_led_backup/) and one-click Restore Original Backup.
# Archetype: Archetype 3 (One-Shot Interactive TUI Tool, Single-File Flat)
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# UI Language: 100% Pure ASCII English (Console Font Invariant)
# ==============================================================================

# 1. Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

# ------------------------------------------------------------------------------
# 2. Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
# ------------------------------------------------------------------------------
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""
GPTK_CONF="/tmp/set_led_keys.gptk"

cleanup() {
    rm -f "$GPTK_CONF" 2>/dev/null || true
    if [ -n "$GPTOKEYB_PID" ]; then
        kill -9 "$GPTOKEYB_PID" 2>/dev/null || true
    fi
    pkill -9 -f "gptokeyb" 2>/dev/null || true
    killall -9 gptokeyb 2>/dev/null || true

    if [ "$IS_SSH" -eq 0 ]; then
        printf "\033c\e[?25h" > /dev/tty1 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM HUP

if [ "$IS_SSH" -eq 0 ]; then
    for cand in "/opt/inttools/gptokeyb" "/usr/local/bin/gptokeyb" "$(command -v gptokeyb 2>/dev/null)"; do
        if [ -n "$cand" ] && [ -x "$cand" ]; then
            GPTOKEYB_BIN="$cand"
            break
        fi
    done

    if [ -n "$GPTOKEYB_BIN" ]; then
        chmod 666 /dev/uinput 2>/dev/null || true
        export SDL_GAMECONTROLLERCONFIG_FILE="/opt/inttools/gamecontrollerdb.txt"
        pkill -9 -f "gptokeyb" 2>/dev/null || true
        killall -9 gptokeyb 2>/dev/null || true
        sleep 0.1

        # Dynamic A/B Button Mapping (Priority 1: playfe.cfg, Priority 2: ES / Switch_AB)
        OK_BTN="b"
        BACK_BTN="a"
        if [ -f "/home/ark/.config/playfe/playfe.cfg" ]; then
            if grep -qiE '^swap_ab\s*=\s*(true|1)' "/home/ark/.config/playfe/playfe.cfg" 2>/dev/null; then
                OK_BTN="a"
                BACK_BTN="b"
            fi
        elif [ -f "/var/cache/Switch_AB" ] || grep -qi 'name="InvertButtons" value="true"' "/home/ark/.emulationstation/es_settings.cfg" 2>/dev/null; then
            OK_BTN="b"
            BACK_BTN="a"
        else
            OK_BTN="a"
            BACK_BTN="b"
        fi

        cat << EOF > "$GPTK_CONF"
up = up
down = down
left = left
right = right
$OK_BTN = enter
$BACK_BTN = esc
start = enter
select = esc
l1 = pageup
r1 = pagedown
EOF

        TARGET_NAME="$SCRIPT_NAME"
        case "$TARGET_NAME" in
            bash|sh|dash|"") TARGET_NAME="Set_LED.sh" ;;
        esac

        "$GPTOKEYB_BIN" "$TARGET_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
    fi

    TTY_DEV="/dev/tty1"
    printf "\033c\e[?25l" > /dev/tty1 2>/dev/null || true
    export TERM=linux
else
    TTY_DEV="/dev/tty"
fi

# Verify python3 binary
if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: 'python3' is not installed on this system." > "$TTY_DEV"
    sleep 3
    exit 1
fi

# ------------------------------------------------------------------------------
# 3. Zero-Flicker Embedded Python Curses TUI (Classic dialog Theme)
# ------------------------------------------------------------------------------
python3 - "$TTY_DEV" << 'PYEOF'
import curses
import json
import os
import re
import shutil
import subprocess
import sys
import threading

TTY_PATH = sys.argv[1] if len(sys.argv) > 1 else "/dev/tty"

GPIO_BASE = "/sys/class/gpio"
GPIO_LED = "/sys/class/gpio/gpio77"
FIX_LED = "/usr/local/bin/fix_power_led"
BATT_WARN = "/usr/local/bin/batt_life_warning.py"

BACKUP_DIR = "/etc/set_led_backup"
MANIFEST_PATH = os.path.join(BACKUP_DIR, "manifest.json")
FIX_ORIG = os.path.join(BACKUP_DIR, "fix_power_led.orig")
BATT_ORIG = os.path.join(BACKUP_DIR, "batt_life_warning.py.orig")


def has_backup():
    return os.path.isfile(MANIFEST_PATH)


def ensure_backup():
    """Backup original OS LED files & GPIO state once before first modification."""
    if has_backup():
        return False

    os.makedirs(BACKUP_DIR, exist_ok=True)
    gpio_existed = os.path.isdir(GPIO_LED)
    gpio_dir = ""
    gpio_val = ""

    if gpio_existed:
        try:
            with open(os.path.join(GPIO_LED, "direction"), "r", encoding="utf-8") as f:
                gpio_dir = f.read().strip()
        except Exception:
            pass
        try:
            with open(os.path.join(GPIO_LED, "value"), "r", encoding="utf-8") as f:
                gpio_val = f.read().strip()
        except Exception:
            pass

    fix_existed = os.path.isfile(FIX_LED)
    if fix_existed:
        shutil.copy2(FIX_LED, FIX_ORIG)

    batt_existed = os.path.isfile(BATT_WARN)
    if batt_existed:
        shutil.copy2(BATT_WARN, BATT_ORIG)

    manifest = {
        "gpio_existed": gpio_existed,
        "gpio_direction": gpio_dir,
        "gpio_value": gpio_val,
        "fix_existed": fix_existed,
        "batt_existed": batt_existed,
    }
    with open(MANIFEST_PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=2)
    try:
        os.sync()
    except Exception:
        pass
    return True


def read_led_status():
    gpio_val = ""
    val_path = os.path.join(GPIO_LED, "value")
    if os.path.exists(val_path):
        try:
            with open(val_path, "r", encoding="utf-8") as f:
                gpio_val = f.read().strip()
        except Exception:
            pass
    elif os.path.exists(FIX_LED):
        try:
            with open(FIX_LED, "r", encoding="utf-8") as f:
                if re.search(r"echo\s+1\s*>", f.read()):
                    gpio_val = "1"
                else:
                    gpio_val = "0"
        except Exception:
            pass

    if gpio_val == "1":
        return "red", "Red (Night Mode)"
    return "default", "Green/Blue (Default)"


def is_batt_led_active():
    try:
        res = subprocess.run(
            ["systemctl", "is-active", "--quiet", "batt_led"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )
        return res.returncode == 0
    except Exception:
        return False


class PersistWorker:
    """Single background thread to restart batt_led and sync without blocking UI."""

    def __init__(self):
        self._event = threading.Event()
        self._lock = threading.Lock()
        self._stop = False
        self._pending = False
        self.batt_active = is_batt_led_active()
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()

    def trigger(self):
        with self._lock:
            self._pending = True
        self._event.set()

    def _run(self):
        while True:
            self._event.wait()
            while True:
                with self._lock:
                    if not self._pending:
                        self._event.clear()
                        break
                    self._pending = False
                try:
                    subprocess.run(
                        ["systemctl", "restart", "batt_led"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=5,
                    )
                    self.batt_active = is_batt_led_active()
                except Exception:
                    pass
                try:
                    os.sync()
                except Exception:
                    pass
            if self._stop:
                break

    def shutdown(self, timeout=3.0):
        self._stop = True
        self._event.set()
        self._thread.join(timeout=timeout)


def apply_led_immediate(mode, worker):
    created_backup = False
    try:
        created_backup = ensure_backup()
    except Exception:
        pass

    target_val = "1" if mode == "red" else "0"
    suffix = "red" if mode == "red" else "green"

    # 1. Immediate GPIO 77 switch (0ms)
    try:
        if not os.path.isdir(GPIO_LED):
            with open(os.path.join(GPIO_BASE, "export"), "w", encoding="utf-8") as f:
                f.write("77\n")
    except Exception:
        pass
    try:
        with open(os.path.join(GPIO_LED, "direction"), "w", encoding="utf-8") as f:
            f.write("out\n")
        with open(os.path.join(GPIO_LED, "value"), "w", encoding="utf-8") as f:
            f.write(target_val + "\n")
    except Exception:
        pass

    # 2. Boot-time persistence: /usr/local/bin/fix_power_led
    fix_tpl = f"{FIX_LED}.{suffix}"
    try:
        if os.path.isfile(fix_tpl):
            shutil.copyfile(fix_tpl, FIX_LED)
        else:
            with open(FIX_LED, "w", encoding="utf-8", newline="\n") as f:
                f.write(
                    "#!/bin/bash\n"
                    "echo 77 > /sys/class/gpio/export 2>/dev/null || true\n"
                    "echo out > /sys/class/gpio/gpio77/direction 2>/dev/null || true\n"
                    f"echo {target_val} > /sys/class/gpio/gpio77/value 2>/dev/null || true\n"
                )
        os.chmod(FIX_LED, 0o755)
    except Exception:
        pass

    # 3. Runtime battery monitor template copy
    batt_tpl = f"{BATT_WARN}.{suffix}"
    try:
        if os.path.isfile(batt_tpl):
            shutil.copyfile(batt_tpl, BATT_WARN)
            os.chmod(BATT_WARN, 0o755)
    except Exception:
        pass

    # 4. Trigger non-blocking batt_led restart + sync
    worker.trigger()
    return created_backup


def restore_original_backup(worker):
    if not has_backup():
        return False, "No backup found yet."

    try:
        with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
            manifest = json.load(f)
    except Exception:
        return False, "Backup manifest is unreadable."

    # 1. Restore or remove fix_power_led
    try:
        if manifest.get("fix_existed") and os.path.isfile(FIX_ORIG):
            shutil.copy2(FIX_ORIG, FIX_LED)
            os.chmod(FIX_LED, 0o755)
        elif not manifest.get("fix_existed") and os.path.exists(FIX_LED):
            os.remove(FIX_LED)
    except Exception:
        pass

    # 2. Restore or remove batt_life_warning.py
    try:
        if manifest.get("batt_existed") and os.path.isfile(BATT_ORIG):
            shutil.copy2(BATT_ORIG, BATT_WARN)
            os.chmod(BATT_WARN, 0o755)
        elif not manifest.get("batt_existed") and os.path.exists(BATT_WARN):
            os.remove(BATT_WARN)
    except Exception:
        pass

    # 3. Restore original GPIO 77 direction and value
    try:
        if manifest.get("gpio_existed") and os.path.isdir(GPIO_LED):
            orig_dir = manifest.get("gpio_direction") or "out"
            orig_val = manifest.get("gpio_value")
            if orig_dir in ("in", "out"):
                with open(os.path.join(GPIO_LED, "direction"), "w", encoding="utf-8") as f:
                    f.write(orig_dir + "\n")
            if orig_dir == "out" and orig_val in ("0", "1"):
                with open(os.path.join(GPIO_LED, "value"), "w", encoding="utf-8") as f:
                    f.write(orig_val + "\n")
    except Exception:
        pass

    # 4. Remove backup directory cleanly
    shutil.rmtree(BACKUP_DIR, ignore_errors=True)

    # 5. Restart batt_led + sync in background
    worker.trigger()
    return True, "Restored original settings & cleaned backup!"


def draw_box(win, y, x, h, w, attr_bg, attr_border_hi, attr_border_lo):
    for row in range(y, y + h):
        win.addstr(row, x, " " * w, attr_bg)

    win.addch(y, x, curses.ACS_ULCORNER, attr_border_hi)
    win.hline(y, x + 1, curses.ACS_HLINE, w - 2, attr_border_hi)
    win.addch(y, x + w - 1, curses.ACS_URCORNER, attr_border_lo)

    for row in range(y + 1, y + h - 1):
        win.addch(row, x, curses.ACS_VLINE, attr_border_hi)
        win.addch(row, x + w - 1, curses.ACS_VLINE, attr_border_lo)

    win.addch(y + h - 1, x, curses.ACS_LLCORNER, attr_border_hi)
    win.hline(y + h - 1, x + 1, curses.ACS_HLINE, w - 2, attr_border_lo)
    win.addch(y + h - 1, x + w - 1, curses.ACS_LRCORNER, attr_border_lo)


def run_tui(stdscr):
    curses.curs_set(0)
    stdscr.keypad(True)

    curses.start_color()
    curses.init_pair(1, curses.COLOR_WHITE, curses.COLOR_BLUE)   # Desktop bg
    curses.init_pair(2, curses.COLOR_BLACK, curses.COLOR_WHITE)  # Dialog box
    curses.init_pair(3, curses.COLOR_BLUE, curses.COLOR_WHITE)   # Title / Info highlight
    curses.init_pair(4, curses.COLOR_WHITE, curses.COLOR_BLUE)   # Selected item / Focused btn
    curses.init_pair(5, curses.COLOR_BLACK, curses.COLOR_BLACK)  # Drop shadow
    curses.init_pair(6, curses.COLOR_WHITE, curses.COLOR_BLUE)   # Backtitle

    bg_attr = curses.color_pair(1)
    box_attr = curses.color_pair(2)
    title_attr = curses.color_pair(3) | curses.A_BOLD
    border_hi = curses.color_pair(2) | curses.A_BOLD
    border_lo = curses.color_pair(2)
    sel_attr = curses.color_pair(4) | curses.A_BOLD
    shadow_attr = curses.color_pair(5)

    worker = PersistWorker()
    active_mode, active_str = read_led_status()
    cursor_idx = 1 if active_mode == "red" else 0
    btn_idx = 0  # 0 = Select, 1 = Exit
    status_msg = "Ready."

    def render_all(full_frame=False):
        max_y, max_x = stdscr.getmaxyx()
        box_w = min(62, max_x - 4)
        box_h = min(19, max_y - 2)
        bx = max(1, (max_x - box_w) // 2)
        by = max(2, (max_y - box_h) // 2)

        if full_frame:
            stdscr.bkgd(" ", bg_attr)
            stdscr.erase()
            backtitle = "Set LED Manager v2.2 | R36H / playOS"
            stdscr.addnstr(0, 1, backtitle, max_x - 2, curses.color_pair(6))
            if max_x > 2:
                stdscr.hline(1, 1, curses.ACS_HLINE, max_x - 2, bg_attr)

            if by + box_h < max_y and bx + 2 + box_w <= max_x:
                stdscr.addstr(by + box_h, bx + 2, " " * box_w, shadow_attr)
            for r in range(by + 1, min(by + box_h, max_y)):
                if bx + box_w + 1 < max_x:
                    stdscr.addstr(r, bx + box_w, "  ", shadow_attr)

            draw_box(stdscr, by, bx, box_h, box_w, box_attr, border_hi, border_lo)

            title = " Power LED Color "
            tx = bx + max(2, (box_w - len(title)) // 2)
            stdscr.addnstr(by, tx, title, box_w - 4, title_attr)

            btn_sep_y = by + box_h - 3
            stdscr.addch(btn_sep_y, bx, curses.ACS_LTEE, border_hi)
            stdscr.hline(btn_sep_y, bx + 1, curses.ACS_HLINE, box_w - 2, border_lo)
            stdscr.addch(btn_sep_y, bx + box_w - 1, curses.ACS_RTEE, border_lo)

        batt_str = "Active" if worker.batt_active else "Inactive"
        bkp_str = "Saved (/etc/set_led_backup)" if has_backup() else "None (Auto on change)"
        inner_w = box_w - 4

        stdscr.addnstr(by + 2, bx + 2, "Current LED Status:".ljust(inner_w), inner_w, box_attr)
        stdscr.addnstr(by + 3, bx + 2, f"  * Power LED    : {active_str}".ljust(inner_w), inner_w, box_attr)
        stdscr.addnstr(by + 4, bx + 2, f"  * batt_led.svc : {batt_str}".ljust(inner_w), inner_w, box_attr)
        stdscr.addnstr(by + 5, bx + 2, f"  * Backup       : {bkp_str}".ljust(inner_w), inner_w, box_attr)
        stdscr.addnstr(
            by + 7,
            bx + 2,
            "Select an option, or press < Exit > (Button B):".ljust(inner_w),
            inner_w,
            box_attr,
        )

        # Menu inner box (3 items -> height 5)
        menu_y = by + 8
        menu_x = bx + 3
        menu_w = box_w - 6
        menu_h = 5
        draw_box(stdscr, menu_y, menu_x, menu_h, menu_w, box_attr, border_lo, border_hi)

        items = [
            ("default", "1", "Green/Blue LED (Default)"),
            ("red", "2", "Red LED        (Night Mode)"),
            ("restore", "3", "Restore Original Backup"),
        ]
        for idx, (mode_key, num, label) in enumerate(items):
            if mode_key == "restore":
                mark = "   "
            else:
                mark = "[*]" if active_mode == mode_key else "[ ]"
            line = f" {num}  {mark} {label}"
            padded = line.ljust(menu_w - 2)[: menu_w - 2]
            attr = sel_attr if idx == cursor_idx else box_attr
            stdscr.addnstr(menu_y + 1 + idx, menu_x + 1, padded, menu_w - 2, attr)

        # In-place status / feedback line
        stdscr.addnstr(by + 14, bx + 2, f"  > {status_msg}".ljust(inner_w), inner_w, title_attr)

        # Bottom Buttons
        btn_y = by + box_h - 2
        sel_lbl = "< Select >"
        ext_lbl = "<  Exit  >"
        gap = 6
        total_bw = len(sel_lbl) + gap + len(ext_lbl)
        bx_start = bx + max(2, (box_w - total_bw) // 2)
        stdscr.addnstr(
            btn_y,
            bx_start,
            sel_lbl,
            len(sel_lbl),
            sel_attr if btn_idx == 0 else box_attr | curses.A_BOLD,
        )
        stdscr.addnstr(
            btn_y,
            bx_start + len(sel_lbl) + gap,
            ext_lbl,
            len(ext_lbl),
            sel_attr if btn_idx == 1 else box_attr | curses.A_BOLD,
        )

        stdscr.noutrefresh()
        curses.doupdate()

    def do_action(idx):
        nonlocal active_mode, active_str, status_msg
        if idx == 0:
            bkp = apply_led_immediate("default", worker)
            active_mode, active_str = "default", "Green/Blue (Default)"
            status_msg = "Switched to Green/Blue (Backup saved)." if bkp else "Switched to Green/Blue."
        elif idx == 1:
            bkp = apply_led_immediate("red", worker)
            active_mode, active_str = "red", "Red (Night Mode)"
            status_msg = "Switched to Red (Backup saved)." if bkp else "Switched to Red."
        elif idx == 2:
            ok, msg = restore_original_backup(worker)
            active_mode, active_str = read_led_status()
            status_msg = msg

    render_all(full_frame=True)

    try:
        while True:
            key = stdscr.getch()

            if key in (27, ord("q"), ord("Q")):  # ESC / Button B
                break
            elif key == curses.KEY_RESIZE:
                render_all(full_frame=True)
            elif key in (curses.KEY_UP, ord("k"), ord("K")):
                cursor_idx = (cursor_idx - 1) % 3
                render_all(full_frame=False)
            elif key in (curses.KEY_DOWN, ord("j"), ord("J")):
                cursor_idx = (cursor_idx + 1) % 3
                render_all(full_frame=False)
            elif key in (curses.KEY_LEFT, curses.KEY_RIGHT, 9):
                btn_idx = 1 - btn_idx
                render_all(full_frame=False)
            elif key == ord("1"):
                cursor_idx = 0
                do_action(0)
                render_all(full_frame=False)
            elif key == ord("2"):
                cursor_idx = 1
                do_action(1)
                render_all(full_frame=False)
            elif key == ord("3"):
                cursor_idx = 2
                do_action(2)
                render_all(full_frame=False)
            elif key in (10, 13, curses.KEY_ENTER, ord(" ")):
                if btn_idx == 1:
                    break
                do_action(cursor_idx)
                render_all(full_frame=False)
    finally:
        worker.shutdown(timeout=3.0)


def main():
    os.environ.setdefault("ESCDELAY", "25")
    tty_fd = os.open(TTY_PATH, os.O_RDWR)
    try:
        os.dup2(tty_fd, 0)
        os.dup2(tty_fd, 1)
        os.dup2(tty_fd, 2)
        if tty_fd > 2:
            os.close(tty_fd)
        curses.wrapper(run_tui)
    except Exception:
        pass


if __name__ == "__main__":
    main()
PYEOF

exit 0
