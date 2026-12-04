#!/bin/bash
# ==============================================================================
# Tool: IPConfig Manager v1.0 (R36H / playOS / ArkOS)
# Description: Zero-flicker embedded Python curses TUI (Classic dialog theme)
#              to switch the active Wi-Fi connection between Fixed (Static) IP
#              and Dynamic IP (DHCP) via NetworkManager (nmcli).
#              Features:
#                - Quick Fixed IP preset (<subnet>.47)
#                - Lock current assigned IP as Static
#                - D-Pad Custom IP Picker (no keyboard required)
#                - Automatic IP conflict detection (ping + ARP/ip neigh)
#                - One-click switch back to Dynamic IP (DHCP)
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
GPTK_CONF="/tmp/ipconfig_keys.gptk"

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
            bash|sh|dash|"") TARGET_NAME="IPConfig.sh" ;;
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

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: 'python3' is not installed on this system." > "$TTY_DEV"
    sleep 3
    exit 1
fi

if ! command -v nmcli >/dev/null 2>&1; then
    echo "ERROR: 'nmcli' (NetworkManager) is not installed on this system." > "$TTY_DEV"
    sleep 3
    exit 1
fi

# ------------------------------------------------------------------------------
# 3. Zero-Flicker Embedded Python Curses TUI (Classic dialog Theme)
# ------------------------------------------------------------------------------
python3 - "$TTY_DEV" << 'PYEOF'
import curses
import os
import re
import subprocess
import sys
import time

TTY_PATH = sys.argv[1] if len(sys.argv) > 1 else "/dev/tty"
DEFAULT_LAST_OCTET = 47
FALLBACK_DNS = ["1.1.1.1", "8.8.8.8"]


