---
trigger: model_decision
description: >-
  R36H physical hardware remote testing, SSH/SFTP deployment lifecycle, and
  execution policy. Apply when deploying, testing, or debugging on a live R36H.
---

# Remote Testing & Deployment Workflow on R36H (SSH / SFTP)

## Execution Policy (On-Demand Only)
* **Do NOT** automatically connect to the physical R36H or run SSH/SFTP deployment cycles on every code edit.
* Perform live hardware testing **ONLY** when the user explicitly instructs to test/deploy.
* **Host / IP Fallback Order:** Try fixed Wi-Fi IP `192.168.1.47` (`wlan0` MAC `90:de:80:54:14:3c`, profile `hi93-B-5G`) first; if unreachable, fall back to mDNS `playos.local` (or `svvv.local` on dArkOS). **Always ask the user** for a manual IP only if both `192.168.1.47` and mDNS fail (or if the user explicitly provides another IP).
* **Auth & Network Stack:** Port `22`, user `ark`, password `ark` (passwordless `sudo -n` enabled). Direct root SSH login is disabled (`PermitRootLogin prohibit-password`); escalate via `sudo`. Network is managed by `NetworkManager` (`nmcli`).

## Remote SSH Execution & Safe Network Cutover (Windows -> R36H)
1. **Force Unix LF from PowerShell:** PowerShell here-strings (`@' ... '@`) emit CRLF (`\r\n`). Always sanitize scripts with `.replace(b"\r\n", b"\n")` before sending/base64-encoding over `paramiko`/SSH.
2. **Detached Jobs via `systemd-run` (Never `nohup ... &` over `paramiko`):** `nohup ... &` keeps SSH channel FDs open so `stdout.read()` blocks until the background job finishes. Reset any previous unit (`sudo systemctl reset-failed <unit> 2>/dev/null || true`) and launch via `sudo systemd-run --unit=<unit> /bin/bash <script>`.
3. **Safe Remote IP / Wi-Fi Cutover (`nmcli`):**
   * Run `nmcli con modify ...` synchronously and verify the profile before switching.
   * Apply via `nmcli device reapply wlan0 || nmcli con up "<profile>"` inside a `systemd-run` watchdog that auto-rolls back to DHCP after ~45s unless a sentinel (e.g., `/tmp/ip_confirm_ok`) is created.
   * Connect to the new IP and touch the sentinel immediately within the same client script.

## 5-Step Testing Lifecycle
1. **Upload (SFTP / SCP):**
   * Transfer tool package to `/roms/tools/<tool_directory>/` and sync entrypoint shortcuts to `/roms/tools/`.
   * Set executable permissions: `chmod 755 /roms/tools/*.sh /roms/tools/<tool_directory>/*.sh`.
2. **Setup / Install (`Install_*.sh`):**
   * Run `sudo bash /roms/tools/<tool_directory>/Install_<Tool>.sh`.
   * Verify binary destination (`/usr/local/bin/<binary>`), config/DB init (`auth.method=noauth`), and systemd unit if applicable.
3. **Stop / Teardown (`Stop_*.sh`):**
   * Run `sudo bash /roms/tools/Stop_<Tool>.sh`.
   * Confirm termination via `pgrep -x "<binary>"` and verify target port is freed.
4. **Start & Verify (`Start_*.sh`):**
   * Run `sudo bash /roms/tools/Start_<Tool>.sh < /dev/null`.
   * Verify background PID, `/dev/tty1` output, and HTTP/socket connectivity (e.g. `200 OK`).
5. **Clean Teardown:**
   * Re-run `Stop_*.sh` to verify repeatable cleanup and 0% leftover CPU/RAM before gaming.
