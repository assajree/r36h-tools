#!/bin/bash
# ==============================================================================
# Tool: Power Button Setup & Manager for R36H (playOS / dArkOS / ArkOS)
# Description: All-in-One ncurses TUI manager for Power Button Daemon.
#              Configures hold duration, shutdown countdown, and short press.
# Archetype: Archetype 2 (Background Daemon, Side-by-Side Ports/Tools)
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# ==============================================================================

# Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

# ------------------------------------------------------------------------------
# Dynamic Location & Target Resolution
# ------------------------------------------------------------------------------
REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_DIR="$(cd "$(dirname "$REAL_SCRIPT")" && pwd)"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

if [ -d "$SCRIPT_DIR/power_button" ]; then
    # Standard Side-by-Side mode (e.g. /roms/ports/ or /roms/tools/)
    BASE_MENU_DIR="$SCRIPT_DIR"
    POWER_BUTTON_DIR="$SCRIPT_DIR/power_button"
elif [ "$(basename "$SCRIPT_DIR")" = "power_button" ]; then
    # Running directly from inside internal subfolder
    BASE_MENU_DIR="$(dirname "$SCRIPT_DIR")"
    POWER_BUTTON_DIR="$SCRIPT_DIR"
else
    POWER_BUTTON_DIR="$SCRIPT_DIR"
    if [ -d "/roms/ports" ]; then
        BASE_MENU_DIR="/roms/ports"
    elif [ -d "/roms/tools" ]; then
        BASE_MENU_DIR="/roms/tools"
    else
        BASE_MENU_DIR="$SCRIPT_DIR"
    fi
fi

APP_DIR="$POWER_BUTTON_DIR/app"
DAEMON_DIR="$POWER_BUTTON_DIR/daemon"
STATUS_CONF="$APP_DIR/status.conf"
GLOBAL_CONF="/etc/power_button.conf"
CHOICE_TMP="/tmp/power_button_choice"

TARGET_DAEMON="/usr/local/bin/power_button_daemon.py"
TARGET_COUNTDOWN="/usr/local/bin/countdown_ui"
TARGET_SERVICE="/etc/systemd/system/power-button-daemon.service"

mkdir -p "$APP_DIR" "$DAEMON_DIR"

# ------------------------------------------------------------------------------
# Configuration & Daemon Helpers (Shared by Auto Mode, CLI & TUI)
# ------------------------------------------------------------------------------
CUR_HOLD="1.0"
CUR_COUNTDOWN="3"
CUR_SHORT="sleep"