def run_cmd(args, timeout=10):
    try:
        res = subprocess.run(
            args,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except Exception as ex:
        return 1, "", str(ex)


def parse_ipv4_octets(ip_str):
    if not ip_str:
        return None
    parts = ip_str.strip().split(".")
    if len(parts) != 4:
        return None
    try:
        vals = [int(p) for p in parts]
    except ValueError:
        return None
    if all(0 <= v <= 255 for v in vals):
        return vals
    return None


def read_resolv_dns():
    servers = []
    try:
        with open("/etc/resolv.conf", "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                line = line.strip()
                if line.startswith("nameserver"):
                    toks = line.split()
                    if len(toks) >= 2 and toks[1] not in servers:
                        servers.append(toks[1])
    except Exception:
        pass
    return servers


def get_wifi_status():
    info = {
        "connected": False,
        "profile": "",
        "device": "wlan0",
        "mode": "unknown",
        "mode_label": "Disconnected",
        "ip": "",
        "prefix": "24",
        "gateway": "",
        "dns": "",
        "mac": "",
    }

    rc, out, _ = run_cmd(
        ["nmcli", "-t", "-f", "NAME,TYPE,DEVICE,STATE", "con", "show", "--active"]
    )
    if rc != 0 or not out:
        return info

    for line in out.splitlines():
        # Split from right because SSID/profile name may contain colons
        parts = line.rsplit(":", 3)
        if len(parts) != 4:
            continue
        name, ctype, dev, state = parts
        if ctype == "802-11-wireless" and state == "activated" and dev:
            info["connected"] = True
            info["profile"] = name.replace("\\:", ":")
            info["device"] = dev
            break

    if not info["connected"]:
        return info

    dev = info["device"]
    prof = info["profile"]

    # Read MAC address
    mac_path = f"/sys/class/net/{dev}/address"
    try:
        with open(mac_path, "r", encoding="utf-8") as f:
            info["mac"] = f.read().strip().lower()
    except Exception:
        pass

    # Read live IPv4 address & prefix
    rc, ip_out, _ = run_cmd(["ip", "-4", "-o", "addr", "show", "dev", dev])
    if rc == 0 and ip_out:
        m = re.search(r"inet\s+(\d+\.\d+\.\d+\.\d+)/(\d+)", ip_out)
        if m:
            info["ip"] = m.group(1)
            info["prefix"] = m.group(2)

    # Read live default gateway
    rc, rt_out, _ = run_cmd(["ip", "route", "show", "default", "dev", dev])
    if rc == 0 and rt_out:
        m = re.search(r"default\s+via\s+(\d+\.\d+\.\d+\.\d+)", rt_out)
        if m:
            info["gateway"] = m.group(1)

    # Read saved NetworkManager profile settings
    rc, nm_out, _ = run_cmd(
        [
            "nmcli",
            "-t",
            "-f",
            "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns",
            "con",
            "show",
            prof,
        ]
    )
    nm_vals = {}
    if rc == 0 and nm_out:
        for line in nm_out.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                nm_vals[k.strip()] = v.strip()

    method = nm_vals.get("ipv4.method", "auto")
    info["mode"] = method
    if method == "manual":
        info["mode_label"] = "FIXED (Static)"
    elif method == "auto":
        info["mode_label"] = "DYNAMIC (DHCP)"
    else:
        info["mode_label"] = method.upper()

    if not info["gateway"] and nm_vals.get("ipv4.gateway"):
        info["gateway"] = nm_vals["ipv4.gateway"]

    nm_dns = nm_vals.get("ipv4.dns", "")
    if nm_dns:
        info["dns"] = nm_dns.replace(",", ", ")
    else:
        resolv = read_resolv_dns()
        info["dns"] = ", ".join(resolv) if resolv else "-"

    return info


def get_preset_ip(info):
    octets = parse_ipv4_octets(info.get("ip")) or parse_ipv4_octets(info.get("gateway"))
    if octets:
        return f"{octets[0]}.{octets[1]}.{octets[2]}.{DEFAULT_LAST_OCTET}"
    return f"192.168.1.{DEFAULT_LAST_OCTET}"


def build_dns_list(gateway):
    servers = []
    if gateway and parse_ipv4_octets(gateway):
        servers.append(gateway)
    for d in FALLBACK_DNS:
        if d not in servers:
            servers.append(d)
    return ",".join(servers)


def check_ip_conflict(target_ip, own_ip, own_mac):
    """Return (is_conflict, detail_message)."""
    if target_ip == own_ip:
        return False, ""

    # Flush stale neighbor entry first so check is fresh
    run_cmd(["ip", "neigh", "del", target_ip, "dev", "wlan0"], timeout=3)

    rc_ping, _, _ = run_cmd(["ping", "-c", "1", "-W", "1", target_ip], timeout=4)
    rc_neigh, neigh_out, _ = run_cmd(["ip", "neigh", "show", target_ip], timeout=3)

    found_mac = ""
    if rc_neigh == 0 and neigh_out:
        m = re.search(r"lladdr\s+([0-9a-fA-F:]{17})", neigh_out)
        if m:
            found_mac = m.group(1).lower()

    if found_mac and found_mac != (own_mac or "").lower():
        return True, f"MAC {found_mac}"

    if rc_ping == 0:
        return True, "Host replied to ICMP ping"

    return False, ""


def apply_fixed_ip(info, target_ip):
    prof = info["profile"]
    dev = info["device"]
    prefix = info.get("prefix") or "24"
    gw = info.get("gateway") or ""
    if not gw:
        octs = parse_ipv4_octets(target_ip)
        if octs:
            gw = f"{octs[0]}.{octs[1]}.{octs[2]}.1"
    dns_str = build_dns_list(gw)

    rc, _, err = run_cmd(
        [
            "nmcli",
            "con",
            "modify",
            prof,
            "ipv4.addresses",
            f"{target_ip}/{prefix}",
            "ipv4.gateway",
            gw,
            "ipv4.dns",
            dns_str,
            "ipv4.method",
            "manual",
        ],
        timeout=10,
    )
    if rc != 0:
        return False, f"Modify failed: {err[:38]}"

    rc2, _, err2 = run_cmd(["nmcli", "device", "reapply", dev], timeout=12)
    if rc2 != 0:
        rc3, _, err3 = run_cmd(["nmcli", "con", "up", prof], timeout=20)
        if rc3 != 0:
            return False, f"Apply failed: {(err3 or err2)[:38]}"

    time.sleep(0.5)
    return True, f"Fixed IP active: {target_ip}/{prefix}"


def apply_dynamic_ip(info):
    prof = info["profile"]
    dev = info["device"]

    rc, _, err = run_cmd(
        [
            "nmcli",
            "con",
            "modify",
            prof,
            "ipv4.method",
            "auto",
            "ipv4.addresses",
            "",
            "ipv4.gateway",
            "",
            "ipv4.dns",
            "",
        ],
        timeout=10,
    )
    if rc != 0:
        return False, f"Modify failed: {err[:38]}"

    rc2, _, err2 = run_cmd(["nmcli", "device", "reapply", dev], timeout=12)
    if rc2 != 0:
        rc3, _, err3 = run_cmd(["nmcli", "con", "up", prof], timeout=20)
        if rc3 != 0:
            return False, f"DHCP failed: {(err3 or err2)[:38]}"

    # Wait briefly for DHCP lease IPv4 address
    for _ in range(10):
        st = get_wifi_status()
        if st["connected"] and st["ip"] and st["mode"] == "auto":
            return True, f"Dynamic IP (DHCP): {st['ip']}/{st['prefix']}"
        time.sleep(0.5)

    return True, "Switched to Dynamic IP (DHCP)."


def safe_addstr(win, y, x, text, attr=0, max_w=None):
    h, w = win.getmaxyx()
    if y < 0 or y >= h or x >= w:
        return
    if x < 0:
        text = text[-x:]
        x = 0
    limit = w - x - (1 if y == h - 1 else 0)
    if max_w is not None:
        limit = min(limit, max_w)
    if limit <= 0:
        return
    try:
        win.addnstr(y, x, text, limit, attr)
    except curses.error:
        pass


def draw_box(win, y, x, h, w, attr_bg, attr_border_hi, attr_border_lo):
    max_y, max_x = win.getmaxyx()
    for row in range(y, min(y + h, max_y)):
        safe_addstr(win, row, x, " " * w, attr_bg)

    if y < max_y and x < max_x:
        try:
            win.addch(y, x, curses.ACS_ULCORNER, attr_border_hi)
            win.hline(y, x + 1, curses.ACS_HLINE, max(0, w - 2), attr_border_hi)
            if x + w - 1 < max_x:
                win.addch(y, x + w - 1, curses.ACS_URCORNER, attr_border_lo)
        except curses.error:
            pass

    for row in range(y + 1, min(y + h - 1, max_y)):
        try:
            win.addch(row, x, curses.ACS_VLINE, attr_border_hi)
            if x + w - 1 < max_x:
                win.addch(row, x + w - 1, curses.ACS_VLINE, attr_border_lo)
        except curses.error:
            pass

    bot = y + h - 1
    if bot < max_y:
        try:
            win.addch(bot, x, curses.ACS_LLCORNER, attr_border_hi)
            win.hline(bot, x + 1, curses.ACS_HLINE, max(0, w - 2), attr_border_lo)
            if x + w - 1 < max_x and not (bot == max_y - 1 and x + w - 1 == max_x - 1):
                win.addch(bot, x + w - 1, curses.ACS_LRCORNER, attr_border_lo)
        except curses.error:
            pass


def show_confirm_modal(stdscr, attrs, title, lines, ok_label="Force Apply", cancel_label="Cancel"):
    """Modal confirmation dialog. Default focus is Cancel (index 0) for safety."""
    max_y, max_x = stdscr.getmaxyx()
    w = min(56, max_x - 4)
    h = min(len(lines) + 7, max_y - 2)
    y = max(1, (max_y - h) // 2)
    x = max(1, (max_x - w) // 2)

    choice = 0  # 0 = Cancel (safe default), 1 = Confirm

    while True:
        draw_box(
            stdscr, y, x, h, w, attrs["box"], attrs["border_hi"], attrs["border_lo"]
        )
        t_str = f" {title} "
        safe_addstr(stdscr, y, x + max(1, (w - len(t_str)) // 2), t_str, attrs["warn"])

        for idx, line in enumerate(lines):
            if y + 2 + idx < y + h - 3:
                safe_addstr(stdscr, y + 2 + idx, x + 2, line[: w - 4], attrs["box"])

        btn_y = y + h - 2
        b_cancel = f"< {cancel_label} >"
        b_ok = f"< {ok_label} >"
        gap = 4
        total_bw = len(b_cancel) + gap + len(b_ok)
        bx = x + max(2, (w - total_bw) // 2)

        safe_addstr(
            stdscr,
            btn_y,
            bx,
            b_cancel,
            attrs["sel"] if choice == 0 else attrs["box"],
        )
        safe_addstr(
            stdscr,
            btn_y,
            bx + len(b_cancel) + gap,
            b_ok,
            attrs["sel"] if choice == 1 else attrs["box"],
        )

        stdscr.noutrefresh()
        curses.doupdate()

        key = stdscr.getch()
        if key in (curses.KEY_LEFT, curses.KEY_RIGHT, 9):
            choice = 1 - choice
        elif key in (27, ord("q"), ord("Q")):
            return False
        elif key in (10, 13, curses.KEY_ENTER, ord(" ")):
            return choice == 1


def adjust_ip_digit(digits, focus, delta):
    """Adjust one digit (0..11) with live 0..255 (1..254 for octets 1 & 4) auto-clamping."""
    oct_idx = focus // 3
    pos = focus % 3
    base = oct_idx * 3
    max_oct = 254 if oct_idx in (0, 3) else 255

    if pos == 0:
        digits[focus] = (digits[focus] + delta) % 3
        val = digits[base] * 100 + digits[base + 1] * 10 + digits[base + 2]
        if val > max_oct:
            digits[base] = max_oct // 100
            digits[base + 1] = (max_oct // 10) % 10
            digits[base + 2] = max_oct % 10
    elif pos == 1:
        t_max = 5 if digits[base] == 2 else 9
        digits[focus] = (digits[focus] + delta) % (t_max + 1)
        val = digits[base] * 100 + digits[base + 1] * 10 + digits[base + 2]
        if val > max_oct:
            digits[base + 2] = max_oct % 10
    else:
        o_max = (max_oct % 10) if (digits[base] == 2 and digits[base + 1] == 5) else 9
        digits[focus] = (digits[focus] + delta) % (o_max + 1)


def digits_to_octets(digits):
    return [
        digits[i * 3] * 100 + digits[i * 3 + 1] * 10 + digits[i * 3 + 2]
        for i in range(4)
    ]


def show_ip_picker(stdscr, attrs, initial_ip, prefix):
    """Digit-by-digit D-Pad IPv4 picker (12 digits). Returns 'a.b.c.d' or None on cancel."""
    octets = parse_ipv4_octets(initial_ip) or [192, 168, 1, DEFAULT_LAST_OCTET]
    digits = [int(ch) for o in octets for ch in f"{o:03d}"]
    focus = 11  # Start on ones digit of 4th octet (e.g. '7' in 047)
    err_msg = ""

    max_y, max_x = stdscr.getmaxyx()
    w = min(56, max_x - 4)
    h = min(15, max_y - 2)
    y = max(1, (max_y - h) // 2)
    x = max(1, (max_x - w) // 2)

    while True:
        draw_box(
            stdscr, y, x, h, w, attrs["box"], attrs["border_hi"], attrs["border_lo"]
        )
        t_str = " Custom Fixed IP Picker "
        safe_addstr(stdscr, y, x + max(1, (w - len(t_str)) // 2), t_str, attrs["title"])

        safe_addstr(
            stdscr,
            y + 2,
            x + 2,
            "Adjust IPv4 digit by digit (D-Pad):",
            attrs["box"],
        )

        # Render 12 digits spaced cleanly: "1 9 2 . 1 6 8 . 0 0 1 . 0 4 7 /24" (33 chars)
        ip_row = y + 5
        total_len = 29 + len(f" /{prefix}")
        base_x = x + max(2, (w - total_len) // 2)
        cx = base_x
        for oct_i in range(4):
            for pos_i in range(3):
                d_idx = oct_i * 3 + pos_i
                is_cur = d_idx == focus
                if is_cur:
                    safe_addstr(stdscr, ip_row - 1, cx, "^", attrs["title"])
                    safe_addstr(stdscr, ip_row + 1, cx, "v", attrs["title"])
                safe_addstr(
                    stdscr,
                    ip_row,
                    cx,
                    str(digits[d_idx]),
                    attrs["sel"] if is_cur else attrs["title"],
                )
                cx += 2 if pos_i < 2 else 1
            if oct_i < 3:
                safe_addstr(stdscr, ip_row, cx, " . ", attrs["box"])
                cx += 3
        safe_addstr(stdscr, ip_row, cx, f" /{prefix}", attrs["box"])

        if err_msg:
            safe_addstr(stdscr, y + 7, x + 2, err_msg[: w - 4], attrs["warn"])

        # Help lines
        safe_addstr(stdscr, y + 8, x + 2, "LEFT / RIGHT : Select Digit (1-12)", attrs["box"])
        safe_addstr(stdscr, y + 9, x + 2, "UP / DOWN    : Change Digit (0-9)", attrs["box"])
        safe_addstr(stdscr, y + 10, x + 2, "L1 / R1      : Prev / Next Octet", attrs["box"])
        safe_addstr(
            stdscr, y + 12, x + 2, "A / ENTER: Apply   B / ESC: Cancel", attrs["title"]
        )

        stdscr.noutrefresh()
        curses.doupdate()

        key = stdscr.getch()
        err_msg = ""
        if key == curses.KEY_LEFT:
            focus = (focus - 1) % 12
        elif key == curses.KEY_RIGHT:
            focus = (focus + 1) % 12
        elif key == curses.KEY_UP:
            adjust_ip_digit(digits, focus, +1)
        elif key == curses.KEY_DOWN:
            adjust_ip_digit(digits, focus, -1)
        elif key == curses.KEY_PPAGE:  # L1 -> jump to prev octet's ones digit
            focus = (((focus // 3) - 1) % 4) * 3 + 2
        elif key == curses.KEY_NPAGE:  # R1 -> jump to next octet's ones digit
            focus = (((focus // 3) + 1) % 4) * 3 + 2
        elif ord("0") <= key <= ord("9"):
            # Direct numeric input support over SSH keyboard
            typed = key - ord("0")
            oct_idx = focus // 3
            pos = focus % 3
            base = oct_idx * 3
            max_oct = 254 if oct_idx in (0, 3) else 255
            if pos == 0 and typed > 2:
                typed = 2
            digits[focus] = typed
            val = digits[base] * 100 + digits[base + 1] * 10 + digits[base + 2]
            if val > max_oct:
                digits[base] = max_oct // 100
                digits[base + 1] = (max_oct // 10) % 10
                digits[base + 2] = max_oct % 10
            if focus < 11:
                focus += 1
        elif key in (27, ord("q"), ord("Q")):
            return None
        elif key in (10, 13, curses.KEY_ENTER, ord(" ")):
            res_octets = digits_to_octets(digits)
            if res_octets[0] < 1 or res_octets[3] < 1:
                err_msg = "Octet 1 and 4 must be between 1 and 254."
                continue
            return f"{res_octets[0]}.{res_octets[1]}.{res_octets[2]}.{res_octets[3]}"


def run_tui(stdscr):
    curses.curs_set(0)
    stdscr.keypad(True)

    curses.start_color()
    curses.init_pair(1, curses.COLOR_WHITE, curses.COLOR_BLUE)   # Desktop bg
    curses.init_pair(2, curses.COLOR_BLACK, curses.COLOR_WHITE)  # Dialog box
    curses.init_pair(3, curses.COLOR_BLUE, curses.COLOR_WHITE)   # Title / Info
    curses.init_pair(4, curses.COLOR_WHITE, curses.COLOR_BLUE)   # Selected
    curses.init_pair(5, curses.COLOR_BLACK, curses.COLOR_BLACK)  # Shadow
    curses.init_pair(6, curses.COLOR_RED, curses.COLOR_WHITE)    # Warning
    curses.init_pair(7, curses.COLOR_GREEN, curses.COLOR_WHITE)  # OK / Active

    attrs = {
        "bg": curses.color_pair(1),
        "box": curses.color_pair(2),
        "title": curses.color_pair(3) | curses.A_BOLD,
        "border_hi": curses.color_pair(2) | curses.A_BOLD,
        "border_lo": curses.color_pair(2),
        "sel": curses.color_pair(4) | curses.A_BOLD,
        "shadow": curses.color_pair(5),
        "warn": curses.color_pair(6) | curses.A_BOLD,
        "ok": curses.color_pair(7) | curses.A_BOLD,
    }

    info = get_wifi_status()
    status_msg = "Ready. Use D-Pad + A/Enter, B/ESC to exit."
    status_kind = "normal"  # normal, ok, warn
    cursor_idx = 0
    btn_idx = 0  # 0 = Select, 1 = Exit

    def build_menu_items(cur_info):
        if not cur_info["connected"]:
            return [
                ("refresh", "[ 1 ] Refresh Wi-Fi Status"),
            ]
        preset_ip = get_preset_ip(cur_info)
        cur_ip = cur_info["ip"] or "N/A"
        return [
            ("preset", f"[ 1 ] Fixed IP: {preset_ip:<15} (Quick)"),
            ("lock",   f"[ 2 ] Fixed IP: Lock Current ({cur_ip})"),
            ("custom", "[ 3 ] Fixed IP: Custom Picker (D-Pad)"),
            ("dhcp",   "[ 4 ] Dynamic IP (DHCP)       (Auto)"),
            ("refresh", "[ 5 ] Refresh Network Status"),
        ]

    def render(full_frame=False):
        max_y, max_x = stdscr.getmaxyx()
        box_w = min(62, max_x - 2)
        box_h = min(22, max_y - 2)
        box_y = max(1, (max_y - box_h) // 2)
        box_x = max(1, (max_x - box_w) // 2)

        if full_frame:
            stdscr.bkgd(" ", attrs["bg"])
            stdscr.erase()
            safe_addstr(stdscr, 0, 1, "R36H IPConfig Manager v1.0 (playOS / ArkOS)", attrs["bg"] | curses.A_BOLD)
            if max_y > 1:
                try:
                    stdscr.hline(1, 1, curses.ACS_HLINE, max(0, max_x - 2), attrs["bg"])
                except curses.error:
                    pass
            # Drop shadow
            for sy in range(box_y + 1, min(box_y + box_h + 1, max_y)):
                safe_addstr(stdscr, sy, box_x + 2, " " * box_w, attrs["shadow"])
            draw_box(stdscr, box_y, box_x, box_h, box_w, attrs["box"], attrs["border_hi"], attrs["border_lo"])

        inner_w = box_w - 4
        t_str = " Wi-Fi IP Manager (Fixed / Dynamic) "
        safe_addstr(stdscr, box_y, box_x + max(1, (box_w - len(t_str)) // 2), t_str, attrs["title"])

        # Clear interior lines
        for row in range(box_y + 1, box_y + box_h - 1):
            safe_addstr(stdscr, row, box_x + 1, " " * (box_w - 2), attrs["box"])

        # Status Header
        row = box_y + 1
        if info["connected"]:
            wifi_line = f"Wi-Fi   : {info['profile']} ({info['device']})"
            mode_attr = attrs["ok"] if info["mode"] == "manual" else attrs["title"]
            ip_line = f"IP      : {info['ip'] or '-'}/{info['prefix']}   GW: {info['gateway'] or '-'}"
            dns_line = f"DNS     : {info['dns'] or '-'}"
            mac_line = f"MAC     : {info['mac'] or '-'}"

            safe_addstr(stdscr, row, box_x + 2, wifi_line[:inner_w], attrs["box"])
            safe_addstr(stdscr, row + 1, box_x + 2, "Mode    : ", attrs["box"])
            safe_addstr(stdscr, row + 1, box_x + 12, info["mode_label"][: inner_w - 10], mode_attr)
            safe_addstr(stdscr, row + 2, box_x + 2, ip_line[:inner_w], attrs["box"])
            safe_addstr(stdscr, row + 3, box_x + 2, dns_line[:inner_w], attrs["box"])
            safe_addstr(stdscr, row + 4, box_x + 2, mac_line[:inner_w], attrs["box"])
        else:
            safe_addstr(stdscr, row, box_x + 2, "Wi-Fi   : Not Connected", attrs["warn"])
            safe_addstr(stdscr, row + 1, box_x + 2, "Connect to a Wi-Fi network first, then Refresh.", attrs["box"])

        # Divider
        div_y = box_y + 6
        if div_y < box_y + box_h - 4:
            try:
                stdscr.hline(div_y, box_x + 2, curses.ACS_HLINE, inner_w, attrs["box"])
            except curses.error:
                pass

        # Menu items
        items = build_menu_items(info)
        menu_y = box_y + 7
        for i, (_, label) in enumerate(items):
            if menu_y + i >= box_y + box_h - 4:
                break
            is_sel = (i == cursor_idx) and (btn_idx == 0)
            padded = (" " + label).ljust(inner_w)[:inner_w]
            safe_addstr(
                stdscr,
                menu_y + i,
                box_x + 2,
                padded,
                attrs["sel"] if is_sel else attrs["box"],
            )

        # Status feedback bar
        msg_y = box_y + box_h - 4
        if msg_y > menu_y:
            try:
                stdscr.hline(msg_y - 1, box_x + 2, curses.ACS_HLINE, inner_w, attrs["box"])
            except curses.error:
                pass
            m_attr = attrs["box"]
            if status_kind == "ok":
                m_attr = attrs["ok"]
            elif status_kind == "warn":
                m_attr = attrs["warn"]
            safe_addstr(stdscr, msg_y, box_x + 2, status_msg[:inner_w].ljust(inner_w), m_attr)

        # Bottom buttons (< Select >  < Exit >)
        btn_y = box_y + box_h - 2
        b_sel = "< Select >"
        b_exit = "< Exit >"
        gap = 6
        bx = box_x + max(2, (box_w - (len(b_sel) + gap + len(b_exit))) // 2)
        safe_addstr(
            stdscr,
            btn_y,
            bx,
            b_sel,
            attrs["sel"] if btn_idx == 0 else attrs["box"],
        )
        safe_addstr(
            stdscr,
            btn_y,
            bx + len(b_sel) + gap,
            b_exit,
            attrs["sel"] if btn_idx == 1 else attrs["box"],
        )

        stdscr.noutrefresh()
        curses.doupdate()

    def set_status(msg, kind="normal"):
        nonlocal status_msg, status_kind
        status_msg = msg
        status_kind = kind
        render(full_frame=False)

    def perform_fixed_ip(target_ip):
        nonlocal info
        if not info["connected"]:
            set_status("Wi-Fi is not connected.", "warn")
            return

        if not parse_ipv4_octets(target_ip):
            set_status("Invalid IPv4 address.", "warn")
            return

        if info["gateway"] and target_ip == info["gateway"]:
            set_status(f"Cannot use Gateway IP ({target_ip})!", "warn")
            return

        if target_ip != info["ip"]:
            set_status(f"Checking if {target_ip} is in use...", "normal")
            conflict, detail = check_ip_conflict(target_ip, info["ip"], info["mac"])
            if conflict:
                proceed = show_confirm_modal(
                    stdscr,
                    attrs,
                    "IP Conflict Detected",
                    [
                        f"IP {target_ip} is already in use!",
                        f"Detected: {detail}",
                        "",
                        "Using it may break network access.",
                    ],
                    ok_label="Force Apply",
                    cancel_label="Cancel",
                )
                render(full_frame=True)
                if not proceed:
                    set_status(f"Cancelled: {target_ip} is already in use.", "warn")
                    return

        set_status(f"Applying Fixed IP {target_ip}/{info['prefix']}...", "normal")
        ok, msg = apply_fixed_ip(info, target_ip)
        info = get_wifi_status()
        set_status(msg, "ok" if ok else "warn")

    def do_action(action_key):
        nonlocal info
        if action_key == "refresh":
            set_status("Refreshing network status...", "normal")
            info = get_wifi_status()
            set_status("Network status updated.", "ok")
        elif action_key == "preset":
            perform_fixed_ip(get_preset_ip(info))
        elif action_key == "lock":
            if not info["ip"]:
                set_status("No current IPv4 address to lock.", "warn")
            else:
                perform_fixed_ip(info["ip"])
        elif action_key == "custom":
            start_ip = info["ip"] or get_preset_ip(info)
            picked = show_ip_picker(stdscr, attrs, start_ip, info["prefix"])
            render(full_frame=True)
            if picked:
                perform_fixed_ip(picked)
            else:
                set_status("Custom IP picker cancelled.", "normal")
        elif action_key == "dhcp":
            if not info["connected"]:
                set_status("Wi-Fi is not connected.", "warn")
                return
            set_status("Switching to Dynamic IP (DHCP)...", "normal")
            ok, msg = apply_dynamic_ip(info)
            info = get_wifi_status()
            set_status(msg, "ok" if ok else "warn")

    render(full_frame=True)

    while True:
        items = build_menu_items(info)
        if cursor_idx >= len(items):
            cursor_idx = max(0, len(items) - 1)

        key = stdscr.getch()
        if key == curses.KEY_RESIZE:
            render(full_frame=True)
        elif key in (27, ord("q"), ord("Q")):
            break
        elif key == curses.KEY_UP:
            btn_idx = 0
            cursor_idx = (cursor_idx - 1) % len(items)
            render(full_frame=False)
        elif key == curses.KEY_DOWN:
            btn_idx = 0
            cursor_idx = (cursor_idx + 1) % len(items)
            render(full_frame=False)
        elif key in (curses.KEY_LEFT, curses.KEY_RIGHT, 9):
            btn_idx = 1 - btn_idx
            render(full_frame=False)
        elif key in (ord("1"), ord("2"), ord("3"), ord("4"), ord("5")):
            idx = int(chr(key)) - 1
            if idx < len(items):
                btn_idx = 0
                cursor_idx = idx
                do_action(items[idx][0])
        elif key in (10, 13, curses.KEY_ENTER, ord(" ")):
            if btn_idx == 1:
                break
            do_action(items[cursor_idx][0])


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
