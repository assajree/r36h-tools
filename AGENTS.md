# AGENTS.md - Tools Suite for R36H (playOS)

## 1. Project Overview
This workspace is a **Swiss Army Knife / Multi-Tool Suite** for developing, packaging, and maintaining standalone offline-first utility tools for the **R36H Handheld Gaming Console** running **playOS 4.0** (and compatible with **dArkOS / ArkOS**).

---

## 2. Target Hardware & System Environment
* **Device / SoC:** R36H Handheld (`HL-R36H-V20`) — Rockchip RK3326 (ARM64 / aarch64)
* **OS / Kernel:** playOS 4.0 (Linux `4.4.189`), Display Console: `/dev/tty1`
* **SSH Access:**
  * **Hostnames (mDNS):** `playos.local` (playOS default) / `svvv.local` (dArkOS). Only ask for manual IP if mDNS fails.
  * **Auth:** Port `22`, User `ark`, Password `ark` (`PermitRootLogin prohibit-password` — escalate via `sudo -i` or `sudo <cmd>`).
* **Runtimes:** Bash (`/bin/bash`), Python `3.13.5` (`/usr/bin/python3`), pip `25.1.1`.
* **Ports:** `22` (SSH), `80` (Web File Manager, noauth), `7681` (Web Terminal `ttyd`).
* **Filesystem Layout:** `/roms/` (SD ROMs), `/roms/ports/` (Primary menu target), `/roms/tools/` (Secondary menu target), `/usr/local/bin/`, `/lib/modules/4.4.189/`, `/lib/firmware/rtlwifi/`.

---

## 3. Workspace Structure & Documentation Guides
```text
d:\me\r36h\tools\
├── AGENTS.md                 <-- Master workspace rules & environment (this file)
├── ARCHETYPES.md             <-- Standardized tool archetypes, flat layouts & cover art rules
├── TOOLS_CATALOG.md          <-- Complete tool catalog, status table & file trees
├── PLAYFE_MENU_GUIDE.md      <-- playOS 4.0 Frontend (playfe) menu, stem-matching & cover art
├── NCURSES_TUI_GUIDE.md      <-- Native Linux dialog TUI (/dev/tty1 + gptokeyb) & pitfalls
├── LED_HARDWARE_GUIDE.md     <-- R36H Power/Status LED hardware & gpio77 guide
└── WIFI_HARDWARE_GUIDE.md    <-- Realtek USB Wi-Fi (RTL8188EU) architecture & quirks
```

---

## 4. Architecture & Execution Standards

1. **Dual-Execution & 100% Offline First:**
   * Tools must work both from the handheld menu (`/roms/ports/`, `/roms/tools/`) and interactively via SSH/Terminal.
   * Pre-package all binaries, modules, and firmware locally; never rely on `apt-get` or internet downloads for core installation.
2. **Root Auto-Escalation:**
   ```bash
   if [ "$(id -u)" -ne 0 ]; then
       exec sudo -E "$0" "$@"
   fi
   ```
