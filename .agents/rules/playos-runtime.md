---
trigger: model_decision
description: >-
  playOS runtime quirks, service/process patterns, input loops, background
  detachment, and setup_ui / SDL2 bitmap font rules for R36H tool development.
---

# playOS Runtime Quirks & Patterns

## 1. Built-in `remote-autostart.service` & Port 80
* `/etc/systemd/system/remote-autostart.service` starts `filebrowser` on port `80` at boot (`/home/ark/.config/filebrowser.db`).
* Always check if `filebrowser` is already running before starting on port `80` to avoid `bind: address already in use`.
* Apply `filebrowser config set -d /home/ark/.config/filebrowser.db --auth.method=noauth` when configuring `noauth`.

## 2. Process Matching (`pgrep -x` vs `pgrep -f`)
* `/proc/<pid>/cmdline` often holds the short binary name (e.g. `filebrowser`), not the full path.
* Always use exact process matching: `pgrep -x "<binary_name>" > /dev/null 2>&1` (never `pgrep -f` on full path or bare substring).

## 3. Dual-Input Listener (`wait_for_exit`)
* Interactive SSH has `[ -t 0 ]`; EmulationStation/`playfe` launches with `stdin` on `/dev/null`.
* Never use `wait -n $PIDS || wait $PIDS` (EOF causes `read` to exit `1`, blocking `wait $PIDS` forever).
* Standard non-blocking pattern:
  ```bash
  wait_for_exit() {
      (
          if [ -t 0 ]; then read -s -n 1 -r 2>/dev/null
          elif [ -c /dev/tty1 ]; then read -s -n 1 -r < /dev/tty1 2>/dev/null
          else read -s -n 1 -r 2>/dev/null; fi
      ) &
      INPUT_PIDS="$!"
      for ev in /dev/input/event*; do
          [ -r "$ev" ] && ( dd if="$ev" of=/dev/null bs=16 count=1 2>/dev/null ) & INPUT_PIDS="$INPUT_PIDS $!"
      done
      wait -n $INPUT_PIDS 2>/dev/null || sleep 2
      kill -9 $INPUT_PIDS 2>/dev/null || true
  }
  ```

## 4. Background Daemon Detachment (`disown`)
* Always call `disown` right after `nohup "$BIN" ... > /tmp/<tool>.log 2>&1 &` so launcher exit does not send `SIGHUP`/`SIGTERM` to the daemon.

## 5. `setup_ui` Policy & SDL2 Bitmap Font Bit-Order
* Use `setup_ui` **only** when the user explicitly requests a graphical Setup Wizard or controller menu; otherwise keep `Install_<Tool>.sh` simple and non-interactive.
* Copy **only** the pre-compiled ARM64 binary `setup_ui/setup_ui` into `<tool_name>/app/` or `daemon/`; keep all `.c` source files centrally in `setup_ui/`.
* Pause/resume `FindManager|playfe` around `setup_ui`: `pkill -STOP -f "FindManager|playfe"` ... `pkill -CONT -f "FindManager|playfe"`.
* **LSB vs MSB Bit-Order:** `font8x8_basic` is LSB-first (`'C'` = `{0x3C, 0x66, 0x03, ...}`), so SDL2 rendering loops **must** use `bits & (1 << col)` (never `0x80 >> col`, which mirrors text horizontally).

## 6. SSH (`sshd`) Service & Listener Detection
* When connected over SSH, `sshd-session` remains inside `ssh.service`'s systemd cgroup, so `systemctl is-active --quiet ssh.service` still reports `active` after the `sshd` listener stops. Check live status with `pgrep -x sshd >/dev/null 2>&1` (matches only the `sshd` listener, not `sshd-session`).
* On playOS, `ssh.service` is `disabled` in systemd (started via `remote-autostart.service`), and `systemctl disable --now ssh.service` may not stop a running listener. Always run `systemctl stop ssh.service sshd.service ssh.socket` explicitly before `systemctl disable`.
* Only run `pkill -x sshd` when `IS_SSH=0` (or avoid killing active SSH sessions mid-script), and run `systemctl unmask ssh.service sshd.service ssh.socket` + `mkdir -p /run/sshd` before starting SSH.

## 7. Samba (`smbd`) & Windows 10/11 Compatibility
* Default playOS `/etc/samba/smb.conf` sets `map to guest = bad user` + `guest ok = yes` with an empty `pdbedit -L` database. Windows 10/11 blocks unauthenticated guest SMB logins (`AllowInsecureGuestAuth = 0`) without prompting for credentials.
* When enabling Samba, provision the `ark` Samba user if missing (`printf "ark\nark\n" | smbpasswd -s -a ark`) and set `map to guest = never` + `guest ok = no` in `/etc/samba/smb.conf` (preserving `.orig` backup) so Windows prompts for `ark` / `ark` credentials.
