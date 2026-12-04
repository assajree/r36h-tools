#!/bin/bash
# ==============================================================================
# Tool: IPConfig Manager v2.0 (R36H / playOS / ArkOS)
# Description: Native dialog + gptokeyb TUI to switch the active Wi-Fi
#              connection between Fixed (Static) IP and Dynamic IP (DHCP)
#              via NetworkManager (nmcli).
#              Features:
#                - Quick Fixed IP preset (<subnet>.47)
#                - Lock current assigned IP as Static
#                - Hierarchical D-Pad Custom IP Picker (Octet -> Digit -> 0-9)
#                - Automatic IP conflict detection (ping + ARP/ip neigh)
#                - One-click switch back to Dynamic IP (DHCP)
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

CHOICE_TMP="/tmp/ipconfig_choice"
GPTK_CONF="/tmp/ipconfig_keys.gptk"

# ------------------------------------------------------------------------------
# 2. Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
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

        GPTK_SRC="/opt/inttools/keys.gptk"
        if [ -f "$GPTK_SRC" ]; then
            GPTK_USE="$GPTK_SRC"
        else
            GPTK_USE="$GPTK_CONF"
            cat << 'EOF' > "$GPTK_USE"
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
        case "$TARGET_NAME" in
            bash|sh|dash|"") TARGET_NAME="IPConfig.sh" ;;
        esac

        "$GPTOKEYB_BIN" -1 "$TARGET_NAME" -c "$GPTK_USE" >/dev/null 2>&1 &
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

if ! command -v dialog >/dev/null 2>&1; then
    echo "Error: 'dialog' package is not installed." >&2
    exit 1
fi

if ! command -v nmcli >/dev/null 2>&1; then
    dialog --backtitle "R36H IPConfig Manager" --title "Error" \
        --msgbox "\n'nmcli' (NetworkManager) is not installed." 8 52 < "$DIALOG_IN" > "$DIALOG_OUT"
    exit 1
fi

