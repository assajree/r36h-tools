# AGENTS.md - Tools Suite for R36H (playOS)

## 1. Project Overview
This workspace is a **Swiss Army Knife / Multi-Tool Suite** of standalone, offline-first utility tools for the **R36H Handheld Gaming Console** running **playOS 4.0** (and compatible with **dArkOS / ArkOS**).

---

## 2. Target Hardware & Environment
* **Device / SoC:** R36H Handheld (`HL-R36H-V20`) — Rockchip RK3326 (ARM64 / aarch64)
* **OS / Kernel:** playOS 4.0 (Linux `4.4.189`), Display Console: `/dev/tty1`
* **SSH Access:**
  * **Hostnames / Fallback IP:** Try fixed IP `192.168.1.47` first; if unreachable, fall back to mDNS `playos.local` (playOS default) / `svvv.local` (dArkOS). Only ask the user for a manual IP if both fail.
  * **Auth:** Port `22`, User `ark`, Pass `ark` (`PermitRootLogin prohibit-password` — escalate via `sudo`).
* **Runtimes:** Bash (`/bin/bash`), Python `3.13.5` (`/usr/bin/python3`), pip `25.1.1`
* **Ports:** `22` (SSH), `80` (Web File Manager, noauth), `7681` (Web Terminal `ttyd`)
* **Paths:** `/roms/`, `/roms/tools/` (Primary tools menu target), `/roms/ports/` (Games/Ports + `Tools_Menu.sh` bootstrapper), `/usr/local/bin/`, `/lib/modules/4.4.189/`, `/lib/firmware/rtlwifi/`

---

## 3. Reference Catalog, Rules & Skills
Keep `AGENTS.md` focused on core rules. Deep specs, hardware quirks, and step-by-step runbooks live in `TOOLS_CATALOG.md` and `.agents/`:

| Topic | Type | Reference File |
| :--- | :--- | :--- |
| Tool Catalog & File Trees | Catalog | [`TOOLS_CATALOG.md`](TOOLS_CATALOG.md) |
| Remote SSH/SFTP Testing & Deployment | Scoped Rule | [`.agents/rules/remote-testing.md`](.agents/rules/remote-testing.md) |
| playOS Runtime Quirks & `setup_ui` | Scoped Rule | [`.agents/rules/playos-runtime.md`](.agents/rules/playos-runtime.md) |
| `FindManager` Auto Mode Standard | Scoped Rule | [`.agents/rules/findmanager-automode.md`](.agents/rules/findmanager-automode.md) |
| Power/Status LED (`gpio77`) Hardware | Scoped Rule | [`.agents/rules/r36h-led-hardware.md`](.agents/rules/r36h-led-hardware.md) |
| Realtek USB Wi-Fi (`8188eu.ko`) Quirks | Scoped Rule | [`.agents/rules/r36h-wifi-hardware.md`](.agents/rules/r36h-wifi-hardware.md) |
| Standardized Tool Archetypes (1, 2, 3) | Skill | [`.agents/skills/r36h-tool-archetypes/SKILL.md`](.agents/skills/r36h-tool-archetypes/SKILL.md) |
| `playfe` Menu, Cover Art & Stem-Matching | Skill | [`.agents/skills/playfe-integration/SKILL.md`](.agents/skills/playfe-integration/SKILL.md) |
| Native `dialog` TUI (`/dev/tty1` + `gptokeyb`) | Skill | [`.agents/skills/r36h-tui-fb0-mirror/SKILL.md`](.agents/skills/r36h-tui-fb0-mirror/SKILL.md) |
| End-to-End Tool Standardization (`Auto Mode` + TUI + Deploy) | Skill | [`.agents/skills/r36h-tool-standardize/SKILL.md`](.agents/skills/r36h-tool-standardize/SKILL.md) |

---

## 4. Architecture & Execution Standards
1. **Dual-Execution & 100% Offline First:** Tools must work both from `/roms/ports/` or `/roms/tools/` and interactively via SSH/Terminal; bundle all binaries, modules, and firmware locally.
2. **Root Auto-Escalation:**
   ```bash
   if [ "$(id -u)" -ne 0 ]; then
       exec sudo -E "$0" "$@"
   fi
   ```
3. **Standard Archetypes & Flat Side-by-Side Layout:**
   * All tools **MUST** follow [`.agents/skills/r36h-tool-archetypes/SKILL.md`](.agents/skills/r36h-tool-archetypes/SKILL.md): **`/roms/tools/` is the primary deploy target** for all utility tools so they do not mix with games in `/roms/ports/` (only `Tools_Menu.sh` lives in `/roms/ports/` to enable/disable the `TOOLS` tab).
   * Keep internal subfolders **strictly lowercase, 1-level flat** (`<toolname>/`, no nested `app/` or `daemon/`), sitting side-by-side with the single user-facing launcher (`<ToolName>.sh` or `<ToolName>_Setup.sh`) and `images/<ToolName>-thumb.png` (`512x512` PNG).
