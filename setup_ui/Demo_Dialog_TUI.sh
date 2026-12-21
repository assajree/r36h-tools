#!/bin/bash
# ==============================================================================
# Template: Standard Native Linux `dialog` + `gptokeyb` TUI (R36H / playOS / ArkOS)
# Controls:
#   - D-Pad Up/Down    : Select menu item
#   - D-Pad Left/Right : Select bottom command button
#   - Button A / B     : Execute currently selected bottom command button
#   - Button X / Y     : Back (Main Menu prompts Confirm before Exit; Sub-menu returns)
# UI Language: 100% Pure ASCII English (Console Font Invariant)
# ==============================================================================

if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

# ------------------------------------------------------------------------------
# 1. Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
# ------------------------------------------------------------------------------
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""
CHOICE_TMP="/tmp/demo_dialog_choice.$$"
GPTK_CONF="/tmp/demo_dialog_keys.gptk"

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
        sleep 0.1

        # Standard R36H TUI keymap: D-Pad + A/B (Execute) + X/Y (Back)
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
        case "$TARGET_NAME" in
            bash|sh|dash|"") TARGET_NAME="Demo_Dialog_TUI.sh" ;;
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

# Eliminate ncurses 1000ms ESC delay so X/Y (Back) responds immediately
export ESCDELAY=10

if ! command -v dialog >/dev/null 2>&1; then
    echo "[!] Error: 'dialog' package is not installed."
    exit 1
fi

# ------------------------------------------------------------------------------
# 2. Sub-Menu Example (3 buttons: <Select>, <Back>, <Exit>)
# ------------------------------------------------------------------------------
show_submenu() {
    local sub_default="1"
    while true; do
        dialog \
            --backtitle "R36H TUI Standard Template" \
            --title "Sub-Menu" \
            --default-item "$sub_default" \
            --ok-label "Select" \
            --extra-button --extra-label "Back" \
            --cancel-label "Exit" \
            --menu "\nUp/Down: Option | Left/Right: Button\nA/B: Execute    | X/Y: Back to Main" \
            14 58 3 \
            "1" "Option A (Sample Action)" \
            "2" "Option B (Progress Gauge)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
        local ret=$?
        local sub_choice
        sub_choice=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')

        # RET=1 (<Exit> + A/B) -> exit immediately; RET=3 (<Back>) or RET=255 (X/Y) -> return
        [ $ret -eq 1 ] && exit 0
        if [ $ret -ne 0 ]; then
            return 0
        fi

        sub_default="$sub_choice"
        case "$sub_choice" in
            "1")
                dialog --backtitle "R36H TUI Standard Template" --title "Processing..." \
                    --infobox "\n  Applying Option A... Please wait." \
                    6 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                sleep 0.6
                dialog --backtitle "R36H TUI Standard Template" --title "Done" \
                    --ok-label "OK" \
                    --msgbox "\nOption A applied!\n\nPress A/B or Enter to continue." \
                    9 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                ;;
            "2")
                (
                    echo "25" ; echo "XXX" ; echo "Preparing..." ; echo "XXX" ; sleep 0.4
                    echo "65" ; echo "XXX" ; echo "Working..."   ; echo "XXX" ; sleep 0.4
                    echo "100"; echo "XXX" ; echo "Complete!"  ; echo "XXX" ; sleep 0.3
                ) | dialog --backtitle "R36H TUI Standard Template" --title "Progress" \
                    --gauge "\nPlease wait..." 8 50 0 > "$DIALOG_OUT" 2>/dev/null
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# 3. Main Menu Loop
# ------------------------------------------------------------------------------
MAIN_DEFAULT="1"
while true; do
    dialog \
        --backtitle "R36H TUI Standard Template" \
        --title "Main Menu" \
        --default-item "$MAIN_DEFAULT" \
        --ok-label "Select" \
        --cancel-label "Exit" \
        --menu "\nUp/Down: Item   | Left/Right: Button\nA/B: Execute    | X/Y: Back" \
        14 58 3 \
        "1" "Open Sub-Menu Example" \
        "2" "Show Info Message" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    RET=$?
    CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')

    if [ $RET -eq 1 ]; then
        # User selected <Exit> with Left/Right and pressed A/B -> exit immediately
        exit 0
    elif [ $RET -eq 255 ]; then
        # User pressed X/Y (Back) on Main Menu -> confirm before exit (default No)
        dialog --backtitle "R36H TUI Standard Template" --title "Confirm Exit" \
            --defaultno --yesno "\nAre you sure you want to exit?" 7 44 \
            < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        if [ $? -eq 0 ]; then
            exit 0
        fi
        continue
    elif [ $RET -ne 0 ]; then
        continue
    fi

    MAIN_DEFAULT="$CHOICE"
    case "$CHOICE" in
        "1")
            show_submenu
            ;;
        "2")
            dialog --backtitle "R36H TUI Standard Template" --title "Info" \
                --ok-label "OK" \
                --msgbox "\nHello from R36H standard TUI!\n\nPress A/B or Enter to continue." \
                9 48 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            ;;
    esac
done