# ------------------------------------------------------------------------------
# 3. NetworkManager Backend Helpers (via python3)
# ------------------------------------------------------------------------------
nm_backend() {
    python3 - "$@" << 'PYEOF'
import re, shlex, subprocess, sys, time

cmd_mode = sys.argv[1]

def run_cmd(args, timeout=10):
    try:
        res = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except Exception as e:
        return 1, "", str(e)

def read_resolv_dns():
    dns = []
    try:
        with open("/etc/resolv.conf", "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                line = line.strip()
                if line.startswith("nameserver"):
                    parts = line.split()
                    if len(parts) >= 2 and re.match(r"^\d+\.\d+\.\d+\.\d+$", parts[1]):
                        if parts[1] not in dns:
                            dns.append(parts[1])
    except Exception:
        pass
    return dns

def get_wifi_status():
    info = {
        "connected": False, "profile": "", "device": "",
        "ip": "", "prefix": 24, "gateway": "", "dns": [],
        "method": "auto", "mode_label": "DISCONNECTED", "mac": "",
    }
    rc, out, _ = run_cmd(["nmcli", "-t", "-f", "NAME,TYPE,DEVICE,STATE", "con", "show", "--active"])
    if rc == 0 and out:
        for line in out.splitlines():
            parts = line.split(":")
            if len(parts) >= 4 and "wireless" in parts[1]:
                info["profile"] = parts[0]
                info["device"] = parts[2]
                info["connected"] = True
                break
    if not info["connected"]:
        rc, out, _ = run_cmd(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev"])
        if rc == 0 and out:
            for line in out.splitlines():
                parts = line.split(":")
                if len(parts) >= 4 and parts[1] == "wifi" and parts[2] == "connected":
                    info["device"] = parts[0]
                    info["profile"] = parts[3]
                    info["connected"] = True
                    break
    if not info["connected"]:
        return info

    rc, out, _ = run_cmd(["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,GENERAL.HWADDR", "dev", "show", info["device"]])
    if rc == 0 and out:
        for line in out.splitlines():
            if line.startswith("IP4.ADDRESS"):
                val = line.split(":", 1)[1].strip()
                if "/" in val and not info["ip"]:
                    ip_p, pfx = val.split("/", 1)
                    info["ip"] = ip_p.strip()
                    try: info["prefix"] = int(pfx)
                    except ValueError: info["prefix"] = 24
            elif line.startswith("IP4.GATEWAY"):
                val = line.split(":", 1)[1].strip()
                if val and val != "--": info["gateway"] = val
            elif line.startswith("IP4.DNS"):
                val = line.split(":", 1)[1].strip()
                if val and val not in info["dns"]: info["dns"].append(val)
            elif line.startswith("GENERAL.HWADDR"):
                info["mac"] = line.split(":", 1)[1].strip().lower()

    if not info["dns"]:
        info["dns"] = read_resolv_dns()

    rc, out, _ = run_cmd(["nmcli", "-t", "-f", "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns", "con", "show", info["profile"]])
    if rc == 0 and out:
        for line in out.splitlines():
            if line.startswith("ipv4.method:"):
                info["method"] = line.split(":", 1)[1].strip() or "auto"
            elif line.startswith("ipv4.gateway:") and not info["gateway"]:
                val = line.split(":", 1)[1].strip()
                if val and val != "--": info["gateway"] = val

    info["mode_label"] = "FIXED (Static)" if info["method"] == "manual" else "DYNAMIC (DHCP)"
    return info

def get_preset_ip(info):
    base = info["ip"] or info["gateway"] or "192.168.1.1"
    parts = base.split(".")
    if len(parts) == 4:
        return f"{parts[0]}.{parts[1]}.{parts[2]}.47"
    return "192.168.1.47"

def check_conflict(target_ip, own_ip, own_mac):
    if target_ip == own_ip:
        return False, ""
    rc, _, _ = run_cmd(["ping", "-c", "1", "-W", "1", target_ip], timeout=3)
    _, neigh_out, _ = run_cmd(["ip", "neigh", "show", target_ip], timeout=3)
    if neigh_out:
        m = re.search(r"lladdr\s+([0-9a-fA-F:]{17})", neigh_out)
        if m:
            mac = m.group(1).lower()
            if mac and mac != own_mac and "FAILED" not in neigh_out.upper():
                return True, f"ARP/MAC {mac} responds at {target_ip}"
    if rc == 0:
        return True, f"ICMP Ping reply received from {target_ip}"
    return False, ""

if cmd_mode == "status":
    info = get_wifi_status()
    preset = get_preset_ip(info)
    print(f"CONNECTED={shlex.quote('1' if info['connected'] else '0')}")
    print(f"PROFILE={shlex.quote(str(info['profile']))}")
    print(f"DEVICE={shlex.quote(str(info['device']))}")
    print(f"IP={shlex.quote(str(info['ip']))}")
    print(f"PREFIX={shlex.quote(str(info['prefix']))}")
    print(f"GATEWAY={shlex.quote(str(info['gateway']))}")
    print(f"MODE={shlex.quote(str(info['mode_label']))}")
    print(f"MAC={shlex.quote(str(info['mac']))}")
    print(f"PRESET={shlex.quote(str(preset))}")

elif cmd_mode == "conflict":
    target_ip = sys.argv[2]
    info = get_wifi_status()
    busy, detail = check_conflict(target_ip, info["ip"], info["mac"])
    if busy:
        print(detail)
        sys.exit(1)
    sys.exit(0)

elif cmd_mode == "apply_fixed":
    target_ip = sys.argv[2]
    info = get_wifi_status()
    if not info["connected"]:
        print("No active Wi-Fi connection.")
        sys.exit(1)
    prof, dev = info["profile"], info["device"]
    pfx = info["prefix"] or 24
    gw = info["gateway"]
    if not gw:
        parts = target_ip.split(".")
        gw = f"{parts[0]}.{parts[1]}.{parts[2]}.1"
    dns_list = []
    for d in [gw, "8.8.8.8", "1.1.1.1"]:
        if d and d not in dns_list:
            dns_list.append(d)
    dns_str = " ".join(dns_list[:2])
    rc, _, err = run_cmd([
        "nmcli", "con", "mod", prof,
        "ipv4.method", "manual",
        "ipv4.addresses", f"{target_ip}/{pfx}",
        "ipv4.gateway", gw,
        "ipv4.dns", dns_str,
    ], timeout=10)
    if rc != 0:
        print(f"nmcli mod failed: {err}")
        sys.exit(1)
    rc2, _, err2 = run_cmd(["nmcli", "device", "reapply", dev], timeout=12)
    if rc2 != 0:
        rc3, _, err3 = run_cmd(["nmcli", "con", "up", prof], timeout=20)
        if rc3 != 0:
            print(f"Apply failed: {err3 or err2}")
            sys.exit(1)
    print(f"Fixed IP set to {target_ip}/{pfx}")

elif cmd_mode == "apply_dhcp":
    info = get_wifi_status()
    if not info["connected"]:
        print("No active Wi-Fi connection.")
        sys.exit(1)
    prof, dev = info["profile"], info["device"]
    rc, _, err = run_cmd([
        "nmcli", "con", "mod", prof,
        "ipv4.method", "auto",
        "ipv4.addresses", "",
        "ipv4.gateway", "",
        "ipv4.dns", "",
    ], timeout=10)
    if rc != 0:
        print(f"nmcli mod failed: {err}")
        sys.exit(1)
    rc2, _, err2 = run_cmd(["nmcli", "device", "reapply", dev], timeout=12)
    if rc2 != 0:
        rc3, _, err3 = run_cmd(["nmcli", "con", "up", prof], timeout=20)
        if rc3 != 0:
            print(f"DHCP failed: {err3 or err2}")
            sys.exit(1)
    for _ in range(10):
        time.sleep(0.5)
        st = get_wifi_status()
        if st["ip"] and st["method"] == "auto":
            print(f"Dynamic IP (DHCP): {st['ip']}/{st['prefix']}")
            sys.exit(0)
    print("Switched to Dynamic IP (DHCP).")
PYEOF
}

load_status() {
    eval "$(nm_backend status)"
}

apply_fixed_with_check() {
    local target_ip="$1"
    local detail=""
    detail="$(nm_backend conflict "$target_ip")"
    if [ $? -ne 0 ]; then
        dialog --backtitle "R36H IPConfig Manager" \
            --title "IP Conflict Detected" \
            --yes-label "Force Apply" \
            --no-label "Cancel" \
            --yesno "\nWarning: $target_ip appears in use!\n\n$detail\n\nForce apply anyway?" 11 56 < "$DIALOG_IN" > "$DIALOG_OUT"
        if [ $? -ne 0 ]; then
            LAST_MSG="Cancelled (IP $target_ip in use)."
            return 1
        fi
    fi

    local msg=""
    msg="$(nm_backend apply_fixed "$target_ip" 2>&1)"
    if [ $? -eq 0 ]; then
        LAST_MSG="$msg"
    else
        LAST_MSG="Error: $msg"
    fi
}

# ------------------------------------------------------------------------------
# 4. Hierarchical Custom IP Picker (Octet -> Digit -> 0-9)
# ------------------------------------------------------------------------------
pick_custom_ip() {
    local init_ip="$1"
    IFS='.' read -r O1 O2 O3 O4 <<< "$init_ip"
    [ -z "$O1" ] && O1=192
    [ -z "$O2" ] && O2=168
    [ -z "$O3" ] && O3=1
    [ -z "$O4" ] && O4=47

    local oct_sel="4"
    while true; do
        local cur_ip="${O1}.${O2}.${O3}.${O4}"
        dialog --backtitle "R36H IPConfig Manager" \
            --title "Custom IP Picker" \
            --default-item "$oct_sel" \
            --ok-label "Select" \
            --cancel-label "Back" \
            --menu "\nTarget IP: $cur_ip\n\nSelect an Octet to edit or Apply:" 15 54 5 \
            "1" "Octet 1 : $(printf '%03d' "$O1")" \
            "2" "Octet 2 : $(printf '%03d' "$O2")" \
            "3" "Octet 3 : $(printf '%03d' "$O3")" \
            "4" "Octet 4 : $(printf '%03d' "$O4")" \
            "apply" "Apply IP ($cur_ip)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local ret=$?
        local sel="$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')"
        rm -f "$CHOICE_TMP"

        if [ $ret -ne 0 ] || [ -z "$sel" ]; then
            return 1
        fi

        if [ "$sel" = "apply" ]; then
            CUSTOM_IP_RESULT="$cur_ip"
            return 0
        fi

        oct_sel="$sel"
        local cur_val
        case "$sel" in
            1) cur_val=$O1 ;;
            2) cur_val=$O2 ;;
            3) cur_val=$O3 ;;
            4) cur_val=$O4 ;;
        esac

        local dig_sel="3"
        while true; do
            local padded="$(printf '%03d' "$cur_val")"
            local d1="${padded:0:1}"
            local d2="${padded:1:1}"
            local d3="${padded:2:1}"

            dialog --backtitle "R36H IPConfig Manager" \
                --title "Edit Octet $sel ($cur_val)" \
                --default-item "$dig_sel" \
                --ok-label "Edit" \
                --cancel-label "Done" \
                --menu "\nOctet $sel Value: [ $d1 $d2 $d3 ] ($cur_val)\n\nSelect digit position:" 13 50 3 \
                "1" "Hundreds : $d1" \
                "2" "Tens     : $d2" \
                "3" "Ones     : $d3" \
                2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

            local dret=$?
            local dpos="$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')"
            rm -f "$CHOICE_TMP"

            if [ $dret -ne 0 ] || [ -z "$dpos" ]; then
                break
            fi

            dig_sel="$dpos"
            local cur_digit
            case "$dpos" in
                1) cur_digit="$d1" ;;
                2) cur_digit="$d2" ;;
                3) cur_digit="$d3" ;;
            esac

            dialog --backtitle "R36H IPConfig Manager" \
                --title "Select Digit (0-9)" \
                --default-item "$cur_digit" \
                --ok-label "Set" \
                --cancel-label "Back" \
                --menu "\nOctet $sel -> Position $dpos\nCurrent: $cur_digit" 17 42 10 \
                "0" "0" "1" "1" "2" "2" "3" "3" "4" "4" \
                "5" "5" "6" "6" "7" "7" "8" "8" "9" "9" \
                2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

            local vret=$?
            local new_d="$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')"
            rm -f "$CHOICE_TMP"

            if [ $vret -eq 0 ] && [ -n "$new_d" ]; then
                case "$dpos" in
                    1) d1="$new_d" ;;
                    2) d2="$new_d" ;;
                    3) d3="$new_d" ;;
                esac
                cur_val=$((10#$d1 * 100 + 10#$d2 * 10 + 10#$d3))
                if [ "$sel" -eq 4 ]; then
                    [ $cur_val -lt 1 ] && cur_val=1
                    [ $cur_val -gt 254 ] && cur_val=254
                else
                    [ $cur_val -gt 255 ] && cur_val=255
                fi
                case "$sel" in
                    1) O1=$cur_val ;;
                    2) O2=$cur_val ;;
                    3) O3=$cur_val ;;
                    4) O4=$cur_val ;;
                esac
            fi
        done
    done
}

