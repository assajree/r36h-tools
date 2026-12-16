#!/bin/bash
# ==============================================================================
# Tool: Screenshot Setup & Manager for R36H (playOS / ArkOS)
# Archetype: Background Daemon + CLI (Archetype 2 - Flat Side-by-Side)
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# UI Language: 100% Pure ASCII English (Console Font Invariant)
# ==============================================================================

# 1. Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_DIR="$(cd "$(dirname "$REAL_SCRIPT")" && pwd)"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"
DATA_DIR="${SCRIPT_DIR}/screenshot"

SERVICE_NAME="screenshot-daemon.service"
SERVICE_DST="/etc/systemd/system/${SERVICE_NAME}"
APP_DIR="/opt/screenshot"
BIN_DIR="/usr/local/bin"
CLI_DST="${BIN_DIR}/screenshot"
SAVE_DIR="/roms/00_screenshots"

# ------------------------------------------------------------------------------
# Helper Functions (Shared by Auto Mode & TUI)
# ------------------------------------------------------------------------------
is_installed() {
    [ -f "$SERVICE_DST" ] && [ -x "${APP_DIR}/drm_snap" ] && [ -f "${APP_DIR}/screenshot_daemon.py" ] && [ -e "$CLI_DST" ]
}

is_running() {
    systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null
}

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

run_findmanager_auto_mode() {
    echo "=== Screenshot Setup (Auto Mode) ==="
    if is_installed; then
        if ! is_running; then
            echo "Screenshot is installed, but daemon is stopped. Starting ${SERVICE_NAME}..."
            systemctl enable "$SERVICE_NAME" >/dev/null 2>&1 || true
            systemctl start "$SERVICE_NAME" >/dev/null 2>&1
            sleep 0.5
        fi

        if is_running; then
            PID=$(systemctl show -p MainPID --value "$SERVICE_NAME" 2>/dev/null)
            echo "Screenshot already installed and ACTIVE (PID: ${PID:-unknown})."
            echo "Hotkey : Volume Up + Volume Down"
            echo "CLI    : screenshot [delay_sec]"
            echo "Output : ${SAVE_DIR}/"
            return 0
        else
            echo "Error: Screenshot is installed, but failed to start ${SERVICE_NAME}." >&2
            return 1
        fi
    fi

    if [ ! -x "${DATA_DIR}/drm_snap" ] || [ ! -f "${DATA_DIR}/screenshot_daemon.py" ] || [ ! -f "${DATA_DIR}/screenshot-cli" ] || [ ! -f "${DATA_DIR}/screenshot-daemon.service" ]; then
        echo "Error: Missing required files in ${DATA_DIR}" >&2
        return 1
    fi

    echo "Installing Screenshot Daemon & CLI..."
    mkdir -p "$APP_DIR" "$SAVE_DIR" "$BIN_DIR"
    chown -R ark:ark "$SAVE_DIR" 2>/dev/null || true

    cp -f "${DATA_DIR}/drm_snap" "${APP_DIR}/drm_snap"
    cp -f "${DATA_DIR}/screenshot_daemon.py" "${APP_DIR}/screenshot_daemon.py"
    cp -f "${DATA_DIR}/screenshot-cli" "${APP_DIR}/screenshot-cli"
    chmod 755 "${APP_DIR}/drm_snap" "${APP_DIR}/screenshot_daemon.py" "${APP_DIR}/screenshot-cli"
    ln -sf "${APP_DIR}/screenshot-cli" "$CLI_DST"
    rm -f "${BIN_DIR}/drm_snap" /roms/tools/Screenshot.sh /roms/ports/Screenshot.sh 2>/dev/null || true

    cp -f "${DATA_DIR}/screenshot-daemon.service" "$SERVICE_DST"
    systemctl daemon-reload
    systemctl enable "$SERVICE_NAME" >/dev/null 2>&1
    systemctl restart "$SERVICE_NAME"
    sleep 0.5

    if is_running; then
        PID=$(systemctl show -p MainPID --value "$SERVICE_NAME" 2>/dev/null)
        echo "Screenshot Suite installed and started!"
        echo "Status : ACTIVE (PID ${PID:-unknown})"
        echo "Hotkey : Volume Up + Volume Down"
        echo "CLI    : screenshot [delay_sec]"
        echo "Output : ${SAVE_DIR}/"
        return 0
    else
        echo "Error: Files installed, but ${SERVICE_NAME} did not start. Check: journalctl -u ${SERVICE_NAME}" >&2
        return 1
    fi
}

