# R36H (playOS 4.0) Wi-Fi Stability & Troubleshooting Knowledge

เอกสารสรุปองค์ความรู้จากการตรวจสอบปัญหา Wi-Fi หลุดบนเครื่อง **R36H (playOS 4.0, Kernel `4.4.189`)** เพื่อให้เครื่องอื่นหรือทีมงานที่ส่วนกลางใช้ตรวจสอบและแก้ไขต่อได้อย่างรวดเร็ว

---

## 1. ข้อเท็จจริงที่พิสูจน์แล้ว (Root Cause Summary)

### 1.1 `screen_off` ไม่ใช่สาเหตุที่ทำให้ Wi-Fi หลุด
- [`screen_off`](screen_off/screen_off/daemon/auto_screen_off_daemon.py) ทำเพียง **2 อย่าง** เมื่อครบเวลา idle:
  1. เขียน `0` ไปที่ `/sys/class/backlight/*/brightness` (ปิดไฟหน้าจออย่างเดียว ไม่ได้สั่ง `systemctl suspend`)
  2. ปรับ CPU `scaling_governor` เป็น `conservative` / `schedutil` / `powersave`
- **ไม่เกี่ยวข้อง** กับ `wlan0`, USB OTG, `NetworkManager`, หรือ `wpa_supplicant` (พบใน log จริงว่า Wi-Fi หลุดทั้งตอนจอเปิดอยู่และตอนจอดับ)

### 1.2 สาเหตุที่วางเครื่องไว้แล้ว Wi-Fi หายถาวร: `/usr/local/bin/wifi_monitor.sh`
- บน playOS อาจมี `wifi_monitor.service` รัน `/usr/local/bin/wifi_monitor.sh` อยู่เบื้องหลัง
- ค่าเริ่มต้นตั้ง `MONITOR_TIMEOUT=600` (10 นาที) และเมื่อต่อกลับไม่สำเร็จจะเรียก `Monitor_Disable_Wifi()` ซึ่ง:
  - สั่ง `rfkill block wifi` และ `nmcli radio wifi off`
  - mask `wpa_supplicant.service`
  - เพิ่ม `blacklist` ลง `/etc/modprobe.d/blacklist.conf` และ remove USB device `1-1`
  - สั่งหยุด `ssh.service`, `smbd`, `nmbd`, `filebrowser`
- **วิธีแก้:** ตั้ง `MONITOR_TIMEOUT=999999` และปิดการเรียก `Monitor_Disable_Wifi` (ใช้ [`WiFi_Fix.sh`](wifi_fix/WiFi_Fix.sh) จัดการให้อัตโนมัติได้)

### 1.3 อาการ `OnDeAuth(wlan0) reason=7` ซ้ำๆ ทุก ~65–70 วินาที
- พบในเคส USB Wi-Fi Realtek **RTL8811CU / RTL8821CU (`0bda:c811`, driver `8821cu`)**
- แม้ปิด Power Save ทั้งหมดแล้ว (`rtw_power_mgnt=0`, `rtw_ips_mode=0`, `rtw_enusbss=0`, `rtw_btcoex_enable=0`, `wifi.powersave=2`, `usbcore.autosuspend=-1`) และล็อก BSSID แล้ว ก็ยังเกิด `OnDeAuth(wlan0) reason=7` (*Class 3 frame received from nonassociated STA*) ทุก ~53–70 วินาที
- **สาเหตุหลัก:** ความแออัด/ชนกันของ Channel กับ Router/AP หรือพฤติกรรมของ AP ตัวนั้นเอง:
  - เช่น `2.4GHz` ช่อง `11` ชนกับ AP เพื่อนบ้านหลายตัว หรือ `5GHz` ช่อง `36` มี Extender (`97%`) และ AP อื่น (`84%`) ทับอยู่บนช่องเดียวกัน
  - **หมายเหตุสำหรับ Range Extender (เช่น TP-Link RE505X):** ในโหมด Repeater/Extender จะเปลี่ยน Channel เองไม่ได้ (จะล็อกตาม Main Router) ต้องไปเปลี่ยน Channel ที่ **Main Router** (แนะนำ `2.4GHz -> Ch 1 หรือ 6`, `5GHz -> Ch 40–48 หรือ 149–161`) หรือเปลี่ยน RE505X เป็น AP Mode (ต่อสาย LAN)

---

## 2. Checklist สำหรับตรวจเช็คเครื่องที่ส่วนกลาง (SSH)

รันคำสั่งชุดนี้บนเครื่องเป้าหมายเพื่อดูภาพรวมทันที:

```bash
# 1. รันสคริปต์วินิจฉัยแบบไม่แก้ไฟล์ (หรือรันแบบ auto เพื่อตั้งค่าทั้งหมด)
sudo bash /roms/tools/WiFi_Fix.sh --status

# 2. เช็ค USB Wi-Fi และไดรเวอร์ที่โหลดอยู่
lsusb
readlink -f /sys/class/net/wlan0/device/driver

# 3. เช็คพารามิเตอร์ Power Management ของไดรเวอร์ (ตัวอย่าง 8821cu)
grep -H "" /sys/module/8821cu/parameters/rtw_power_mgnt \
           /sys/module/8821cu/parameters/rtw_ips_mode \
           /sys/module/8821cu/parameters/rtw_enusbss \
           /sys/module/8821cu/parameters/rtw_btcoex_enable 2>/dev/null

# 4. เช็คจำนวนครั้งที่หลุด (OnDeAuth) ใน boot ปัจจุบัน
journalctl -b --no-pager | grep -c "OnDeAuth"
journalctl -b --no-pager | grep -E "OnDeAuth|CTRL-EVENT-DISCONNECTED" | tail -n 20

# 5. สแกนคลื่นรอบข้างเพื่อดู Channel ที่ชนกัน
nmcli -f IN-USE,SSID,BSSID,CHAN,FREQ,SIGNAL dev wifi list ifname wlan0 --rescan yes
```

---

## 3. ค่ามาตรฐานหลังลง playOS 4.0 ใหม่

สามารถใช้ [`wifi_fix/WiFi_Fix.sh`](wifi_fix/WiFi_Fix.sh) ตั้งค่าให้ครบชุดเดียว หรือตรวจสอบไฟล์ต่อไปนี้:
- `/etc/modprobe.d/8821cu.conf`: `options 8821cu rtw_power_mgnt=0 rtw_ips_mode=0 rtw_enusbss=0 rtw_btcoex_enable=0`
- `/etc/modprobe.d/99-wifi-no-powersave.conf`: `8188eu` / `8188fu` no-powersave + `options usbcore autosuspend=-1`
- `/etc/NetworkManager/conf.d/wifi-powersave-off.conf`: `wifi.powersave = 2`
- `/etc/NetworkManager/conf.d/99-wifi-scan-mac.conf`: `wifi.scan-rand-mac-address=no`
- `/usr/local/bin/wifi_monitor.sh`: `MONITOR_TIMEOUT=999999` และปิดการเรียก `Monitor_Disable_Wifi`