# ------------------------------------------------------------------------------
# 5. Main Interactive Menu Loop
# ------------------------------------------------------------------------------
LAST_MSG="Ready."
MAIN_DEFAULT="1"

while true; do
    load_status
    if [ "$CONNECTED" != "1" ]; then
        dialog --backtitle "R36H IPConfig Manager" \
            --title "Wi-Fi Disconnected" \
            --yes-label "Retry" \
            --no-label "Exit" \
            --yesno "\nNo active Wi-Fi connection found.\n\nConnect to Wi-Fi first, then retry." 10 52 < "$DIALOG_IN" > "$DIALOG_OUT"
        if [ $? -eq 0 ]; then
            continue
        else
            exit 0
        fi
    fi

    CUR_IP_DISP="${IP:-N/A}"
    [ -n "$IP" ] && CUR_IP_DISP="${IP}/${PREFIX}"

    dialog --backtitle "R36H IPConfig Manager" \
        --title "Wi-Fi IP Configuration" \
        --default-item "$MAIN_DEFAULT" \
        --ok-label "Select" \
        --cancel-label "Exit" \
        --menu "\nProfile : $PROFILE ($DEVICE)\nIP      : $CUR_IP_DISP\nMode    : $MODE\nGateway : ${GATEWAY:-N/A}\nStatus  : $LAST_MSG\n\nChoose IP mode:" 18 60 4 \
        "1" "Fixed IP: Preset ($PRESET)" \
        "2" "Fixed IP: Lock Current (${IP:-N/A})" \
        "3" "Fixed IP: Custom IP..." \
        "4" "Dynamic IP (DHCP) (Auto)" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    RET=$?
    SEL="$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')"
    rm -f "$CHOICE_TMP"

    if [ $RET -ne 0 ] || [ -z "$SEL" ]; then
        exit 0
    fi

    MAIN_DEFAULT="$SEL"
    case "$SEL" in
        1)
            apply_fixed_with_check "$PRESET"
            ;;
        2)
            if [ -z "$IP" ]; then
                LAST_MSG="No current IP to lock."
            else
                apply_fixed_with_check "$IP"
            fi
            ;;
        3)
            if pick_custom_ip "${IP:-$PRESET}"; then
                apply_fixed_with_check "$CUSTOM_IP_RESULT"
            fi
            ;;
        4)
            MSG="$(nm_backend apply_dhcp 2>&1)"
            if [ $? -eq 0 ]; then
                LAST_MSG="$MSG"
            else
                LAST_MSG="Error: $MSG"
            fi
            ;;
    esac
done
