#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Screenshot Hotkey Daemon for R36H (playOS / ArkOS)
Monitors input devices (/dev/input/event*) for the Volume Up + Volume Down combination.
When triggered:
- Captures active DRM/KMS display via drm_snap (VBlank-synced, tear-free)
- Saves to /roms/00_screenshots/screenshot_YYYYMMDD_HHMMSS.png
- Triggers Camera Shutter flash effect (brief LCD backlight dip ~80ms)
- Latches per-press (1 capture per press until at least one key is released)
- Applies debounce cooldown (1.2s)
"""

import os
import glob
import time
import struct
import select
import signal
import subprocess

SAVE_DIR = "/roms/00_screenshots"
COOLDOWN_SECONDS = 1.2
EV_KEY = 1

# Linux input event codes for Volume Down / Volume Up (odroidgo3-keys)
VOL_DOWN_CODES = {114}
VOL_UP_CODES = {115}

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))

def log(msg):
    print(f"[screenshot_daemon] {msg}", flush=True)

def find_drm_snap():
    for path in (os.path.join(SCRIPT_DIR, "drm_snap"), "/opt/screenshot/drm_snap", "/usr/local/bin/drm_snap"):
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None

class BacklightFlash:
    def __init__(self):
        self.backlight_path = self._find_backlight()

    def _find_backlight(self):
        for path in glob.glob("/sys/class/backlight/*"):
            b_file = os.path.join(path, "brightness")
            if os.path.isdir(path) and os.access(b_file, os.W_OK):
                return b_file
        return None

    def flash(self):
        if not self.backlight_path:
            return
        try:
            with open(self.backlight_path, "r") as f:
                saved = f.read().strip()
            with open(self.backlight_path, "w") as f:
                f.write("0\n")
                f.flush()
            time.sleep(0.08)
            with open(self.backlight_path, "w") as f:
                f.write(f"{saved}\n")
                f.flush()
        except Exception as e:
            log(f"Flash error: {e}")

def capture_screen(flash_ctrl, drm_snap_bin):
    if not drm_snap_bin:
        log("ERROR: drm_snap binary not found.")
        return

    os.makedirs(SAVE_DIR, exist_ok=True)
    timestamp = time.strftime("%Y%m%d_%H%M%S")
    output_path = os.path.join(SAVE_DIR, f"screenshot_{timestamp}.png")

    try:
        res = subprocess.run([drm_snap_bin, output_path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=5)
        if res.returncode == 0 and os.path.exists(output_path) and os.path.getsize(output_path) > 0:
            flash_ctrl.flash()
            subprocess.run(["chown", "ark:ark", output_path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            log(f"Captured screenshot: {output_path}")
        else:
            err = (res.stderr or res.stdout or b"").decode(errors="replace").strip().splitlines()
            err_tail = err[-1] if err else ""
            log(f"Failed to capture screenshot (drm_snap exit code {res.returncode}): {err_tail}")
    except Exception as e:
        log(f"Capture exception: {e}")

def open_input_devices():
    fds = {}
    for dev_path in sorted(glob.glob("/dev/input/event*")):
        try:
            fd = os.open(dev_path, os.O_RDONLY | os.O_NONBLOCK)
            fds[fd] = dev_path
        except Exception:
            pass
    return fds

def close_input_devices(fds):
    for fd in list(fds.keys()):
        try:
            os.close(fd)
        except Exception:
            pass
    fds.clear()

def main():
    log("Starting Screenshot Hotkey Daemon (Volume Up + Volume Down)...")
    drm_snap_bin = find_drm_snap()
    if drm_snap_bin:
        log(f"Capture backend: {drm_snap_bin}")
    else:
        log("WARNING: drm_snap not found! Captures will fail until installed.")

    flash_ctrl = BacklightFlash()
    if flash_ctrl.backlight_path:
        log(f"Backlight controller detected: {flash_ctrl.backlight_path}")
    else:
        log("Notice: Backlight device not writable; flash effect will be disabled.")

    fds = open_input_devices()
    log(f"Monitoring {len(fds)} input devices.")

    vol_up_pressed = set()
    vol_down_pressed = set()
    combo_latched = False
    last_capture_time = 0.0
    last_device_scan = time.time()

    running = True

    def sig_handler(sig, frame):
        nonlocal running
        log("Shutdown signal received. Exiting...")
        running = False

    signal.signal(signal.SIGTERM, sig_handler)
    signal.signal(signal.SIGINT, sig_handler)

    while running:
        now = time.time()
        if now - last_device_scan > 5.0:
            last_device_scan = now
            current_paths = set(glob.glob("/dev/input/event*"))
            monitored_paths = set(fds.values())
            if current_paths != monitored_paths:
                log("Input device topology changed. Re-opening input devices...")
                close_input_devices(fds)
                fds = open_input_devices()
                vol_up_pressed.clear()
                vol_down_pressed.clear()
                combo_latched = False

        if not fds:
            time.sleep(2)
            fds = open_input_devices()
            continue

        try:
            rlist, _, _ = select.select(list(fds.keys()), [], [], 2.0)
        except (select.error, ValueError):
            close_input_devices(fds)
            fds = open_input_devices()
            vol_up_pressed.clear()
            vol_down_pressed.clear()
            combo_latched = False
            continue

        for fd in rlist:
            while True:
                try:
                    data = os.read(fd, 24)
                    if not data or len(data) < 24:
                        break
                    sec, usec, ev_type, ev_code, ev_value = struct.unpack("qqHHi", data)

                    if ev_type == EV_KEY:
                        if ev_code in VOL_UP_CODES:
                            if ev_value in (1, 2):
                                vol_up_pressed.add(fd)
                            elif ev_value == 0:
                                vol_up_pressed.discard(fd)

                        if ev_code in VOL_DOWN_CODES:
                            if ev_value in (1, 2):
                                vol_down_pressed.add(fd)
                            elif ev_value == 0:
                                vol_down_pressed.discard(fd)

                        if vol_up_pressed and vol_down_pressed:
                            if not combo_latched:
                                curr_time = time.time()
                                if curr_time - last_capture_time >= COOLDOWN_SECONDS:
                                    combo_latched = True
                                    last_capture_time = curr_time
                                    log("Combo triggered! Volume Up + Volume Down pressed. Capturing screen...")
                                    capture_screen(flash_ctrl, drm_snap_bin)
                        else:
                            combo_latched = False

                except BlockingIOError:
                    break
                except Exception:
                    close_input_devices(fds)
                    fds = open_input_devices()
                    vol_up_pressed.clear()
                    vol_down_pressed.clear()
                    combo_latched = False
                    break

    close_input_devices(fds)
    log("Daemon stopped cleanly.")

if __name__ == "__main__":
    main()
