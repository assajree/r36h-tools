---
name: r36h-tool-standardize
description: Use when asked to standardize or upgrade an existing R36H tool with FindManager Auto Mode, CLI flags (--auto/--status), daemon auto-sync, standard A/B/X/Y TUI controls, exit confirmation, README changelog, and /roms/tools/ deployment.
---

# R36H Tool Standardization Checklist

Apply this end-to-end checklist whenever upgrading an existing tool under `/mnt/d/r36h/tools/<tool>/` to the current R36H playOS standard (modeled after `power_button/Power_Button_Setup.sh`).

## Trigger Keywords
Users may invoke this workflow with phrases such as:
- `standardize <tool_name>`
- `upgrade <tool_name> to standard`
- `@r36h-tool-standardize <tool_name>`

---

## Checklist

1. **FindManager Auto Mode & CLI Flags (`--auto`, `--status`)**
   - Follow [`.agents/rules/findmanager-automode.md`](../../rules/findmanager-automode.md).
   - Place shared helpers (`detect_launcher`, `read_current_config`, `is_installed`, `sync_installed_daemon`, `perform_install`, `show_cli_status`, `run_auto_mode`) **before** `trap cleanup`, `gptokeyb`, `setfont`, `/dev/tty1` clear, and `dialog` checks.
   - Branch on `--status`, `--auto`, and `LAUNCHER = "findmanager"` before initializing any TUI state.
   - Output plain-text status/progress to `stdout` / `stderr` and `exit 0` (or `exit 1` on error) without blocking prompts.

2. **Auto-Sync Installed Daemons / Binaries (Archetype 1 & 2)**
   - For tools that copy scripts, binaries, or `.service` units into `/usr/local/bin/`, `/opt/`, or `/etc/systemd/system/`:
   - Add `sync_installed_daemon()` using `cmp -s` to detect updated source files in the tool's subfolder.
   - Call `sync_installed_daemon 1` (plain-text `echo`) inside `run_auto_mode`, and `sync_installed_daemon 0` (`dialog --infobox`) at the start of the installed TUI menu.
   - Copy updated files, run `systemctl daemon-reload` if the `.service` changed, and restart the service while preserving existing configuration files.

3. **Standard TUI Controls (`gptokeyb` + `ESCDELAY`)**
   - Follow [`.agents/skills/r36h-tui-fb0-mirror/SKILL.md`](../r36h-tui-fb0-mirror/SKILL.md).
   - Always generate a dedicated `/tmp/<tool>_keys.gptk` file (never fall back to `/opt/inttools/keys.gptk`) with:
     ```ini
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
     ```
   - Set `export ESCDELAY=10` before calling `dialog` so `X`/`Y` (`esc`) responds immediately.
   - Set a concise global `--backtitle` hint in `run_dialog()` (e.g., `"<Tool Name> | A,B = OK | X,Y = BACK"`, strictly `<= 60` chars so it never wraps/clips on the 64-column `Lat7-TerminusBold20x10` console) and keep per-dialog `--title` focused on the current screen name.

4. **Main Menu & Sub-menu Exit Lifecycle (2-Button Main / 3-Button Sub-menu)**
   - **Main Menu:** Use `--ok-label "Select" --cancel-label "Exit"` without a duplicate `"Exit"` row in the menu list.
   - Add `confirm_exit()` using `dialog --defaultno --yesno "Exit <Tool Name>?" 7 38`.
   - When the user selects `<Exit>` (`RET=1`), exit immediately (`exit 0`); when the user presses `X` / `Y` (`RET=255`) on a Main Menu, call `confirm_exit`.
   - **Sub-menus:** Use 3 bottom buttons: `--ok-label "Select" --extra-button --extra-label "Back" --cancel-label "Exit"`. Pressing `<Back>` (`RET=3`) or `X`/`Y` (`RET=255`) returns to the parent menu; pressing `<Exit>` (`RET=1`) exits immediately (`exit 0`).

5. **Sync Internal Launcher Copy & README Changelog**
   - If the tool keeps an internal copy of the launcher inside `<tool>/<tool>/<Launcher>.sh`, copy the updated launcher so both files remain identical (`diff -q`).
   - Verify syntax with `bash -n` (and `python3 -m py_compile` for Python daemons).
   - Append a `[YYYY-MM-DD]` changelog entry to `<tool>/README.txt` matching its existing language sections (e.g., Thai & English) per `AGENTS.md` Section 5 Rule 11.

6. **Deploy to R36H `/roms/tools/` & Verify**
   - Follow [`.agents/rules/remote-testing.md`](../../rules/remote-testing.md) to deploy the updated tool files to `/roms/tools/` on the target R36H (`192.168.1.47` -> `playos.local` -> `svvv.local`).
   - Run `<Launcher>.sh --status` and `<Launcher>.sh --auto` over SSH to verify non-interactive execution and service health.
