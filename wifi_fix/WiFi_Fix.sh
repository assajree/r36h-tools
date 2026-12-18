#!/bin/bash
# ==============================================================================
# Tool: WiFi_Fix (Post-Install Wi-Fi Stability & Diagnostics for playOS 4.0)
# Description: One-shot script to disable Realtek USB Wi-Fi power saving,
#              disable NetworkManager Wi-Fi powersave & random scan MAC,
#              patch wifi_monitor.sh auto-kill timeout, and print diagnostics.
# Author: playOS Tools Suite
# Archetype: Archetype 3 (One-Shot Interactive + FindManager Auto Mode)
# ==============================================================================

# 1. Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

# 2. Pure-Bash Bottom-Up Launcher Detection (BEFORE any TTY/dialog/gptokeyb)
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

LAUNCHER=$(detect_launcher)

MODE="apply"
for arg in "$@"; do
    case "$arg" in
        --auto)    MODE="apply" ;;
        --status)  MODE="status" ;;
        --restore) MODE="restore" ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--auto | --status | --restore]"
            echo "  --auto     Apply all Wi-Fi stability tweaks and show diagnostics (default)"
            echo "  --status   Show current Wi-Fi config and diagnostics without modifying files"
            echo "  --restore  Restore .bak backups and remove custom Wi-Fi Fix configs"
            exit 0
            ;;
    esac
done

# ------------------------------------------------------------------------------
# Core Apply / Restore / Diagnostics Helpers
# ------------------------------------------------------------------------------
MODPROBE_8821="/etc/modprobe.d/8821cu.conf"
MODPROBE_NOPOWER="/etc/modprobe.d/99-wifi-no-powersave.conf"
NM_POWERSAVE="/etc/NetworkManager/conf.d/wifi-powersave-off.conf"
NM_SCAN_MAC="/etc/NetworkManager/conf.d/99-wifi-scan-mac.conf"
WIFI_MONITOR="/usr/local/bin/wifi_monitor.sh"

REPORT_LINES=()
add_line() {
    REPORT_LINES+=("$1")
}