LAUNCHER=$(detect_launcher)
if [ "$LAUNCHER" = "findmanager" ]; then
    run_findmanager_auto_mode
    exit $?
fi

# ------------------------------------------------------------------------------
# Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
# ------------------------------------------------------------------------------
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""
CHOICE_TMP="/tmp/screenshot_choice.$$"
DIALOGRC_TMP="/tmp/screenshot_dialogrc.$$"
GPTK_CONF="/tmp/screenshot_keys.gptk"

cleanup() {
    rm -f "$CHOICE_TMP" "$DIALOGRC_TMP" "$GPTK_CONF" 2>/dev/null || true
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
        pkill -9 -f "gptokeyb" 2>/dev/null || true
        killall -9 gptokeyb 2>/dev/null || true
        sleep 0.1

        cat << 'EOF' > "$GPTK_CONF"
up = up
down = down
left = left
right = right
a = enter
b = enter
x = esc
y = esc
EOF

        TARGET_NAME="$SCRIPT_NAME"
        [ "$TARGET_NAME" = "bash" ] || [ "$TARGET_NAME" = "sh" ] && TARGET_NAME="Screenshot_Setup.sh"
        "$GPTOKEYB_BIN" -1 "$TARGET_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
        sleep 0.2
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

if ! command -v dialog >/dev/null 2>&1; then
    echo "[!] ERROR: 'dialog' package is not installed." >&2
    [ "$IS_SSH" -eq 0 ] && printf "\n[!] ERROR: 'dialog' package is not installed.\n" > /dev/tty1 2>/dev/null && sleep 4
    exit 1
fi

cat << 'EOF' > "$DIALOGRC_TMP"
tag_color = item_color
tag_selected_color = item_selected_color
tag_key_color = item_color
tag_key_selected_color = item_selected_color
EOF
export DIALOGRC="$DIALOGRC_TMP"
export ESCDELAY=10

do_install() {
    if [ ! -x "${DATA_DIR}/drm_snap" ] || [ ! -f "${DATA_DIR}/screenshot_daemon.py" ] || [ ! -f "${DATA_DIR}/screenshot-cli" ]; then
        dialog --backtitle "Screenshot Manager | R36H" --title "Error" \
            --msgbox "\nMissing required files in:\n${DATA_DIR}\n\nPress A or Enter to exit." 10 56 < "$DIALOG_IN" > "$DIALOG_OUT"
        exit 1
    fi

    (
        echo "15" ; echo "XXX" ; echo "Preparing /opt/screenshot and /roms/00_screenshots..." ; echo "XXX"
        mkdir -p "$APP_DIR" "$SAVE_DIR" "$BIN_DIR"
        chown -R ark:ark "$SAVE_DIR" 2>/dev/null || true
        sleep 0.2

        echo "40" ; echo "XXX" ; echo "Installing files into ${APP_DIR}..." ; echo "XXX"
        cp -f "${DATA_DIR}/drm_snap" "${APP_DIR}/drm_snap"
        cp -f "${DATA_DIR}/screenshot_daemon.py" "${APP_DIR}/screenshot_daemon.py"
        cp -f "${DATA_DIR}/screenshot-cli" "${APP_DIR}/screenshot-cli"
        chmod 755 "${APP_DIR}/drm_snap" "${APP_DIR}/screenshot_daemon.py" "${APP_DIR}/screenshot-cli"
        ln -sf "${APP_DIR}/screenshot-cli" "$CLI_DST"
        rm -f "${BIN_DIR}/drm_snap" /roms/tools/Screenshot.sh /roms/ports/Screenshot.sh 2>/dev/null || true
        sleep 0.2

        echo "70" ; echo "XXX" ; echo "Registering screenshot-daemon.service..." ; echo "XXX"
        cp -f "${DATA_DIR}/screenshot-daemon.service" "$SERVICE_DST"
        systemctl daemon-reload
        systemctl enable "$SERVICE_NAME" >/dev/null 2>&1
        sleep 0.2

        echo "90" ; echo "XXX" ; echo "Starting Screenshot Hotkey Daemon..." ; echo "XXX"
        systemctl restart "$SERVICE_NAME"
        sleep 0.8

        echo "100" ; echo "XXX" ; echo "Installation complete!" ; echo "XXX"
        sleep 0.3
    ) | dialog --backtitle "Screenshot Manager | R36H" --title "Installing Screenshot" \
        --gauge "\nPlease wait..." 8 54 0 > "$DIALOG_OUT" 2>/dev/null

    if is_running; then
        PID=$(systemctl show -p MainPID --value "$SERVICE_NAME" 2>/dev/null)
        dialog --backtitle "Screenshot Manager | R36H" --title "Install Complete" \
            --msgbox "\nScreenshot Suite installed and started!\n\nStatus : ACTIVE (PID ${PID})\nHotkey : Volume Up + Volume Down\nCLI    : screenshot [delay_sec]\nOutput : ${SAVE_DIR}/\n\nPress A or Enter to exit." 13 56 < "$DIALOG_IN" > "$DIALOG_OUT"
    else
        dialog --backtitle "Screenshot Manager | R36H" --title "Install Warning" \
            --msgbox "\nFiles installed, but daemon did not start.\nCheck: journalctl -u ${SERVICE_NAME}\n\nPress A or Enter to exit." 10 56 < "$DIALOG_IN" > "$DIALOG_OUT"
    fi
    exit 0
}

do_uninstall() {
    dialog --backtitle "Screenshot Manager | R36H" --title "Confirm Uninstall" \
        --yesno "\nStop and remove Screenshot Daemon & CLI?\n\n(Saved images in ${SAVE_DIR} will be kept.)" 10 56 < "$DIALOG_IN" > "$DIALOG_OUT"
    [ $? -ne 0 ] && return

    (
        echo "25" ; echo "XXX" ; echo "Stopping and disabling service..." ; echo "XXX"
        systemctl stop "$SERVICE_NAME" 2>/dev/null || true
        systemctl disable "$SERVICE_NAME" 2>/dev/null || true
        rm -f "$SERVICE_DST"
        systemctl daemon-reload
        sleep 0.3

        echo "70" ; echo "XXX" ; echo "Removing ${APP_DIR} and CLI symlink..." ; echo "XXX"
        rm -rf "$APP_DIR"
        rm -f "$CLI_DST" "${BIN_DIR}/drm_snap"
        sleep 0.2

        echo "100" ; echo "XXX" ; echo "Uninstall complete!" ; echo "XXX"
        sleep 0.3
    ) | dialog --backtitle "Screenshot Manager | R36H" --title "Uninstalling Screenshot" \
        --gauge "\nPlease wait..." 8 54 0 > "$DIALOG_OUT" 2>/dev/null

    dialog --backtitle "Screenshot Manager | R36H" --title "Uninstall Complete" \
        --msgbox "\nScreenshot Daemon and CLI removed.\n\nSaved screenshots in:\n${SAVE_DIR}\nwere preserved safely.\n\nPress A or Enter to exit." 11 54 < "$DIALOG_IN" > "$DIALOG_OUT"
    exit 0
}

do_status() {
    SVC_STR="INACTIVE"
    is_running && SVC_STR="ACTIVE (Running)"

    BOOT_STR="DISABLED"
    systemctl is-enabled --quiet "$SERVICE_NAME" 2>/dev/null && BOOT_STR="ENABLED"

    PID=$(systemctl show -p MainPID --value "$SERVICE_NAME" 2>/dev/null)
    MEM="N/A"
    if [ -n "$PID" ] && [ "$PID" -gt 0 ] 2>/dev/null; then
        MEM=$(grep VmRSS "/proc/$PID/status" 2>/dev/null | awk '{print $2 " " $3}')
        [ -z "$MEM" ] && MEM="N/A"
    else
        PID="None"
    fi

    COUNT=0
    [ -d "$SAVE_DIR" ] && COUNT=$(find "$SAVE_DIR" -maxdepth 1 -type f -name "*.png" 2>/dev/null | wc -l)

    RECENT=""
    if [ "$COUNT" -gt 0 ]; then
        RECENT=$(ls -1t "$SAVE_DIR"/*.png 2>/dev/null | head -n 4 | xargs -n1 basename 2>/dev/null | sed 's/^/  - /')
    else
        RECENT="  (None)"
    fi

    dialog --backtitle "Screenshot Manager | R36H" --title "Screenshot Status" \
        --msgbox "\nService : ${SVC_STR}\nAutostart: ${BOOT_STR}\nPID / RAM: ${PID} / ${MEM}\nHotkey  : Volume Up + Volume Down\nTotal PNG: ${COUNT} files in ${SAVE_DIR}\n\nRecent Captures:\n${RECENT}\n\nPress A or Enter to continue." 17 58 < "$DIALOG_IN" > "$DIALOG_OUT"
}

# ------------------------------------------------------------------------------
# Main Menu Loop
# ------------------------------------------------------------------------------
while true; do
    if ! is_installed; then
        dialog --backtitle "Screenshot Manager | R36H (drm_snap)" \
            --title "Screenshot Setup" \
            --ok-label "Select" --cancel-label "Exit" \
            --menu "\nScreenshot Daemon is not installed.\nChoose an action:" 12 56 2 \
            "1" "Install Screenshot (Daemon + CLI)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
        RET=$?
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        if [ $RET -eq 1 ]; then
            exit 0
        elif [ $RET -eq 255 ]; then
            dialog --backtitle "Screenshot Manager | R36H" --title "Confirm Exit" \
                --defaultno --yesno "\nAre you sure you want to exit?" 7 44 \
                < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            [ $? -eq 0 ] && exit 0
            continue
        elif [ $RET -ne 0 ]; then
            exit 0
        fi
        [ "$CHOICE" = "1" ] && do_install
    else
        if is_running; then
            STATUS_LINE="Status: ACTIVE | Hotkey: Vol+ + Vol-"
            TOGGLE_LABEL="Stop Hotkey Daemon"
            TOGGLE_TAG="stop"
        else
            STATUS_LINE="Status: STOPPED | Hotkey: Vol+ + Vol-"
            TOGGLE_LABEL="Start Hotkey Daemon"
            TOGGLE_TAG="start"
        fi

        dialog --backtitle "Screenshot Manager | R36H (drm_snap)" \
            --title "Screenshot Setup" \
            --ok-label "Select" --cancel-label "Exit" \
            --menu "\n${STATUS_LINE}\nChoose an action:" 14 56 4 \
            "$TOGGLE_TAG" "$TOGGLE_LABEL" \
            "restart" "Restart Hotkey Daemon" \
            "status" "View Status & Recent Captures" \
            "uninstall" "Uninstall Screenshot" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
        RET=$?
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        if [ $RET -eq 1 ]; then
            exit 0
        elif [ $RET -eq 255 ]; then
            dialog --backtitle "Screenshot Manager | R36H" --title "Confirm Exit" \
                --defaultno --yesno "\nAre you sure you want to exit?" 7 44 \
                < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            [ $? -eq 0 ] && exit 0
            continue
        elif [ $RET -ne 0 ]; then
            exit 0
        fi

        case "$CHOICE" in
            start)
                dialog --backtitle "Screenshot Manager | R36H" --title "Processing..." \
                    --infobox "\n  Starting Screenshot Hotkey Daemon...\n  Please wait." 6 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                systemctl start "$SERVICE_NAME" >/dev/null 2>&1
                sleep 0.5
                dialog --backtitle "Screenshot Manager | R36H" --title "Daemon Started" \
                    --msgbox "\nScreenshot Hotkey Daemon started.\n\nPress A or Enter to continue." 9 48 < "$DIALOG_IN" > "$DIALOG_OUT"
                ;;
            stop)
                dialog --backtitle "Screenshot Manager | R36H" --title "Processing..." \
                    --infobox "\n  Stopping Screenshot Hotkey Daemon...\n  Please wait." 6 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                systemctl stop "$SERVICE_NAME" >/dev/null 2>&1
                dialog --backtitle "Screenshot Manager | R36H" --title "Daemon Stopped" \
                    --msgbox "\nScreenshot Hotkey Daemon stopped.\n\nPress A or Enter to continue." 9 48 < "$DIALOG_IN" > "$DIALOG_OUT"
                ;;
            restart)
                dialog --backtitle "Screenshot Manager | R36H" --title "Processing..." \
                    --infobox "\n  Restarting Screenshot Hotkey Daemon...\n  Please wait." 6 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                systemctl restart "$SERVICE_NAME" >/dev/null 2>&1
                sleep 0.5
                dialog --backtitle "Screenshot Manager | R36H" --title "Daemon Restarted" \
                    --msgbox "\nScreenshot Hotkey Daemon restarted.\n\nPress A or Enter to continue." 9 48 < "$DIALOG_IN" > "$DIALOG_OUT"
                ;;
            status)
                do_status
                ;;
            uninstall)
                do_uninstall
                ;;
        esac
    fi
done
