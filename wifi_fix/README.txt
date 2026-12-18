==============================================================================
WiFi_Fix - Post-Install Wi-Fi Stability & Diagnostics for R36H (playOS 4.0)
==============================================================================

[ General Information / ข้อมูลทั่วไป ]
A one-shot post-install tool for playOS 4.0 on R36H that configures persistent
Wi-Fi stability settings and prints hardware/connection diagnostics.

เครื่องมือ One-Shot สำหรับตั้งค่าหลังลง playOS 4.0 ใหม่บน R36H เพื่อลดปัญหา Wi-Fi
หลุดหรือถูกตัดการเชื่อมต่ออัตโนมัติ พร้อมแสดงข้อมูลวินิจฉัย (Diagnostics) ทันที

What it configures / สิ่งที่ตั้งค่าให้อัตโนมัติ:
1. /etc/modprobe.d/8821cu.conf
   -> options 8821cu rtw_power_mgnt=0 rtw_ips_mode=0 rtw_enusbss=0 rtw_btcoex_enable=0
2. /etc/modprobe.d/99-wifi-no-powersave.conf
   -> 8188eu / 8188fu no-powersave + usbcore autosuspend=-1 (and live USB power=on)
3. /etc/NetworkManager/conf.d/wifi-powersave-off.conf & 99-wifi-scan-mac.conf
   -> wifi.powersave = 2, wifi.scan-rand-mac-address = no
4. /usr/local/bin/wifi_monitor.sh (if present)
   -> Backups to .bak, sets MONITOR_TIMEOUT=999999, disables Monitor_Disable_Wifi
      auto-kill so Wi-Fi/SSH stays active when idle.

------------------------------------------------------------------------------
[ Deployment / วิธีติดตั้งลงเครื่อง ]
------------------------------------------------------------------------------
Standalone tool (no subfolder required on device):
  Copy 'WiFi_Fix.sh' -> /roms/tools/WiFi_Fix.sh
  Copy 'images/WiFi_Fix-thumb.png' -> /roms/tools/images/WiFi_Fix-thumb.png

------------------------------------------------------------------------------
[ Usage / วิธีใช้งาน ]
------------------------------------------------------------------------------
1. From playOS / playfe:
   Go to TOOLS -> Launch "WiFi_Fix.sh" (applies settings & shows diagnostics).
2. From FindManager (Auto Mode):
   Select "WiFi_Fix.sh" -> runs non-interactively and prints plain-text report.
3. From SSH / Terminal:
   sudo bash /roms/tools/WiFi_Fix.sh            # Apply tweaks + show diagnostics
   sudo bash /roms/tools/WiFi_Fix.sh --status   # Show diagnostics only
   sudo bash /roms/tools/WiFi_Fix.sh --restore  # Restore .bak backups

------------------------------------------------------------------------------
[ Changelog ]
------------------------------------------------------------------------------
[2026-12-18]
- Initial release: One-shot post-install Wi-Fi stability configurator and
  diagnostics tool for playOS 4.0 (8821cu / 8188eu / NetworkManager /
  wifi_monitor.sh).
==============================================================================