apply_tweaks() {
    add_line "[1/4] Realtek Driver & USB Autosuspend"

    mkdir -p /etc/modprobe.d
    if [ -f "$MODPROBE_8821" ] && [ ! -f "${MODPROBE_8821}.bak" ]; then
        cp -f "$MODPROBE_8821" "${MODPROBE_8821}.bak" 2>/dev/null || true
    fi
    cat << 'EOF' > "$MODPROBE_8821"
options 8821cu rtw_power_mgnt=0 rtw_ips_mode=0 rtw_enusbss=0 rtw_btcoex_enable=0
EOF
    chmod 644 "$MODPROBE_8821"
    add_line "  [OK] $MODPROBE_8821 (8821cu no-powersave + btcoex=0)"

    if [ -f "$MODPROBE_NOPOWER" ] && [ ! -f "${MODPROBE_NOPOWER}.bak" ]; then
        cp -f "$MODPROBE_NOPOWER" "${MODPROBE_NOPOWER}.bak" 2>/dev/null || true
    fi
    cat << 'EOF' > "$MODPROBE_NOPOWER"
options 8188eu rtw_power_mgnt=0 rtw_enusbss=0
options 8188fu rtw_power_mgnt=0 rtw_enusbss=0
options usbcore autosuspend=-1
EOF
    chmod 644 "$MODPROBE_NOPOWER"
    add_line "  [OK] $MODPROBE_NOPOWER (8188eu/fu + usbcore.autosuspend=-1)"

    # Apply live USB power control = on for USB hub/dongle devices
    for pwr in /sys/bus/usb/devices/*/power/control; do
        if [ -w "$pwr" ]; then
            echo "on" > "$pwr" 2>/dev/null || true
        fi
    done

    add_line "[2/4] NetworkManager Wi-Fi Settings"
    mkdir -p /etc/NetworkManager/conf.d
    if [ -f "$NM_POWERSAVE" ] && [ ! -f "${NM_POWERSAVE}.bak" ]; then
        cp -f "$NM_POWERSAVE" "${NM_POWERSAVE}.bak" 2>/dev/null || true
    fi
    cat << 'EOF' > "$NM_POWERSAVE"
[connection]
wifi.powersave = 2
EOF
    chmod 644 "$NM_POWERSAVE"

    cat << 'EOF' > "$NM_SCAN_MAC"
[device]
wifi.scan-rand-mac-address=no
EOF
    chmod 644 "$NM_SCAN_MAC"
    add_line "  [OK] wifi.powersave=2 & scan-rand-mac-address=no"

    if command -v nmcli >/dev/null 2>&1; then
        nmcli general reload 2>/dev/null || true
    fi

    add_line "[3/4] Patch wifi_monitor.sh (Disable Auto-Kill)"
    if [ -f "$WIFI_MONITOR" ]; then
        if [ ! -f "${WIFI_MONITOR}.bak" ]; then
            cp -f "$WIFI_MONITOR" "${WIFI_MONITOR}.bak" 2>/dev/null || true
        fi
        local patched=0
        if grep -q "MONITOR_TIMEOUT=600" "$WIFI_MONITOR" 2>/dev/null; then
            sed -i 's/MONITOR_TIMEOUT=600/MONITOR_TIMEOUT=999999/g' "$WIFI_MONITOR"
            patched=1
        fi
        if grep -qE '^[[:space:]]*\[ \$reconnected -eq 0 \].*Monitor_Disable_Wifi' "$WIFI_MONITOR" 2>/dev/null; then
            sed -i 's|^\([[:space:]]*\)\(\[ \$reconnected -eq 0 \].*Monitor_Disable_Wifi.*\)$|\1# Disabled by WiFi_Fix to keep Wi-Fi active when idle\n\1# \2|' "$WIFI_MONITOR"
            patched=1
        fi
        if [ "$patched" -eq 1 ]; then
            if systemctl is-active --quiet wifi_monitor.service 2>/dev/null; then
                systemctl restart wifi_monitor.service 2>/dev/null || true
            fi
            add_line "  [OK] Patched $WIFI_MONITOR (no auto-kill) & restarted service"
        else
            add_line "  [OK] $WIFI_MONITOR already patched"
        fi
    else
        add_line "  [--] $WIFI_MONITOR not present (skipped)"
    fi
}

restore_tweaks() {
    add_line "[Restore] Reverting WiFi_Fix Changes"
    for f in "$MODPROBE_8821" "$MODPROBE_NOPOWER" "$NM_POWERSAVE" "$WIFI_MONITOR"; do
        if [ -f "${f}.bak" ]; then
            mv -f "${f}.bak" "$f"
            add_line "  [OK] Restored ${f} from .bak"
        fi
    done
    if [ -f "$NM_SCAN_MAC" ]; then
        rm -f "$NM_SCAN_MAC"
        add_line "  [OK] Removed $NM_SCAN_MAC"
    fi
    if systemctl is-active --quiet wifi_monitor.service 2>/dev/null; then
        systemctl restart wifi_monitor.service 2>/dev/null || true
    fi
    if command -v nmcli >/dev/null 2>&1; then
        nmcli general reload 2>/dev/null || true
    fi
}

collect_diagnostics() {
    add_line "[4/4] Wi-Fi Diagnostics"

    # Driver & USB ID
    local drv="none" usb_id="unknown"
    if [ -L /sys/class/net/wlan0/device/driver ]; then
        drv=$(basename "$(readlink -f /sys/class/net/wlan0/device/driver 2>/dev/null)" 2>/dev/null)
    fi
    if [ -f /sys/class/net/wlan0/device/uevent ]; then
        usb_id=$(grep -E '^PRODUCT=' /sys/class/net/wlan0/device/uevent 2>/dev/null | cut -d= -f2)
    fi
    if [ "$usb_id" = "unknown" ] && command -v lsusb >/dev/null 2>&1; then
        usb_id=$(lsusb 2>/dev/null | grep -ivE "Linux Foundation|root hub" | head -n 1 | awk '{print $6}')
    fi
    add_line "  Driver / USB  : ${drv} (${usb_id:-N/A})"

    # Active module parameters
    local mod_name=""
    case "$drv" in
        rtl8821cu|8821cu) mod_name="8821cu" ;;
        rtl8188eu|8188eu) mod_name="8188eu" ;;
        rtl8188fu|8188fu) mod_name="8188fu" ;;
    esac
    if [ -n "$mod_name" ] && [ -d "/sys/module/$mod_name/parameters" ]; then
        local pm ips usbss bt
        pm=$(cat "/sys/module/$mod_name/parameters/rtw_power_mgnt" 2>/dev/null || echo "-")
        ips=$(cat "/sys/module/$mod_name/parameters/rtw_ips_mode" 2>/dev/null || echo "-")
        usbss=$(cat "/sys/module/$mod_name/parameters/rtw_enusbss" 2>/dev/null || echo "-")
        bt=$(cat "/sys/module/$mod_name/parameters/rtw_btcoex_enable" 2>/dev/null || echo "-")
        add_line "  Module Params : pwr=$pm ips=$ips usbss=$usbss btcoex=$bt"
    fi

    # Connection & IP
    local ip_addr="No IP" ssid="Not connected" chan="-" sig="-" bssid="-"
    ip_addr=$(ip -4 addr show wlan0 2>/dev/null | awk '/inet / {print $2; exit}')
    [ -z "$ip_addr" ] && ip_addr="No IP"

    if command -v nmcli >/dev/null 2>&1; then
        local active_line
        active_line=$(nmcli -t -f IN-USE,SSID,BSSID,CHAN,SIGNAL dev wifi list ifname wlan0 2>/dev/null | grep '^\*:' | head -n 1)
        if [ -n "$active_line" ]; then
            ssid=$(echo "$active_line" | awk -F: '{print $2}')
            # BSSID contains colons (escaped as \: in nmcli -t)
            local unescaped
            unescaped=$(echo "$active_line" | sed 's/\\:/-/g')
            bssid=$(echo "$unescaped" | awk -F: '{print $3}' | sed 's/-/:/g')
            chan=$(echo "$unescaped" | awk -F: '{print $4}')
            sig=$(echo "$unescaped" | awk -F: '{print $5}')
        fi
    fi
    add_line "  Connection    : ${ssid} | Ch ${chan} | Sig ${sig}% | ${ip_addr}"

    # Channel interference check
    if [ "$chan" != "-" ] && [ -n "$chan" ] && command -v nmcli >/dev/null 2>&1; then
        local same_ch_count
        same_ch_count=$(nmcli -t -f IN-USE,CHAN dev wifi list ifname wlan0 2>/dev/null | awk -F: -v c="$chan" '$1!=" *" && $1!="*" && $2==c {n++} END {print n+0}')
        if [ "$same_ch_count" -gt 0 ]; then
            add_line "  Interference  : ${same_ch_count} other AP(s) on Ch ${chan} (congested)"
        else
            add_line "  Interference  : 0 other APs on Ch ${chan} (clean)"
        fi
    fi

    # OnDeAuth count in current boot
    local deauth_cnt=0
    if command -v journalctl >/dev/null 2>&1; then
        deauth_cnt=$(journalctl -b --no-pager 2>/dev/null | grep -c "OnDeAuth" || true)
    fi
    add_line "  Boot DeAuths  : ${deauth_cnt} event(s)"
    if [ "$deauth_cnt" -ge 3 ]; then
        add_line "  [!] Tip: Frequent OnDeAuth detected. Check Router channel"
        add_line "      interference or switch to less crowded Ch / 2.4GHz."
    fi
}

# Execute requested mode
if [ "$MODE" = "apply" ]; then
    apply_tweaks
    collect_diagnostics
elif [ "$MODE" = "restore" ]; then
    restore_tweaks
    collect_diagnostics
else
    collect_diagnostics
fi

# Format plain report text
REPORT_TEXT=""
for line in "${REPORT_LINES[@]}"; do
    REPORT_TEXT="${REPORT_TEXT}${line}"$'\n'
done

# ------------------------------------------------------------------------------
# Output Routing by Launcher
# ------------------------------------------------------------------------------
if [ "$LAUNCHER" = "findmanager" ] || [ "$LAUNCHER" = "ssh" ] || [ "$LAUNCHER" = "other" ]; then
    echo "=========================================================="
    echo "  WiFi_Fix - playOS Wi-Fi Stability & Diagnostics"
    echo "=========================================================="
    printf "%s" "$REPORT_TEXT"
    echo "=========================================================="
    exit 0
fi

# Interactive playfe Console Mode (dialog + gptokeyb)
GPTOKEYB_PID=""
GPTOKEYB_BIN=""

cleanup_tui() {
    rm -f "/tmp/wififix_keys.gptk" 2>/dev/null || true
    if [ -n "$GPTOKEYB_PID" ]; then
        kill -9 "$GPTOKEYB_PID" 2>/dev/null || true
    fi
    pkill -9 -f "gptokeyb.*WiFi_Fix" 2>/dev/null || true
    printf "\033c\e[?25h" > /dev/tty1 2>/dev/null || true
}
trap cleanup_tui EXIT INT TERM HUP

if command -v dialog >/dev/null 2>&1; then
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
        pgrep -f "gptokeyb.*WiFi_Fix" | xargs kill -9 2>/dev/null || true
        GPTK_CONF="/tmp/wififix_keys.gptk"
        cat << 'EOF' > "$GPTK_CONF"
up = up
down = down
left = left
right = right
a = enter
b = enter
x = space
y = space
select = tab
start = enter
EOF
        "$GPTOKEYB_BIN" -1 "WiFi_Fix.sh" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
    fi

    setfont /usr/share/consolefonts/Lat7-TerminusBold20x10.psf.gz -C /dev/tty1 2>/dev/null || \
    setfont /usr/share/consolefonts/Lat7-Terminus16.psf.gz -C /dev/tty1 2>/dev/null || true
    printf "\033c\e[?25l" > /dev/tty1 2>/dev/null || true
    export TERM=linux

    dialog \
        --backtitle "playOS Tools Suite - WiFi_Fix" \
        --title "Wi-Fi Stability & Diagnostics" \
        --ok-label "Exit" \
        --msgbox "\n${REPORT_TEXT}\nPress A or Enter to exit." \
        20 66 < /dev/tty1 > /dev/tty1
else
    # Fallback plain /dev/tty1 output + wait_for_exit
    printf "\033c" > /dev/tty1 2>/dev/null || true
    {
        echo "=========================================================="
        echo "  WiFi_Fix - playOS Wi-Fi Stability & Diagnostics"
        echo "=========================================================="
        printf "%s" "$REPORT_TEXT"
        echo "=========================================================="
        echo "Press any button to exit..."
    } > /dev/tty1 2>/dev/null || true

    (
        if [ -c /dev/tty1 ]; then read -s -n 1 -r < /dev/tty1 2>/dev/null
        else sleep 5; fi
    ) &
    INPUT_PIDS="$!"
    for ev in /dev/input/event*; do
        [ -r "$ev" ] && ( dd if="$ev" of=/dev/null bs=24 count=1 2>/dev/null ) & INPUT_PIDS="$INPUT_PIDS $!"
    done
    wait -n $INPUT_PIDS 2>/dev/null || sleep 5
    kill -9 $INPUT_PIDS 2>/dev/null || true
fi

exit 0