4. **Action Completion & Exit Lifecycle:**
   * **Install (Services/Daemons):** One-shot — immediately start the service (`systemctl start`), display summary (`Press A or Enter to exit.`), and `exit 0`.
   * **Uninstall:** One-shot — stop/disable service, remove units/binaries, show confirmation, and `exit 0`.
   * **Single-Config Tools:** Show summary (`Press A or Enter to exit.`) and `exit 0`.
   * **Instant-Feedback Toggle Tools (e.g., `Set_LED.sh`):** Apply the change immediately and refresh back to the Main Menu without a blocking `msgbox` so the user can see/compare hardware state live and exit manually via `< Exit >` + `A`/`B` (or `X`/`Y` with confirmation).
   * **Multi-Config Tools ($\ge 2$ settings):** Show `Press A/B or Enter to continue.` and return to the Main Setup Menu; exit via `< Exit >` + `A`/`B` or `X`/`Y` (Back with confirmation).
5. **TUI Standard & Deprecation of `fb0_mirror`:**
   * Default interactive TUI standard: **native Linux `dialog` on `/dev/tty1` + `gptokeyb`** (`/opt/inttools/gptokeyb` or `/usr/bin/gptokeyb`; see [`.agents/skills/r36h-tui-fb0-mirror/SKILL.md`](.agents/skills/r36h-tui-fb0-mirror/SKILL.md) and [`setup_ui/Demo_Dialog_TUI.sh`](setup_ui/Demo_Dialog_TUI.sh)). Do **NOT** use, bundle, or compile `fb0_mirror`.
   * **Standard TUI Controls:** `D-Pad Up/Down` = select menu item, `D-Pad Left/Right` = select bottom button, `A`/`B` (`enter`) = execute selected bottom button, `X`/`Y` (`esc`) = Back (with `--defaultno --yesno` confirm-before-exit when pressed on the Main Menu). Main Menu uses 2 bottom buttons (`<Select>`, `<Exit>` — no duplicate `"Exit"` row in the list; `<Exit>` exits immediately); Sub-menus use 3 bottom buttons (`<Select>`, `<Back>`, `<Exit>` via `--ok-label "Select" --extra-button --extra-label "Back" --cancel-label "Exit"`, where `<Back>` / `X`/`Y` returns to parent and `<Exit>` exits immediately). Show `dialog --infobox` (single-step ops) or `dialog --gauge` (multi-step progress bar, pipe `stdin` without `< "$DIALOG_IN"`) before slow blocking operations (`systemctl`, `sync`, network calls) so the screen never appears frozen.
   * Use [`setup_ui/`](setup_ui/) **only** when explicitly requested for a custom SDL2 KMSDRM wizard; keep all `.c` sources in `setup_ui/` and copy only the compiled ARM64 binary.

---

## 5. Universal Agent Constraints
1. **Unix Line Endings (LF) Only:** Always save `.sh`, `.py`, `.service`, and config files with `\n` (never CRLF `\r\n`).
2. **Dual Output Pattern:** Write user-facing progress to both `stdout` and `/dev/tty1` (except CLI tools invoked while a TUI/game may be active on `/dev/tty1`).
3. **Modular Docs:** Keep tool-specific notes in `<tool_name>/README.txt` or `.agents/`.
4. **No Auto-ZIP:** Never create `.zip` archives unless explicitly requested.
5. **Centralized C Sources:** Keep `.c` sources in `setup_ui/` (or the tool's own source if tool-specific like `drm_snap.c`).
6. **Stem-Matching & Zero Clutter:** Every `<toolname>/` subfolder ($>4$ alphanumeric chars) must be a lowercase alphanumeric substring of its top-level `.sh` launcher stem; never place auxiliary `.sh` scripts inside subfolders.
7. **User Language (Thai):** Always communicate, summarize, and explain in **Thai (ภาษาไทย)** (technical terms, paths, symbols, and commands may remain in English).
8. **Frontend Deadlock Prevention:** Never run `systemctl restart playfe.service` or `emulationstation.service` inside menu-launched scripts (causes a 90s systemd cgroup deadlock).
9. **On-Demand Remote Testing:** Never auto-connect to physical R36H via SSH/SFTP on code edits; test on hardware **only** when explicitly instructed by the user.
10. **Relative Links in Repo Docs:** Use relative paths (e.g., `.agents/rules/...`, `set_led/`) inside committed workspace Markdown files — never machine-specific `file:///d:/...` or `file:///mnt/d/...` URLs — to prevent Windows/WSL merge conflicts.
11. **Tool Changelog:** When adding features or making major behavior changes to a tool (skip minor bug/typo fixes), append a `[YYYY-MM-DD]` changelog entry to `<tool_name>/README.txt` matching its existing language sections (e.g., Thai & English) and keep feature descriptions in sync.
