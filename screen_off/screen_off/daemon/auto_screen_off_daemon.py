#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Auto Screen Off Daemon for R36H (playOS)
Monitors all input devices (/dev/input/event*).
When idle for TIMEOUT_SECONDS (default 60s / 1 minute):
- Saves current LCD backlight brightness & CPU scaling governor(s)
- Turns off LCD backlight to 0 (and blanks fb0) to preserve screen & battery
- Switches CPU governor to 'powersave' (fallback 'conservative') to save power
- Keeps CPU, Wi-Fi, SSH, web services, and background downloads active
- Wakes up immediately upon any gamepad button, D-pad, or key press and
  restores the previous brightness & CPU governor(s)
"""

import os
import sys
import glob
import time
import struct
import select
import signal

DEFAULT_TIMEOUT = 60  # 1 minute
GOVERNOR_STATE_FILE = "/run/screen_off_governor.state"
PREFERRED_GOVERNORS = ("conservative", "schedutil", "powersave")


def log(msg):
    print(f"[auto_screen_off] {msg}", flush=True)


class GovernorController:
    """Manages saving and restoring CPU scaling_governor across policies."""

    def __init__(self, state_file=GOVERNOR_STATE_FILE):
        self.state_file = state_file
        self.saved_governors = {}

    @staticmethod
    def _discover_governor_paths():
        candidates = sorted(glob.glob("/sys/devices/system/cpu/cpufreq/policy*/scaling_governor"))
        if not candidates:
            candidates = sorted(glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_governor"))

        seen_real = set()
        paths = []
        for path in candidates:
            real = os.path.realpath(path)
            if real not in seen_real and os.access(real, os.W_OK):
                seen_real.add(real)
                paths.append(real)
        return paths

    @staticmethod
    def _pick_target_governor(gov_path):
        avail_path = os.path.join(os.path.dirname(gov_path), "scaling_available_governors")
        try:
            with open(avail_path, "r") as f:
                available = f.read().split()
            for gov in PREFERRED_GOVERNORS:
                if gov in available:
                    return gov
        except Exception:
            pass
        return None

    def _load_state_file(self):
        if not os.path.exists(self.state_file):
            return None
        try:
            data = {}
            with open(self.state_file, "r") as f:
                for line in f:
                    line = line.strip()
                    if "=" in line:
                        path, gov = line.split("=", 1)
                        if path and gov:
                            data[path] = gov
            return data if data else None
        except Exception:
            pass
        return None

    def _save_state_file(self, data):
        if not data:
            return
        try:
            tmp_path = f"{self.state_file}.tmp.{os.getpid()}"
            with open(tmp_path, "w") as f:
                for path, gov in data.items():
                    f.write(f"{path}={gov}\n")
            os.replace(tmp_path, self.state_file)
        except Exception as e:
            log(f"Warning: could not write governor state file: {e}")

    def _remove_state_file(self):
        try:
            if os.path.exists(self.state_file):
                os.remove(self.state_file)
        except Exception:
            pass

    def set_powersave(self):
        paths = self._discover_governor_paths()
        if not paths:
            return

        # Respect existing state file if another screen_off instance already saved it
        existing = self._load_state_file()
        if existing is not None:
            self.saved_governors = existing
        else:
            saved = {}
            for path in paths:
                target = self._pick_target_governor(path)
                if not target:
                    continue
                try:
                    with open(path, "r") as f:
                        current = f.read().strip()
                    if current and current != target:
                        saved[path] = current
                except Exception:
                    pass
            self.saved_governors = saved
            self._save_state_file(saved)

        for path in paths:
            target = self._pick_target_governor(path)
            if not target:
                continue
            try:
                with open(path, "w") as f:
                    f.write(f"{target}\n")
                log(f"CPU governor set to '{target}' ({os.path.basename(os.path.dirname(path))}).")
            except Exception as e:
                log(f"Error setting CPU governor on {path}: {e}")

    def restore(self):
        state = self._load_state_file() or self.saved_governors
        if state:
            for path, orig_gov in state.items():
                if not orig_gov or not os.access(path, os.W_OK):
                    continue
                try:
                    with open(path, "w") as f:
                        f.write(f"{orig_gov}\n")
                    log(f"CPU governor restored to '{orig_gov}' ({os.path.basename(os.path.dirname(path))}).")
                except Exception as e:
                    log(f"Error restoring CPU governor on {path}: {e}")
        self.saved_governors = {}
        self._remove_state_file()


class ScreenController:
    def __init__(self):
        self.backlight_dir = self._find_backlight()
        self.saved_brightness = 100
        self.is_screen_off = False
        self.governor = GovernorController()
        self._init_saved_brightness()

    def _find_backlight(self):
        for path in glob.glob("/sys/class/backlight/*"):
            brightness_file = os.path.join(path, "brightness")
            if os.path.isdir(path) and os.access(brightness_file, os.W_OK):
                return path
        return None

    def _init_saved_brightness(self):
        if not self.backlight_dir:
            return
        b_file = os.path.join(self.backlight_dir, "brightness")
        try:
            with open(b_file, "r") as f:
                val = int(f.read().strip())
                if val > 0:
                    self.saved_brightness = val
                    return
        except Exception:
            pass

        max_file = os.path.join(self.backlight_dir, "max_brightness")
        try:
            with open(max_file, "r") as f:
                val = int(f.read().strip())
                if val > 0:
                    self.saved_brightness = val
                    return
        except Exception:
            pass
        self.saved_brightness = 100

    def turn_off(self):
        if self.is_screen_off:
            return

        # 1. Update saved brightness before turning off
        if self.backlight_dir:
            b_file = os.path.join(self.backlight_dir, "brightness")
            try:
                with open(b_file, "r") as f:
                    val = int(f.read().strip())
                    if val > 0:
                        self.saved_brightness = val
            except Exception:
                pass

        log(f"Turning off backlight (saved brightness: {self.saved_brightness})...")

        # 2. Blank backlight (instant 0ms, no fb0/blank panel re-init lag)
        if self.backlight_dir:
            b_file = os.path.join(self.backlight_dir, "brightness")
            try:
                with open(b_file, "w") as f:
                    f.write("0\n")
            except Exception as e:
                log(f"Error setting backlight to 0: {e}")

        # 3. Switch CPU governor to powersave
        self.governor.set_powersave()

        self.is_screen_off = True

    def turn_on(self):
        if not self.is_screen_off:
            return

        log(f"Input detected! Restoring CPU governor and backlight ({self.saved_brightness})...")

        # 1. Restore CPU governor first for snappy wake
        self.governor.restore()

        # 2. Restore backlight immediately
        if self.backlight_dir:
            b_file = os.path.join(self.backlight_dir, "brightness")
            try:
                with open(b_file, "w") as f:
                    f.write(f"{self.saved_brightness}\n")
            except Exception as e:
                log(f"Error restoring backlight: {e}")

        self.is_screen_off = False


def open_input_devices():
    """Opens all readable /dev/input/event* devices in non-blocking mode."""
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


def drain_input(fd):
    """Flushes buffered event packets from a file descriptor."""
    while True:
        r, _, _ = select.select([fd], [], [], 0)
        if not r:
            break
        try:
            data = os.read(fd, 24)
            if not data:
                break
        except Exception:
            break


def has_wake_input(fd, analog_threshold=540):
    """Reads pending events and returns True only on button press, HAT, or analog >= threshold."""
    woke = False
    while True:
        r, _, _ = select.select([fd], [], [], 0)
        if not r:
            break
        try:
            data = os.read(fd, 24)
            if not data or len(data) < 24:
                break
            _, _, ev_type, ev_code, ev_val = struct.unpack("llHHi", data[:24])
            if (
                (ev_type == 1 and ev_val == 1)
                or (ev_type == 3 and ev_code in (16, 17) and ev_val != 0)
                or (ev_type == 3 and ev_code in (0, 1, 3, 4) and abs(ev_val) >= analog_threshold)
            ):
                woke = True
        except Exception:
            break
    return woke


def run_daemon(timeout_seconds=DEFAULT_TIMEOUT):
    screen = ScreenController()
    log(f"Starting auto screen off daemon with {timeout_seconds}s timeout...")
    if screen.backlight_dir:
        log(f"Backlight controller: {screen.backlight_dir}")
    else:
        log("Warning: No writable backlight device detected.")

    # Self-pipe for manual screen-off trigger via SIGUSR1
    wake_r, wake_w = os.pipe()
    os.set_blocking(wake_r, False)
    os.set_blocking(wake_w, False)

    # Register signal handlers for clean exit & manual trigger
    def sig_handler(signum, frame):
        log(f"Received signal {signum}, restoring screen and exiting...")
        screen.turn_on()
        sys.exit(0)

    def sigusr1_handler(signum, frame):
        try:
            os.write(wake_w, b"1")
        except Exception:
            pass

    signal.signal(signal.SIGINT, sig_handler)
    signal.signal(signal.SIGTERM, sig_handler)
    signal.signal(signal.SIGUSR1, sigusr1_handler)

    fds = open_input_devices()
    log(f"Monitoring {len(fds)} input devices for activity.")

    last_activity = time.monotonic()

    try:
        while True:
            # Re-check and open newly connected input devices if any were added
            current_paths = set(glob.glob("/dev/input/event*"))
            open_paths = set(fds.values())
            if current_paths != open_paths:
                close_input_devices(fds)
                fds = open_input_devices()
                log(f"Input device topology changed. Now monitoring {len(fds)} devices.")

            fd_list = list(fds.keys())
            if not fd_list:
                time.sleep(2)
                fds = open_input_devices()
                continue

            if screen.is_screen_off:
                # Screen is currently OFF: wake on button press, HAT, or analog >= 30%
                r, _, _ = select.select(fd_list + [wake_r], [], [], None)
                if wake_r in r:
                    try:
                        os.read(wake_r, 64)
                    except Exception:
                        pass
                input_r = [fd for fd in r if fd != wake_r]
                if input_r:
                    should_wake = False
                    for active_fd in input_r:
                        if has_wake_input(active_fd):
                            should_wake = True
                    if should_wake:
                        screen.turn_on()
                        for active_fd in input_r:
                            drain_input(active_fd)
                        last_activity = time.monotonic()
            else:
                # Screen is currently ON: calculate remaining idle time
                elapsed = time.monotonic() - last_activity
                remaining = timeout_seconds - elapsed

                if remaining <= 0:
                    # Timeout reached without input -> Turn screen off
                    screen.turn_off()
                    continue

                r, _, _ = select.select(fd_list + [wake_r], [], [], remaining)
                if wake_r in r:
                    try:
                        os.read(wake_r, 64)
                    except Exception:
                        pass
                    log("Manual screen-off trigger (SIGUSR1) received.")
                    time.sleep(0.8)
                    for fd in fd_list:
                        drain_input(fd)
                    screen.turn_off()
                    continue

                if r:
                    # Input received while screen is on -> Reset idle timer
                    last_activity = time.monotonic()
                    for active_fd in r:
                        drain_input(active_fd)
                else:
                    # select() timed out -> 60s idle reached!
                    screen.turn_off()

    finally:
        screen.turn_on()
        close_input_devices(fds)
        for pfd in (wake_r, wake_w):
            try:
                os.close(pfd)
            except Exception:
                pass


if __name__ == "__main__":
    timeout = DEFAULT_TIMEOUT
    if len(sys.argv) > 1:
        try:
            val = int(sys.argv[1])
            if val > 0:
                timeout = val
        except ValueError:
            pass
    run_daemon(timeout)
