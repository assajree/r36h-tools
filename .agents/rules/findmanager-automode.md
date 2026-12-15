---
trigger: model_decision
description: >-
  Standard for FindManager (playOS File app) non-interactive Auto Mode across
  all R36H tools: launcher detection order, archetype default actions,
  plain-text output, safe reboot, and exit lifecycle.
---

# FindManager Auto Mode Standard

All utility tools in this suite MUST support **non-interactive Auto Mode** when launched from playOS File Manager (`FindManager`, `/opt/FindManager_Data/FindManager`), bypassing `dialog` / `gptokeyb` / `setup_ui` completely.

---

## 1. Execution Flow & Pre-TUI Branching
1. Run **Root Auto-Escalation** (`exec sudo -E "$0" "$@"`) first.
2. Call `detect_launcher()` (Pure Bash bottom-up `/proc` walk; see [`playos-runtime.md`](playos-runtime.md)) **before** setting up `gptokeyb`, `setfont`, `/dev/tty1` `\033c` clears, `trap cleanup`, or `dialog` checks.
3. If `LAUNCHER = "findmanager"`, execute the tool's Auto Mode branch and exit directly so `FindManager`'s own terminal UI stays intact.

```bash
LAUNCHER=$(detect_launcher)
if [ "$LAUNCHER" = "findmanager" ]; then
    run_findmanager_auto_mode
    exit $?
fi
```

---

## 2. Default Action by Tool Archetype

| Archetype / Category | Already Active / Installed / Configured | Not Yet Active / Installed |
| :--- | :--- | :--- |
| **Setup / Daemon / Bootstrap** (e.g., `Tools_Menu`, `Power_Button_Setup`, `Screenshot_Setup`, `Screen_Off_Setup`) | Print `<Tool> already enabled.` or `<Tool> already installed.` and `exit 0`. | Install/enable non-interactively. If a reboot is required, run **Safe Reboot** (Section 3); otherwise print summary and `exit 0`. |
| **Service Manager** (e.g., `WebFileManager`, `Remote_Services`) | Print active status + URL/port/IP and `exit 0`. | Start the service (`systemctl start` or daemon launch), print status + URL/port/IP, and `exit 0`. |
| **Config / Info / One-Shot** (e.g., `IPConfig`, `Speedtest`, `Set_LED`) | Run the default/recommended action or print plain-text status summary to `stdout`, then `exit 0`. | Same — apply default action or print summary and `exit 0`. |

---

## 3. Terminal Output, Exit & Safe Reboot Rules
1. **Plain-Text Output Only:** Write progress and results to `stdout` / `stderr` via `echo` or `printf`. Never invoke `dialog`, `gptokeyb`, `setfont`, or clear `/dev/tty1`.
2. **Immediate Exit:** Do **not** add blocking "Press any key to exit" prompts or `wait_for_exit` in Auto Mode — `exit 0` (or `exit 1` on error) immediately and let `FindManager` manage its terminal screen.
3. **Safe Reboot (When Required):**
   * Print confirmation and countdown to `stdout` (`echo "Syncing filesystem and rebooting in 3 seconds..."`).
   * Flush filesystem buffers (`sync`), wait `3` seconds (`sleep 3`), flush again (`sync`), then reboot (`systemctl reboot 2>/dev/null || reboot`).
4. **Non-Interactive Errors:** If a prerequisite is missing (e.g., config file not found), print `Error: ...` to `stderr` and `exit 1` (never show a `dialog --msgbox`).
