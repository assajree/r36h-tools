#!/bin/bash
# ==============================================================================
# Tool: Tools Menu Manager for R36H (playOS 4.0 / dArkOS / ArkOS)
# Description: Interactive ncurses TUI to enable or disable the TOOLS category
#              (/roms/tools/) in /etc/emulationstation/es_systems.cfg.
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# ==============================================================================

# Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

ES_SYSTEMS_CFG="/etc/emulationstation/es_systems.cfg"
TOOLS_DIR="/roms/tools"
IMAGES_DIR="/roms/tools/images"
CHOICE_TMP="/tmp/tools_menu_choice"
GPTK_TMP="/tmp/tools_menu_keys.gptk"

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------
detect_launcher() {
    if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
        echo "ssh"
        return 0
    fi

    local pid=$$ comm stat rest ppid
    while [ "$pid" -gt 1 ] 2>/dev/null; do
        read -r comm < "/proc/$pid/comm" 2>/dev/null || break
        case "$comm" in
            playfe)      echo "playfe"; return 0 ;;
            FindManager) echo "findmanager"; return 0 ;;
        esac
        read -r stat < "/proc/$pid/stat" 2>/dev/null || break
        rest="${stat##*) }"
        ppid="${rest#* }"
        ppid="${ppid%% *}"
        [ -z "$ppid" ] || [ "$ppid" = "$pid" ] && break
        pid="$ppid"
    done
    echo "other"
}

is_tools_enabled() {
    [ -f "$ES_SYSTEMS_CFG" ] && grep -q "<name>tools</name>" "$ES_SYSTEMS_CFG" 2>/dev/null
}

enable_tools_menu() {
    if [ ! -f "$ES_SYSTEMS_CFG" ]; then
        return 1
    fi

    mkdir -p "$TOOLS_DIR" "$IMAGES_DIR"
    chown ark:ark "$TOOLS_DIR" "$IMAGES_DIR" 2>/dev/null || true

    if ! is_tools_enabled; then
        cp -f "$ES_SYSTEMS_CFG" "${ES_SYSTEMS_CFG}.bak" 2>/dev/null || true
        python3 - << 'PYEOF'
es_cfg = "/etc/emulationstation/es_systems.cfg"
with open(es_cfg, "r", encoding="utf-8", errors="ignore") as f:
    content = f.read()

if "<name>tools</name>" not in content and "</systemList>" in content:
    tools_block = """\t<system>
\t\t<name>tools</name>
\t\t<fullname>Tools</fullname>
\t\t<path>/roms/tools/</path>
\t\t<extension>.sh .SH</extension>
\t\t<command>sudo bash %ROM%</command>
\t\t<platform>pc</platform>
\t\t<theme>tools</theme>
\t</system>
</systemList>"""
    content = content.replace("</systemList>", tools_block)
    with open(es_cfg, "w", encoding="utf-8", newline="\n") as f:
        f.write(content)
PYEOF
        chown ark:ark "$ES_SYSTEMS_CFG" 2>/dev/null || true
    fi
    sync
    return 0
}

# Auto Mode when launched from FindManager (File app)
LAUNCHER=$(detect_launcher)
if [ "$LAUNCHER" = "findmanager" ]; then
    if is_tools_enabled; then
        echo "Tools menu already enabled."
        exit 0
    fi

    if [ ! -f "$ES_SYSTEMS_CFG" ]; then
        echo "Error: File not found: $ES_SYSTEMS_CFG" >&2
        exit 1
    fi

    if enable_tools_menu; then
        echo "Tools menu enabled successfully."
        echo "Syncing filesystem and rebooting in 3 seconds..."
        sync
        sleep 3
        sync
        systemctl reboot 2>/dev/null || reboot
    else
        echo "Error: Failed to enable tools menu." >&2
        exit 1
    fi
    exit 0
fi

# Detect SSH vs Direct Console
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""

