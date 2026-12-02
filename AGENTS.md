# AGENTS.md - Tools Suite for R36H (playOS)

## 1. Project Overview
This workspace is a **Swiss Army Knife / Multi-Tool Suite** of standalone, offline-first utility tools for the **R36H Handheld Gaming Console** running **playOS 4.0** (and compatible with **dArkOS / ArkOS**).

---

## 2. Target Hardware & Environment
* **Device / SoC:** R36H Handheld (`HL-R36H-V20`) — Rockchip RK3326 (ARM64 / aarch64)
* **OS / Kernel:** playOS 4.0 (Linux `4.4.189`), Display Console: `/dev/tty1`
* **SSH Access:**
  * **Hostnames (mDNS):** `playos.local` (playOS default) / `svvv.local` (dArkOS). Only ask for manual IP if mDNS fails.
  * **Auth:** Port `22`, User `ark`, Pass `ark` (`PermitRootLogin prohibit-password` — escalate via `sudo`).
* **Runtimes:** Bash (`/bin/bash`), Python `3.13.5` (`/usr/bin/python3`), pip `25.1.1`
* **Ports:** `22` (SSH), `80` (Web File Manager, noauth), `7681` (Web Terminal `ttyd`)
* **Paths:** `/roms/`, `/roms/ports/` (Primary menu target), `/roms/tools/` (Secondary menu target), `/usr/local/bin/`, `/lib/modules/4.4.189/`, `/lib/firmware/rtlwifi/`

---

## 3. Reference Catalog, Rules & Skills
Keep `AGENTS.md` focused on core rules. Deep specs, hardware quirks, and step-by-step runbooks live in `TOOLS_CATALOG.md` and `.agents/`:

| Topic | Type | Reference File |
| :--- | :--- | :--- |
| Tool Catalog & File Trees | Catalog | [`TOOLS_CATALOG.md`](file:///mnt/d/r36h/tools/TOOLS_CATALOG.md) |
| Remote SSH/SFTP Testing & Deployment | Scoped Rule | [`.agents/rules/remote-testing.md`](file:///mnt/d/r36h/tools/.agents/rules/remote-testing.md) |
| playOS Runtime Quirks & `setup_ui` | Scoped Rule | [`.agents/rules/playos-runtime.md`](file:///mnt/d/r36h/tools/.agents/rules/playos-runtime.md) |
| Power/Status LED (`gpio77`) Hardware | Scoped Rule | [`.agents/rules/r36h-led-hardware.md`](file:///mnt/d/r36h/tools/.agents/rules/r36h-led-hardware.md) |
| Realtek USB Wi-Fi (`8188eu.ko`) Quirks | Scoped Rule | [`.agents/rules/r36h-wifi-hardware.md`](file:///mnt/d/r36h/tools/.agents/rules/r36h-wifi-hardware.md) |
| Standardized Tool Archetypes (1, 2, 3) | Skill | [`.agents/skills/r36h-tool-archetypes/SKILL.md`](file:///mnt/d/r36h/tools/.agents/skills/r36h-tool-archetypes/SKILL.md) |
| `playfe` Menu, Cover Art & Stem-Matching | Skill | [`.agents/skills/playfe-integration/SKILL.md`](file:///mnt/d/r36h/tools/.agents/skills/playfe-integration/SKILL.md) |
| Native `dialog` TUI (`/dev/tty1` + `gptokeyb`) | Skill | [`.agents/skills/r36h-tui-fb0-mirror/SKILL.md`](file:///mnt/d/r36h/tools/.agents/skills/r36h-tui-fb0-mirror/SKILL.md) |

---

## 4. Architecture & Execution Standards
1. **Dual-Execution & 100% Offline First:** Tools must work both from `/roms/ports/` or `/roms/tools/` and interactively via SSH/Terminal; bundle all binaries, modules, and firmware locally.
2. **Root Auto-Escalation:**
   ```bash
   if [ "$(id -u)" -ne 0 ]; then
       exec sudo -E "$0" "$@"
   fi
   ```
3. **Action Completion & Exit Lifecycle:**
   * **Install/Uninstall/Single-Config:** One-shot — perform action, show summary (`Press A or Enter to exit.`), and `exit 0`.
   * **Multi-Config Tools ($\ge 2$ settings):** Show `Press A or Enter to continue.` and return to Main Setup Menu; exit via Cancel/Button B.
4. **TUI Standard & Deprecation of `fb0_mirror`:** Use native Linux `dialog` on `/dev/tty1` + `gptokeyb` (`/opt/inttools/gptokeyb` or `/usr/bin/gptokeyb`); do **NOT** use, bundle, or compile `fb0_mirror`. Use `setup_ui/` only when explicitly requested.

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