read_current_config() {
    if [ -f "$GLOBAL_CONF" ]; then
        local h=$(grep -E "^HOLD_SECONDS=" "$GLOBAL_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        local c=$(grep -E "^COUNTDOWN_SECONDS=" "$GLOBAL_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        local s=$(grep -E "^SHORT_PRESS_ACTION=" "$GLOBAL_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        [ -n "$h" ] && CUR_HOLD="$h"
        [ -n "$c" ] && CUR_COUNTDOWN="$c"
        [ -n "$s" ] && CUR_SHORT="$s"
    elif [ -f "$STATUS_CONF" ]; then
        local h=$(grep -E "^HOLD_SECONDS=" "$STATUS_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        local c=$(grep -E "^COUNTDOWN_SECONDS=" "$STATUS_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        local s=$(grep -E "^SHORT_PRESS_ACTION=" "$STATUS_CONF" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r')
        [ -n "$h" ] && CUR_HOLD="$h"
        [ -n "$c" ] && CUR_COUNTDOWN="$c"
        [ -n "$s" ] && CUR_SHORT="$s"
    fi
}

save_config() {
    local h="$1"
    local c="$2"
    local s="$3"

    CUR_HOLD="$h"
    CUR_COUNTDOWN="$c"
    CUR_SHORT="$s"

    cat << EOF > "$GLOBAL_CONF"
# Power Button Daemon Global Configuration
HOLD_SECONDS=$h
COUNTDOWN_SECONDS=$c
SHORT_PRESS_ACTION=$s
EOF

    cat << EOF > "$STATUS_CONF"
# Power Button Status Configuration
INSTALLED=true
HOLD_SECONDS=$h
COUNTDOWN_SECONDS=$c
SHORT_PRESS_ACTION=$s
EOF
    chmod 644 "$GLOBAL_CONF" "$STATUS_CONF" 2>/dev/null || true

    if systemctl is-active --quiet power-button-daemon.service 2>/dev/null; then
        systemctl restart power-button-daemon.service 2>/dev/null || true
    fi
}

is_daemon_installed() {
    if [ -f "$TARGET_SERVICE" ] && [ -f "$TARGET_DAEMON" ]; then
        return 0
    fi
    return 1
}

sync_installed_daemon() {
    local silent="${1:-0}"
    local needs_sync=0
    local service_changed=0

    if [ -f "$DAEMON_DIR/power_button_daemon.py" ]; then
        if [ ! -f "$TARGET_DAEMON" ] || ! cmp -s "$DAEMON_DIR/power_button_daemon.py" "$TARGET_DAEMON"; then
            needs_sync=1
        fi
    fi

    if [ -f "$DAEMON_DIR/countdown_ui" ]; then
        if [ ! -f "$TARGET_COUNTDOWN" ] || ! cmp -s "$DAEMON_DIR/countdown_ui" "$TARGET_COUNTDOWN"; then
            needs_sync=1
        fi
    fi

    if [ -f "$DAEMON_DIR/power-button-daemon.service" ]; then
        if [ ! -f "$TARGET_SERVICE" ] || ! cmp -s "$DAEMON_DIR/power-button-daemon.service" "$TARGET_SERVICE"; then
            needs_sync=1
            service_changed=1
        fi
    fi

    [ "$needs_sync" -eq 0 ] && return 0

    if [ "$silent" -eq 1 ]; then
        echo "New daemon files detected. Updating Power Button Daemon..."
    else
        run_dialog --title " Updating Daemon " \
            --infobox "New daemon files detected.\nUpdating Power Button Daemon..." 6 44
    fi

    if [ -f "$DAEMON_DIR/power_button_daemon.py" ]; then
        cp -f "$DAEMON_DIR/power_button_daemon.py" "$TARGET_DAEMON"
        chmod 755 "$TARGET_DAEMON"
    fi

    if [ -f "$DAEMON_DIR/countdown_ui" ]; then
        cp -f "$DAEMON_DIR/countdown_ui" "$TARGET_COUNTDOWN"
        chmod 755 "$TARGET_COUNTDOWN"
    fi

    if [ "$service_changed" -eq 1 ]; then
        cp -f "$DAEMON_DIR/power-button-daemon.service" "$TARGET_SERVICE"
        chmod 644 "$TARGET_SERVICE"
        systemctl daemon-reload 2>/dev/null || true
    fi

    if systemctl is-enabled --quiet power-button-daemon.service 2>/dev/null || systemctl is-active --quiet power-button-daemon.service 2>/dev/null; then
        systemctl restart power-button-daemon.service 2>/dev/null || true
    fi
}

perform_install() {
    local hold="$1"
    local count="$2"
    local short="$3"

    # Copy daemon script and countdown binary
    if [ -f "$DAEMON_DIR/power_button_daemon.py" ]; then
        cp -f "$DAEMON_DIR/power_button_daemon.py" "$TARGET_DAEMON"
    else
        echo "Error: Daemon source not found!" >&2
        return 1
    fi
    chmod 755 "$TARGET_DAEMON"

    if [ -f "$DAEMON_DIR/countdown_ui" ]; then
        cp -f "$DAEMON_DIR/countdown_ui" "$TARGET_COUNTDOWN"
        chmod 755 "$TARGET_COUNTDOWN"
    fi

    # Save initial configuration
    save_config "$hold" "$count" "$short"

    # Install systemd unit
    if [ -f "$DAEMON_DIR/power-button-daemon.service" ]; then
        cp -f "$DAEMON_DIR/power-button-daemon.service" "$TARGET_SERVICE"
    else
        cat << 'EOF' > "$TARGET_SERVICE"
[Unit]
Description=Power Button Hold-to-Shutdown Daemon for R36H
After=multi-user.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /usr/local/bin/power_button_daemon.py
Restart=always
RestartSec=3
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
    fi
    chmod 644 "$TARGET_SERVICE"

    # Enable and start service
    systemctl daemon-reload
    systemctl enable power-button-daemon.service >/dev/null 2>&1 || true
    systemctl restart power-button-daemon.service

    # Sync launcher to active menu if running side-by-side
    if [ -d "$BASE_MENU_DIR" ] && [ "$BASE_MENU_DIR" != "$SCRIPT_DIR" ]; then
        cp -f "$REAL_SCRIPT" "$BASE_MENU_DIR/Power_Button_Setup.sh" 2>/dev/null || true
        chmod 755 "$BASE_MENU_DIR/Power_Button_Setup.sh" 2>/dev/null || true
    fi

    return 0
}

# ------------------------------------------------------------------------------
# Launcher Detection, CLI Status & FindManager Auto Mode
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
    if ! is_daemon_installed; then
        echo "Power Button Daemon: NOT installed."
        return 0
    fi
    read_current_config
    local s_status="stopped"
    systemctl is-active --quiet power-button-daemon.service 2>/dev/null && s_status="active"
    echo "Power Button Daemon: installed ($s_status)"
    echo "Hold Duration      : ${CUR_HOLD}s"
    echo "Shutdown Countdown : ${CUR_COUNTDOWN}s"
    echo "Short Press Action : ${CUR_SHORT}"
    return 0
}

run_auto_mode() {
    echo "=== Power Button Setup (Auto Mode) ==="
    if is_daemon_installed; then
        sync_installed_daemon 1
        if ! systemctl is-active --quiet power-button-daemon.service 2>/dev/null; then
            echo "Daemon is installed, but service is stopped. Starting power-button-daemon.service..."
            systemctl enable power-button-daemon.service >/dev/null 2>&1 || true
            systemctl start power-button-daemon.service >/dev/null 2>&1 || true
            sleep 0.5
        fi

        read_current_config
        if systemctl is-active --quiet power-button-daemon.service 2>/dev/null; then
            local pid
            pid=$(systemctl show -p MainPID --value power-button-daemon.service 2>/dev/null)
            echo "Power Button Daemon already installed and ACTIVE (PID: ${pid:-unknown})."
            echo "Hold Duration      : ${CUR_HOLD}s"
            echo "Shutdown Countdown : ${CUR_COUNTDOWN}s"
            echo "Short Press Action : ${CUR_SHORT}"
            return 0
        else
            echo "Error: Power Button Daemon is installed, but failed to start." >&2
            return 1
        fi
    fi

    if [ ! -f "$DAEMON_DIR/power_button_daemon.py" ]; then
        echo "Error: Missing required daemon files in $DAEMON_DIR" >&2
        return 1
    fi

    echo "Installing Power Button Daemon (Default: Hold=1.0s, Timer=3s, Short=sleep)..."
    perform_install "1.0" "3" "sleep" || return 1
    sleep 0.5

    if systemctl is-active --quiet power-button-daemon.service 2>/dev/null; then
        local pid
        pid=$(systemctl show -p MainPID --value power-button-daemon.service 2>/dev/null)
        echo "Power Button Daemon installed and ACTIVE (PID: ${pid:-unknown})."
        echo "Hold Duration      : 1.0s"
        echo "Shutdown Countdown : 3s"
        echo "Short Press Action : sleep"
        return 0
    else
        echo "Error: Files installed, but power-button-daemon.service did not start." >&2
        return 1
    fi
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

# Detect SSH vs Direct Console
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""

# ------------------------------------------------------------------------------
# Lifecycle & Gamepad Input Helpers (Native tty1 + gptokeyb, Zero fb0_mirror)
# ------------------------------------------------------------------------------
cleanup() {
    rm -f "$CHOICE_TMP" "/tmp/power_button_keys.gptk" 2>/dev/null || true
    if [ -n "$GPTOKEYB_PID" ]; then
        kill -9 "$GPTOKEYB_PID" 2>/dev/null || true
    fi
    pkill -9 -f "gptokeyb.*$SCRIPT_NAME" 2>/dev/null || true

    if [ "$IS_SSH" -eq 0 ]; then
        printf "\033c\e[?25h" > /dev/tty1 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM HUP

# Setup TTY display routing & Controller Bridge
if [ "$IS_SSH" -eq 0 ]; then
    if [ -x "/opt/inttools/gptokeyb" ]; then
        GPTOKEYB_BIN="/opt/inttools/gptokeyb"
    elif [ -x "/usr/local/bin/gptokeyb" ]; then
        GPTOKEYB_BIN="/usr/local/bin/gptokeyb"
    elif command -v gptokeyb >/dev/null 2>&1; then
        GPTOKEYB_BIN="$(command -v gptokeyb)"
    fi

    if [ -n "$GPTOKEYB_BIN" ]; then
        chmod 666 /dev/uinput 2>/dev/null || true
        export SDL_GAMECONTROLLERCONFIG_FILE="/opt/inttools/gamecontrollerdb.txt"
        pkill -9 -f "gptokeyb.*$SCRIPT_NAME" 2>/dev/null || true

        GPTK_CONF="/tmp/power_button_keys.gptk"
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

        "$GPTOKEYB_BIN" -1 "$SCRIPT_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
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

# Ensure dialog binary is available
if ! command -v dialog >/dev/null 2>&1; then
    echo "Error: 'dialog' package is not installed." >&2
    exit 1
fi

UI_BACKTITLE="Power Button | A,B = OK | X,Y = BACK"

# Universal Dialog Wrapper: Guarantees routing to /dev/tty1 or terminal
run_dialog() {
    dialog --backtitle "$UI_BACKTITLE" "$@" < "$DIALOG_IN" > "$DIALOG_OUT"
}

# ------------------------------------------------------------------------------
# Action Handlers: Uninstall
# ------------------------------------------------------------------------------

perform_uninstall() {
    systemctl stop power-button-daemon.service 2>/dev/null || true
    systemctl disable power-button-daemon.service 2>/dev/null || true
    rm -f "$TARGET_SERVICE" "$TARGET_DAEMON" "$TARGET_COUNTDOWN" "$GLOBAL_CONF" 2>/dev/null || true
    systemctl daemon-reload

    cat << EOF > "$STATUS_CONF"
# Power Button Status Configuration
INSTALLED=false
EOF
    chmod 644 "$STATUS_CONF" 2>/dev/null || true
    return 0
}

# ------------------------------------------------------------------------------
# Dialog TUI Menus
# ------------------------------------------------------------------------------
confirm_and_install() {
    local hold="$1"
    local count="$2"
    local short="$3"

    run_dialog --title " Review Settings " \
        --yesno "Install Power Button Daemon with these settings?\n\n  - Hold Duration : ${hold}s\n  - Shutdown Timer: ${count}s\n  - Short Press   : ${short}\n\nProceed with installation?" \
        12 54
    [ $? -ne 0 ] && return 1

    perform_install "$hold" "$count" "$short"

    run_dialog --title " Done " \
        --msgbox "Setup complete." \
        7 32
    exit 0
}

run_custom_wizard() {
    # Step 1: Hold Duration
    run_dialog --title " Setup Wizard (Step 1/3): Hold Duration " \
        --ok-label "Select" \
        --extra-button --extra-label "Back" \
        --cancel-label "Exit" \
        --menu "Select how long the power button must be held before starting shutdown countdown:" \
        14 58 3 \
        "1.0" "1.0 Second  (Quick Hold)" \
        "2.0" "2.0 Seconds (Standard Hold)" \
        "3.0" "3.0 Seconds (Long Hold - Prevent Accidental)" \
        2> "$CHOICE_TMP"
    local ret=$?
    [ $ret -eq 1 ] && exit 0
    [ $ret -ne 0 ] && return 1
    local wiz_hold=$(cat "$CHOICE_TMP")

    # Step 2: Countdown Duration
    run_dialog --title " Setup Wizard (Step 2/3): Shutdown Countdown " \
        --ok-label "Select" \
        --extra-button --extra-label "Back" \
        --cancel-label "Exit" \
        --menu "Select shutdown countdown duration (cancellable via A, B, X, Y buttons):" \
        15 58 4 \
        "0"  "0 Seconds  (Instant Shutdown)" \
        "3"  "3 Seconds  (Quick Countdown)" \
        "5"  "5 Seconds  (Standard Countdown)" \
        "10" "10 Seconds (Safe Countdown)" \
        2> "$CHOICE_TMP"
    ret=$?
    [ $ret -eq 1 ] && exit 0
    [ $ret -ne 0 ] && return 1
    local wiz_count=$(cat "$CHOICE_TMP")

    # Step 3: Short Press Action
    run_dialog --title " Setup Wizard (Step 3/3): Short Press Action " \
        --ok-label "Select" \
        --extra-button --extra-label "Back" \
        --cancel-label "Exit" \
        --menu "Select action when power button is pressed quickly (< Hold Time):" \
        14 58 3 \
        "sleep"      "Sleep      (System Suspend)" \
        "screen_off" "Screen Off (Turn Off LCD Backlight)" \
        "none"       "None       (Ignore Short Press)" \
        2> "$CHOICE_TMP"
    ret=$?
    [ $ret -eq 1 ] && exit 0
    [ $ret -ne 0 ] && return 1
    local wiz_short=$(cat "$CHOICE_TMP")

    confirm_and_install "$wiz_hold" "$wiz_count" "$wiz_short"
}

confirm_exit() {
    run_dialog --title " Exit " \
        --defaultno \
        --yesno "Exit Power Button Manager?" 7 38
    [ $? -eq 0 ] && exit 0
}

show_not_installed_menu() {
    while true; do
        run_dialog --title " Main Setup Menu " \
            --ok-label "Select" \
            --cancel-label "Exit" \
            --menu "Power Button Daemon is NOT installed.\nChoose an action below:" \
            13 54 1 \
            "1" "Install Power Button Daemon" \
            2> "$CHOICE_TMP"

        local ret=$?
        if [ $ret -eq 1 ]; then
            exit 0
        elif [ $ret -eq 255 ]; then
            confirm_exit
            continue
        elif [ $ret -ne 0 ]; then
            continue
        fi

        local choice=$(cat "$CHOICE_TMP")
        if [ "$choice" = "1" ]; then
            run_dialog --title " Choose Install Mode " \
                --ok-label "Select" \
                --extra-button --extra-label "Back" \
                --cancel-label "Exit" \
                --menu "Select your preferred installation method:" \
                13 58 2 \
                "1" "Default (Hold 1s, Timer 3s, Sleep)" \
                "2" "Custom Setup (Step-by-Step)" \
                2> "$CHOICE_TMP"
            local mode_ret=$?
            if [ $mode_ret -eq 1 ]; then
                exit 0
            elif [ $mode_ret -eq 0 ]; then
                local mode_choice=$(cat "$CHOICE_TMP")
                if [ "$mode_choice" = "1" ]; then
                    confirm_and_install "1.0" "3" "sleep"
                elif [ "$mode_choice" = "2" ]; then
                    run_custom_wizard
                fi
            fi
        fi
    done
}

show_installed_menu() {
    sync_installed_daemon
    while true; do
        read_current_config
        local s_status="Active"
        systemctl is-active --quiet power-button-daemon.service 2>/dev/null || s_status="Stopped"

        run_dialog --title " Main Management Menu " \
            --ok-label "Select" \
            --cancel-label "Exit" \
            --menu "Service: [ $s_status ]\nCurrent: Hold=${CUR_HOLD}s | Timer=${CUR_COUNTDOWN}s | Short=${CUR_SHORT}\n\nSelect an option to configure:" \
            15 58 4 \
            "1" "Configure Hold Time" \
            "2" "Configure Countdown Duration" \
            "3" "Configure Short Press Action" \
            "4" "Uninstall Power Button" \
            2> "$CHOICE_TMP"

        local ret=$?
        if [ $ret -eq 1 ]; then
            exit 0
        elif [ $ret -eq 255 ]; then
            confirm_exit
            continue
        elif [ $ret -ne 0 ]; then
            continue
        fi

        local choice=$(cat "$CHOICE_TMP")
        case "$choice" in
            1)
                run_dialog --title " Hold Duration " \
                    --default-item "$CUR_HOLD" \
                    --ok-label "Select" \
                    --extra-button --extra-label "Back" \
                    --cancel-label "Exit" \
                    --menu "Select how long power button must be held to trigger shutdown:" \
                    14 58 3 \
                    "1.0" "1.0 Second  (Quick Hold)" \
                    "2.0" "2.0 Seconds (Standard Hold)" \
                    "3.0" "3.0 Seconds (Long Hold - Prevent Accidental)" \
                    2> "$CHOICE_TMP"
                local sub_ret=$?
                [ $sub_ret -eq 1 ] && exit 0
                if [ $sub_ret -eq 0 ]; then
                    local new_hold=$(cat "$CHOICE_TMP")
                    save_config "$new_hold" "$CUR_COUNTDOWN" "$CUR_SHORT"
                    run_dialog --title " Setting Saved " \
                        --msgbox "Hold Duration updated to ${new_hold}s.\n\nPress A or Enter to continue." 8 46
                fi
                ;;
            2)
                run_dialog --title " Shutdown Countdown " \
                    --default-item "$CUR_COUNTDOWN" \
                    --ok-label "Select" \
                    --extra-button --extra-label "Back" \
                    --cancel-label "Exit" \
                    --menu "Select countdown duration before graceful shutdown:" \
                    15 58 4 \
                    "0"  "0 Seconds  (Instant Shutdown)" \
                    "3"  "3 Seconds  (Quick Countdown)" \
                    "5"  "5 Seconds  (Standard Countdown)" \
                    "10" "10 Seconds (Safe Countdown)" \
                    2> "$CHOICE_TMP"
                local sub_ret=$?
                [ $sub_ret -eq 1 ] && exit 0
                if [ $sub_ret -eq 0 ]; then
                    local new_count=$(cat "$CHOICE_TMP")
                    save_config "$CUR_HOLD" "$new_count" "$CUR_SHORT"
                    run_dialog --title " Setting Saved " \
                        --msgbox "Shutdown Countdown updated to ${new_count}s.\n\nPress A or Enter to continue." 8 46
                fi
                ;;
            3)
                run_dialog --title " Short Press Action " \
                    --default-item "$CUR_SHORT" \
                    --ok-label "Select" \
                    --extra-button --extra-label "Back" \
                    --cancel-label "Exit" \
                    --menu "Select action when power button is pressed briefly:" \
                    14 58 3 \
                    "sleep"      "Sleep      (System Suspend)" \
                    "screen_off" "Screen Off (Turn Off LCD Backlight)" \
                    "none"       "None       (Ignore Short Press)" \
                    2> "$CHOICE_TMP"
                local sub_ret=$?
                [ $sub_ret -eq 1 ] && exit 0
                if [ $sub_ret -eq 0 ]; then
                    local new_short=$(cat "$CHOICE_TMP")
                    save_config "$CUR_HOLD" "$CUR_COUNTDOWN" "$new_short"
                    run_dialog --title " Setting Saved " \
                        --msgbox "Short Press Action updated to ${new_short}.\n\nPress A or Enter to continue." 8 46
                fi
                ;;
            4)
                run_dialog --title " Uninstall Daemon " \
                    --yesno "Are you sure you want to stop and completely uninstall the Power Button Daemon from your system?" \
                    8 54
                if [ $? -eq 0 ]; then
                    perform_uninstall
                    run_dialog --title " Uninstalled " \
                        --msgbox "Power Button Daemon has been completely uninstalled.\n\nPress A or Enter to exit." \
                        9 48
                    exit 0
                fi
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Entrypoint Main
# ------------------------------------------------------------------------------
if is_daemon_installed; then
    show_installed_menu
else
    show_not_installed_menu
fi

exit 0
