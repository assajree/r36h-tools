#!/bin/bash
# ==============================================================================
# Tool: Set LED Manager v3.1 (R36H / playOS / ArkOS)
# Description: Native dialog + gptokeyb TUI to switch the Power Indicator LED
#              between Green/Blue (Default) and Red (Night Mode), with automatic
#              first-change OS backup (/etc/set_led_backup/), Restore, and
#              non-interactive FindManager Auto Mode (--auto / --status).
# Archetype: Archetype 3 (One-Shot Interactive TUI Tool, Single-File Flat)
# Standard: Native /dev/tty1 Console + dialog + gptokeyb (Zero fb0_mirror)
# UI Language: 100% Pure ASCII English (Console Font Invariant)
# ==============================================================================

# 1. Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

GPIO_BASE="/sys/class/gpio"
GPIO_LED="/sys/class/gpio/gpio77"
FIX_LED="/usr/local/bin/fix_power_led"
BATT_WARN="/usr/local/bin/batt_life_warning.py"
BACKUP_DIR="/etc/set_led_backup"
MANIFEST_PATH="$BACKUP_DIR/manifest.json"
CHOICE_TMP="/tmp/set_led_choice"
GPTK_CONF="/tmp/set_led_keys.gptk"

# ------------------------------------------------------------------------------
# 2. Backend Helpers (Shared by Auto Mode, CLI & TUI)
# ------------------------------------------------------------------------------
read_led_mode() {
    local val=""
    if [ -f "$GPIO_LED/value" ]; then
        val="$(tr -d ' \r\n' < "$GPIO_LED/value" 2>/dev/null)"
    elif [ -f "$FIX_LED" ]; then
        if grep -qE 'echo[[:space:]]+1[[:space:]]*>' "$FIX_LED" 2>/dev/null; then
            val="1"
        else
            val="0"
        fi
    fi
    if [ "$val" = "1" ]; then
        echo "red"
    else
        echo "default"
    fi
}

format_led_label() {
    if [ "$1" = "red" ]; then
        echo "Red (Night Mode)"
    else
        echo "Green/Blue (Default)"
    fi
}