cleanup() {
    rm -f "$CHOICE_TMP" "$GPTK_TMP" 2>/dev/null || true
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
        pkill -9 -f "gptokeyb" 2>/dev/null || true
        killall -9 gptokeyb 2>/dev/null || true

        GPTK_CONF="/opt/inttools/keys.gptk"
        if [ ! -f "$GPTK_CONF" ]; then
            GPTK_CONF="$GPTK_TMP"
            cat << 'EOF' > "$GPTK_CONF"
up = up
down = down
left = left
right = right
a = enter
b = esc
x = space
y = space
select = tab
start = enter
EOF
        fi

        TARGET_NAME="$SCRIPT_NAME"
        if [ "$TARGET_NAME" = "bash" ] || [ "$TARGET_NAME" = "sh" ]; then
            TARGET_NAME="Tools_Menu.sh"
        fi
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

# Ensure dialog binary is available
if ! command -v dialog >/dev/null 2>&1; then
    echo "Error: 'dialog' package is not installed." >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# Helpers (Interactive Mode)
# ------------------------------------------------------------------------------
disable_tools_menu() {
    if [ -f "$ES_SYSTEMS_CFG" ] && is_tools_enabled; then
        cp -f "$ES_SYSTEMS_CFG" "${ES_SYSTEMS_CFG}.bak" 2>/dev/null || true
        python3 - << 'PYEOF'
import re

es_cfg = "/etc/emulationstation/es_systems.cfg"
with open(es_cfg, "r", encoding="utf-8", errors="ignore") as f:
    content = f.read()

pattern = re.compile(
    r"\s*<system>\s*<name>tools</name>.*?</system>",
    re.DOTALL,
)
new_content = pattern.sub("", content)
with open(es_cfg, "w", encoding="utf-8", newline="\n") as f:
    f.write(new_content)
PYEOF
        chown ark:ark "$ES_SYSTEMS_CFG" 2>/dev/null || true
    fi
    sync
    return 0
}

prompt_reboot() {
    local action_label="$1"
    dialog --backtitle "R36H Tools Menu Manager" \
        --title "Success" \
        --yes-label "Reboot Now" \
        --no-label "Later" \
        --yesno "\nTools Menu has been ${action_label}.\n\nConfig: $ES_SYSTEMS_CFG\n\nA system reboot is required for playOS to reload the menu.\n\nReboot system now?" 13 58 < "$DIALOG_IN" > "$DIALOG_OUT"
    if [ $? -eq 0 ]; then
        clear > /dev/tty1 2>/dev/null || true
        systemctl reboot 2>/dev/null || reboot
    fi
}

# ------------------------------------------------------------------------------
# Main TUI Menu
# ------------------------------------------------------------------------------
if is_tools_enabled; then
    STATUS_TEXT="ENABLED (/roms/tools/)"
    ACTION_TEXT="Disable Tools Menu"
else
    STATUS_TEXT="DISABLED"
    ACTION_TEXT="Enable Tools Menu (/roms/tools/)"
fi

dialog --backtitle "R36H Tools Menu Manager" \
    --title "Tools Menu Setup" \
    --ok-label "Select" \
    --cancel-label "Exit" \
    --menu "\nCurrent Status: $STATUS_TEXT\n\nChoose an action:" 13 56 1 \
    "1" "$ACTION_TEXT" \
    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

RET=$?
SELECTED=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
rm -f "$CHOICE_TMP"

if [ $RET -ne 0 ] || [ "$SELECTED" != "1" ]; then
    exit 0
fi

if is_tools_enabled; then
    if disable_tools_menu; then
        prompt_reboot "DISABLED"
    fi
else
    if enable_tools_menu; then
        prompt_reboot "ENABLED"
    elif [ ! -f "$ES_SYSTEMS_CFG" ]; then
        dialog --backtitle "R36H Tools Menu Manager" \
            --title "Error" \
            --ok-label "Exit" \
            --msgbox "\nFile not found:\n$ES_SYSTEMS_CFG" 9 54 < "$DIALOG_IN" > "$DIALOG_OUT"
    fi
fi

exit 0
