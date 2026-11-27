# AGENTS.md - Screenshot Tool Guidelines (R36H / playOS)

## 1. Display Capture Standard (`drm_snap`)
- **NEVER use `ffmpeg -f fbdev -i /dev/fb0`** for screen capture on R36H (`playOS 4.0`). It fails with `exit code 234` during `/dev/tty1` `dialog` TUI sessions and can trigger a kernel Oops leaving `ffmpeg` stuck in uninterruptible `D` state (which also hangs `ps` and `pkill -f`).
- **Always use `drm_snap`** (VBlank-synced `drmWaitVBlank` + `DMA_BUF_IOCTL_SYNC` + `memcpy` to RAM + `zlib` PNG) as the sole capture engine (~58 ms, tear-free across `playfe`, games, and `/dev/tty1` TUI).

## 2. Hotkey Latching & Packaging
- Hotkey daemon uses `Volume Up + Volume Down` (`115` + `114`) with an edge-triggered latch (`combo_latched`) so holding the combo captures **1 shot per press** until at least one key is released.
- Maintain Archetype 2 flat layout (`Screenshot_Setup.sh` + `screenshot/` + `images/Screenshot_Setup-thumb.png`) with zero `.sh` files inside `screenshot/` so both `/roms/tools/` and `/roms/ports/` work via dynamic `$SCRIPT_DIR`.