3. **Standard Archetypes & Flat Side-by-Side Layout:**
   * All tools **MUST** follow [`ARCHETYPES.md`](file:///d:/me/r36h/tools/ARCHETYPES.md): `/roms/ports/` is the primary target (enabled by default; shallow scan), with `/roms/tools/` compatibility.
   * Keep internal subfolders **strictly lowercase, 1-level flat** (`<toolname>/`, no nested `app/` or `daemon/`), sitting side-by-side with the single user-facing launcher (`<ToolName>.sh` or `<ToolName>_Setup.sh`) and `images/<ToolName>-thumb.png` (`512x512` PNG).
4. **Action Completion & Exit Lifecycle:**
   * **Install (Services/Daemons):** One-shot — immediately start the service (`systemctl start`), display summary (`Press A or Enter to exit.`), and `exit 0`.
   * **Uninstall:** One-shot — stop/disable service, remove units/binaries, show confirmation, and `exit 0`.
   * **Single-Config Tools:** Show summary (`Press A or Enter to exit.`) and `exit 0`.
   * **Instant-Feedback Toggle Tools (e.g., `Set_LED.sh`):** Apply the change immediately and refresh back to the Main Menu without a blocking `msgbox` so the user can see/compare hardware state live and exit manually via `< Exit >` / Button `B`.
   * **Multi-Config Tools ($\ge 2$ settings):** Show `Press A or Enter to continue.` and return to the Main Setup Menu; exit via Cancel/Button B.
5. **TUI & `setup_ui` Policy:**
   * Default interactive TUI standard: **native Linux `dialog` on `/dev/tty1` + `gptokeyb`** (see [`NCURSES_TUI_GUIDE.md`](file:///d:/me/r36h/tools/NCURSES_TUI_GUIDE.md)).
   * Use [`setup_ui/`](file:///d:/me/r36h/tools/setup_ui/) **only** when explicitly requested for a custom SDL2 KMSDRM wizard; keep all `.c` sources in `setup_ui/` and copy only the compiled ARM64 binary.

---

## 5. Universal Constraints & Rules for AI Agents

1. **Unix Line Endings (LF):** Always save `.sh`, `.py`, `.service`, and config files with `\n` (LF), never CRLF (`\r\n`).
2. **Dual Output Pattern (CLI/Non-TUI Scripts):** Write user-facing progress to both `stdout` and `/dev/tty1` (except CLI tools invoked while a TUI/game may be active on `/dev/tty1` — see `NCURSES_TUI_GUIDE.md` Pitfall 10).
3. **Modular Documentation:** Keep `AGENTS.md` concise and under 24 KB; place tool-specific quirks/rules in `<tool_name>/AGENTS.md` or dedicated guides.
4. **No Automatic ZIP Archives:** Never create `.zip` archives unless explicitly requested.
5. **Keep C Sources Central:** Keep `.c` files in `setup_ui/` (or the tool's own source if tool-specific like `drm_snap.c`), never cluttering unrelated tool folders.
6. **Stem-Matching Auto-Hide:** Every tool subfolder (`<toolname>/`, $>4$ alphanumeric chars) must be a lowercase alphanumeric substring of its top-level `.sh` launcher stem so `playfe` auto-skips it without `gamelist.xml` hacks. (See [`PLAYFE_MENU_GUIDE.md`](file:///d:/me/r36h/tools/PLAYFE_MENU_GUIDE.md) for `gamelist.xml` fallback on pure non-menu tools.)
7. **Zero Clutter (No Extra `.sh` in Subfolders):** Keep only the top-level `.sh` launcher(s); never place auxiliary/helper `.sh` scripts inside internal subfolders (`playfe` scans `/roms/tools/` recursively).
8. **User Language (Thai):** Always communicate, summarize, and explain in **Thai (ภาษาไทย)** (technical terms, paths, symbols, and commands may remain in English).
9. **Deprecation of `fb0_mirror`:** Do **NOT** use, bundle, or compile `fb0_mirror`. Use native `dialog` on `/dev/tty1` + `/opt/inttools/gptokeyb` (or `/usr/bin/gptokeyb`).

---

## 6. Remote Testing & Deployment Policy (SSH / SFTP)
* **On-Demand Only:** Do **NOT** automatically connect to the physical R36H or run SSH/SFTP deployment on every edit. Perform live hardware testing **only** when explicitly instructed by the user (or after `/grill-me` alignment).
* **Standard 5-Step Lifecycle:** `1. Upload (SFTP)` → `2. Setup / Install` → `3. Stop / Teardown Check` → `4. Start & Verify (PID, /dev/tty1, HTTP/socket)` → `5. Clean Teardown`.

---

## 7. Key playOS Runtime Quirks (Concise Reference)
* **`remote-autostart.service` & Port 80:** playOS boots `filebrowser` on port `80` using `/home/ark/.config/filebrowser.db` (default auth `ark:ark`). Always check/stop existing `filebrowser` before binding port 80; when using virtual symlink roots, set `--scope .` on both `config set` and `users update 1`. Branding/theme flags are database-only (`config set`), not CLI flags.
* **Process Matching (`pgrep -x`):** `/proc/<pid>/cmdline` often holds the short binary name, not the full path. Use `pgrep -x "<binary>"` instead of `pgrep -f`.
* **Evdev Listener (`bs=48`):** On 64-bit `aarch64`, `sizeof(struct input_event)` is 24 bytes (`bs=16` fails with `EINVAL`); use `dd bs=48 count=1` and `wait -n $PIDS 2>/dev/null || sleep 2` (avoid `|| wait $PIDS` which hangs on EOF). When launched from `playfe`, `stdin` is `/dev/null` and `sleep 0.6` is needed to debounce the `B` launch button release.
* **Daemon Detachment:** Always call `disown` immediately after `nohup ... &` in launcher scripts so `SIGHUP`/`SIGTERM` on script exit does not kill the daemon.
* **Frontend Deadlock Prevention:** **Never** run `systemctl restart playfe.service` or `emulationstation.service` inside menu-launched scripts (causes a 90s systemd cgroup deadlock). `playfe` pauses/resumes in 0.1s on `exit 0` and auto-reloads via inotify.
* **Hardware Guides:** For `playfe` internals see [`PLAYFE_MENU_GUIDE.md`](file:///d:/me/r36h/tools/PLAYFE_MENU_GUIDE.md); for `dialog`/`gptokeyb` pitfalls see [`NCURSES_TUI_GUIDE.md`](file:///d:/me/r36h/tools/NCURSES_TUI_GUIDE.md); for `gpio77` LED see [`LED_HARDWARE_GUIDE.md`](file:///d:/me/r36h/tools/LED_HARDWARE_GUIDE.md); for RTL8188EU Wi-Fi see [`WIFI_HARDWARE_GUIDE.md`](file:///d:/me/r36h/tools/WIFI_HARDWARE_GUIDE.md).
