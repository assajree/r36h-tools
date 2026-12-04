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
* **IP Address:** Dynamic / User-provided (e.g. `192.168.1.205`). **Always ask the user** if unknown or if connection fails.
* **Auth:** Port `22`, user `ark`, password `ark`. Direct root SSH password login is disabled (`PermitRootLogin prohibit-password`); escalate via `sudo -i` or `sudo <cmd>`.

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