apply_led_action() {
    local action="$1"
    python3 - "$action" << 'PYEOF'
import json, os, shutil, subprocess, sys

action = sys.argv[1]
GPIO_BASE = "/sys/class/gpio"
GPIO_LED = "/sys/class/gpio/gpio77"
FIX_LED = "/usr/local/bin/fix_power_led"
BATT_WARN = "/usr/local/bin/batt_life_warning.py"
BACKUP_DIR = "/etc/set_led_backup"
MANIFEST_PATH = os.path.join(BACKUP_DIR, "manifest.json")
FIX_ORIG = os.path.join(BACKUP_DIR, "fix_power_led.orig")
BATT_ORIG = os.path.join(BACKUP_DIR, "batt_life_warning.py.orig")

def ensure_backup():
    if os.path.isfile(MANIFEST_PATH):
        return
    os.makedirs(BACKUP_DIR, exist_ok=True)
    gpio_existed = os.path.isdir(GPIO_LED)
    gpio_dir, gpio_val = "", ""
    if gpio_existed:
        for name, attr in [("direction", "dir"), ("value", "val")]:
            try:
                with open(os.path.join(GPIO_LED, name), "r", encoding="utf-8") as f:
                    if attr == "dir":
                        gpio_dir = f.read().strip()
                    else:
                        gpio_val = f.read().strip()
            except Exception:
                pass
    fix_existed = os.path.isfile(FIX_LED)
    if fix_existed:
        shutil.copy2(FIX_LED, FIX_ORIG)
    batt_existed = os.path.isfile(BATT_WARN)
    if batt_existed:
        shutil.copy2(BATT_WARN, BATT_ORIG)
    with open(MANIFEST_PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump({
            "gpio_existed": gpio_existed,
            "gpio_direction": gpio_dir,
            "gpio_value": gpio_val,
            "fix_existed": fix_existed,
            "batt_existed": batt_existed,
        }, f, indent=2)

if action in ("default", "red"):
    ensure_backup()
    target_val = "1" if action == "red" else "0"
    suffix = "red" if action == "red" else "green"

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

    batt_tpl = f"{BATT_WARN}.{suffix}"
    try:
        if os.path.isfile(batt_tpl):
            shutil.copyfile(batt_tpl, BATT_WARN)
            os.chmod(BATT_WARN, 0o755)
    except Exception:
        pass

elif action == "restore" and os.path.isfile(MANIFEST_PATH):
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        manifest = json.load(f)
    try:
        if manifest.get("fix_existed") and os.path.isfile(FIX_ORIG):
            shutil.copy2(FIX_ORIG, FIX_LED)
            os.chmod(FIX_LED, 0o755)
        elif not manifest.get("fix_existed") and os.path.exists(FIX_LED):
            os.remove(FIX_LED)
    except Exception:
        pass
    try:
        if manifest.get("batt_existed") and os.path.isfile(BATT_ORIG):
            shutil.copy2(BATT_ORIG, BATT_WARN)
            os.chmod(BATT_WARN, 0o755)
        elif not manifest.get("batt_existed") and os.path.exists(BATT_WARN):
            os.remove(BATT_WARN)
    except Exception:
        pass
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
    shutil.rmtree(BACKUP_DIR, ignore_errors=True)

subprocess.run(["systemctl", "restart", "batt_led"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    os.sync()
except Exception:
    pass
PYEOF
}

# ------------------------------------------------------------------------------
# 3. Launcher Detection, CLI Status & FindManager Auto Mode
# ------------------------------------------------------------------------------
detect_launcher() {
    if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
        echo "ssh"; return 0
    fi
    local pid=$$ comm stat rest ppid
    while [ "$pid" -gt 1 ] 2>/dev/null; do
        read -r comm < "/proc/$pid/comm" 2>/dev/null || break
        case "$comm" in
            playfe)      echo "playfe"; return 0 ;;
            FindManager) echo "findmanager"; return 0 ;;
        esac
        read -r stat < "/proc/$pid/stat" 2>/dev/null || break
        rest="${stat##*) }"; ppid="${rest#* }"; ppid="${ppid%% *}"
        [ -z "$ppid" ] || [ "$ppid" = "$pid" ] && break
        pid="$ppid"
    done
    echo "other"
}

show_cli_status() {
    local mode batt_status backup_status
    mode="$(read_led_mode)"
    batt_status="inactive"
    systemctl is-active --quiet batt_led 2>/dev/null && batt_status="active"
    if [ -f "$MANIFEST_PATH" ]; then
        backup_status="saved ($BACKUP_DIR)"
    else
        backup_status="none"
    fi
    echo "Current LED : $(format_led_label "$mode")"
    echo "batt_led.svc: $batt_status"
    echo "Backup      : $backup_status"
    return 0
}

run_auto_mode() {
    echo "=== Set LED (Auto Mode) ==="
    local prev_mode target_mode new_mode
    prev_mode="$(read_led_mode)"
    if [ "$prev_mode" = "red" ]; then
        target_mode="default"
    else
        target_mode="red"
    fi

    echo "Toggling LED: $(format_led_label "$prev_mode") -> $(format_led_label "$target_mode")..."
    apply_led_action "$target_mode" || {
        echo "Error: Failed to apply LED mode '$target_mode'." >&2
        return 1
    }

    new_mode="$(read_led_mode)"
    echo "Done. Current LED: $(format_led_label "$new_mode")"
    if systemctl is-active --quiet batt_led 2>/dev/null; then
        echo "batt_led.svc: active"
    else
        echo "batt_led.svc: inactive"
    fi
    if [ -f "$MANIFEST_PATH" ]; then
        echo "Backup      : saved ($BACKUP_DIR)"
    else
        echo "Backup      : none"
    fi
    return 0
}

case "${1:-}" in
    --status)
        show_cli_status
        exit $?
        ;;
    --auto)
        run_auto_mode
        exit $?
        ;;
esac

LAUNCHER=$(detect_launcher)
if [ "$LAUNCHER" = "findmanager" ]; then
    run_auto_mode
    exit $?
fi

# ------------------------------------------------------------------------------
# 4. Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
# ------------------------------------------------------------------------------
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""

cleanup() {
    rm -f "$CHOICE_TMP" "$GPTK_CONF" 2>/dev/null || true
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
    for cand in "/opt/inttools/gptokeyb" "/usr/local/bin/gptokeyb" "/usr/bin/gptokeyb" "$(command -v gptokeyb 2>/dev/null)"; do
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

        cat << 'EOF' > "$GPTK_CONF"
up = up
down = down
left = left
right = right
a = enter
b = enter
x = esc
y = esc
select = tab
start = enter
EOF

        TARGET_NAME="$SCRIPT_NAME"
        case "$TARGET_NAME" in
            bash|sh|dash|"") TARGET_NAME="Set_LED.sh" ;;
        esac

        "$GPTOKEYB_BIN" -1 "$TARGET_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
    fi

    setfont /usr/share/consolefonts/Lat7-TerminusBold20x10.psf.gz -C /dev/tty1 2>/dev/null || \
    setfont /usr/share/consolefonts/Lat7-Terminus16.psf.gz -C /dev/tty1 2>/dev/null || true
    printf "\033c\e[?25l" > /dev/tty1 2>/dev/null || true

    DIALOG_IN="/dev/tty1"
    DIALOG_OUT="/dev/tty1"
    export TERM=linux
else
    DIALOG_IN="/dev/stdin"
    DIALOG_OUT="/dev/stdout"
fi

export ESCDELAY=10

if ! command -v dialog >/dev/null 2>&1; then
    echo "Error: 'dialog' package is not installed." >&2
    exit 1
fi

UI_BACKTITLE="Set LED | A,B = OK | X,Y = BACK"

confirm_exit() {
    dialog --backtitle "$UI_BACKTITLE" \
        --title " Exit " \
        --defaultno \
        --yesno "Exit Set LED Manager?" 7 38 \
        < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    [ $? -eq 0 ] && exit 0
}

# ------------------------------------------------------------------------------
# 5. Interactive Instant-Feedback Loop (Native dialog)
# ------------------------------------------------------------------------------
LAST_MSG="Ready."
DEFAULT_ITEM=""

while true; do
    CUR_MODE="$(read_led_mode)"
    LED_LABEL="$(format_led_label "$CUR_MODE")"
    if [ "$CUR_MODE" = "red" ]; then
        [ -z "$DEFAULT_ITEM" ] && DEFAULT_ITEM="2"
    else
        [ -z "$DEFAULT_ITEM" ] && DEFAULT_ITEM="1"
    fi

    if systemctl is-active --quiet batt_led 2>/dev/null; then
        BATT_LABEL="Active"
    else
        BATT_LABEL="Inactive"
    fi

    if [ -f "$MANIFEST_PATH" ]; then
        BACKUP_LABEL="Saved (/etc/set_led_backup)"
        dialog --backtitle "$UI_BACKTITLE" \
            --title " Set LED " \
            --default-item "$DEFAULT_ITEM" \
            --ok-label "Select" \
            --cancel-label "Exit" \
            --menu "\nCurrent LED : $LED_LABEL\nbatt_led.svc: $BATT_LABEL\nBackup      : $BACKUP_LABEL\nStatus      : $LAST_MSG\n\nSelect LED mode (applies live):" 17 58 3 \
            "1" "Green/Blue (Default)" \
            "2" "Red (Night Mode)" \
            "3" "Restore Original Backup" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    else
        BACKUP_LABEL="None (Auto on first change)"
        dialog --backtitle "$UI_BACKTITLE" \
            --title " Set LED " \
            --default-item "$DEFAULT_ITEM" \
            --ok-label "Select" \
            --cancel-label "Exit" \
            --menu "\nCurrent LED : $LED_LABEL\nbatt_led.svc: $BATT_LABEL\nBackup      : $BACKUP_LABEL\nStatus      : $LAST_MSG\n\nSelect LED mode (applies live):" 16 58 2 \
            "1" "Green/Blue (Default)" \
            "2" "Red (Night Mode)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    fi

    RET=$?
    SELECTED="$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')"
    rm -f "$CHOICE_TMP"

    if [ $RET -eq 1 ]; then
        exit 0
    elif [ $RET -eq 255 ]; then
        confirm_exit
        continue
    elif [ $RET -ne 0 ] || [ -z "$SELECTED" ]; then
        continue
    fi

    DEFAULT_ITEM="$SELECTED"
    case "$SELECTED" in
        1)
            dialog --backtitle "$UI_BACKTITLE" --title " Applying " \
                --infobox "\n  Applying Green/Blue (Default)...\n  Please wait." 6 44 \
                < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            apply_led_action "default"
            LAST_MSG="Applied Green/Blue (Default)."
            ;;
        2)
            dialog --backtitle "$UI_BACKTITLE" --title " Applying " \
                --infobox "\n  Applying Red (Night Mode)...\n  Please wait." 6 44 \
                < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            apply_led_action "red"
            LAST_MSG="Applied Red (Night Mode)."
            ;;
        3)
            dialog --backtitle "$UI_BACKTITLE" --title " Restoring " \
                --infobox "\n  Restoring original backup...\n  Please wait." 6 44 \
                < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            apply_led_action "restore"
            LAST_MSG="Restored original backup."
            DEFAULT_ITEM="1"
            ;;
    esac
done
