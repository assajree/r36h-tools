================================================================================
Set LED Manager v3.1 for R36H (playOS / ArkOS)
TUI สลับสีไฟสถานะ LED (Green/Blue <-> Red) + Auto-Backup, Restore & Auto Mode
================================================================================

1. ภาพรวม (Overview)
--------------------------------------------------------------------------------
สคริปต์ชุดนี้พัฒนาขึ้นมาเพื่อแก้ปัญหาไฟสถานะ (Power Indicator LED) ของเครื่อง R36H
ที่สว่างจ้าแยงตาเวลาเล่นเกมในที่มืด โดยรวมทุกอย่างไว้ในหน้าจอ TUI เดียวที่ใช้งานง่าย
ผ่านปุ่ม D-Pad, A/B และ X/Y บนเครื่อง พร้อมรองรับ FindManager Auto Mode

จุดเด่น:
- โครงสร้าง Single-File Flat (Archetype 3): ก๊อปปี้วางใน /roms/tools/ ใช้งานได้ทันที
- Native Linux dialog + gptokeyb TUI: ควบคุมด้วย A/B = Select/OK, X/Y = Back/Exit
  (พร้อม confirm-before-exit เมื่อกด X/Y ที่หน้า Main Menu) และ ESCDELAY=10
- FindManager Auto Mode & CLI Flags:
  - เปิดผ่าน FindManager หรือรันด้วย --auto จะสลับสีไฟอัตโนมัติ (Green/Blue <-> Red)
    และแสดงผลแบบ plain-text แล้วออกทันทีโดยไม่เปิด TUI
  - รันด้วย --status เพื่อดูสถานะสีไฟปัจจุบัน, batt_led.service และ backup
- Auto-Backup & Restore: สำรองไฟล์ต้นฉบับ (/usr/local/bin/fix_power_led,
  /usr/local/bin/batt_life_warning.py) และสถานะ gpio77 เดิมไว้ที่ /etc/set_led_backup/
  โดยอัตโนมัติในครั้งแรกที่กดเปลี่ยนสี หากนำไปใช้กับเครื่องรุ่นอื่นแล้วไม่ตรงใจ
  สามารถกด [ 3 ] Restore Original Backup เพื่อย้อนกลับสภาพเดิมและลบ backup ออกได้ 100%
- รองรับทั้งรุ่นไฟปกติสีเขียวและสีน้ำเงิน (แสดงเมนูเป็น Green/Blue และ Red)
- จำค่าสีที่เลือกไว้ถาวรข้ามการรีบูต + อัปเดต batt_led.service โดยอัตโนมัติ

2. โครงสร้างไฟล์ (File Structure)
--------------------------------------------------------------------------------
set_led/
├── Set_LED.sh                 <-- สคริปต์ TUI All-in-One (Green/Blue <-> Red + Restore + Auto Mode)
├── README.txt                 <-- คู่มือการใช้งานและ Changelog
└── images/
    └── Set_LED-thumb.png      <-- ไอคอน Cover Art ขนาด 512x512 PNG

3. วิธีใช้งาน / ติดตั้ง (Installation)
--------------------------------------------------------------------------------
คัดลอกไฟล์ไปยัง /roms/tools/ (หรือ /roms/ports/) บนเครื่อง R36H:
- Set_LED.sh                 -> /roms/tools/Set_LED.sh (chmod +x)
- images/Set_LED-thumb.png   -> /roms/tools/images/Set_LED-thumb.png

จากนั้นเปิดเมนู TOOLS บนตัวเครื่องแล้วเลือก "Set_LED":
- [ 1 ] Green/Blue (Default)     : สลับกลับเป็นไฟปกติของตัวเครื่อง (gpio77 = 0)
- [ 2 ] Red (Night Mode)         : สลับเป็นไฟสีแดงสบายตาสำหรับเล่นกลางคืน (gpio77 = 1)
- [ 3 ] Restore Original Backup  : คืนค่าไฟล์และสถานะ gpio77 ต้นฉบับ + ลบ /etc/set_led_backup/

การควบคุม TUI:
- D-Pad Up/Down   : เลือกรายการเมนู
- D-Pad Left/Right: สลับปุ่มด้านล่าง (<Select> / <Exit>)
- A / B (Enter)   : ยืนยันปุ่มที่เลือก
- X / Y (Esc)     : ออก (พร้อมหน้าต่างยืนยันก่อนออก)

หรือรันผ่าน SSH / CLI:
$ sudo bash /roms/tools/Set_LED.sh           # เปิดหน้าเมนู TUI
$ sudo bash /roms/tools/Set_LED.sh --status  # แสดงสถานะปัจจุบันแบบ plain-text
$ sudo bash /roms/tools/Set_LED.sh --auto    # สลับสีไฟอัตโนมัติ (Toggle)

4. ข้อมูลทางเทคนิคเกี่ยวกับฮาร์ดแวร์ R36H (Technical Notes)
--------------------------------------------------------------------------------
- หลอดไฟของเครื่อง R36H เป็นแบบ Bi-Color LED ควบคุมผ่านขา GPIO 77
- gpio77 = 0 : ไฟสีปกติ (สีเขียวหรือสีน้ำเงิน ขึ้นอยู่กับล็อต/รุ่นของบอร์ด)
- gpio77 = 1 : ไฟสีแดง (แสงนุ่มนวล สบายตากว่าในที่มืด)
- ฮาร์ดแวร์ไม่มีวงจรตัดไฟแยก จึงไม่สามารถสั่งดับไฟสนิท 100% ผ่าน Software ได้
  (หากต้องการมืดสนิท ต้องติดเทปดำทับหลอดไฟด้านในตัวเครื่อง)
- ดูรายละเอียดเชิงลึกฉบับเต็มได้ที่ .agents/rules/r36h-led-hardware.md

5. Changelog
--------------------------------------------------------------------------------
[2026-12-21] v3.1 (R36H Tool Standardization)
- เพิ่ม FindManager Auto Mode (Pure Bash /proc walk) และ CLI flags: --status, --auto
  (โหมด --auto จะสลับสีไฟ Green/Blue <-> Red อัตโนมัติและพิมพ์ผลลัพธ์แบบ plain-text)
- เปลี่ยนมาสร้าง /tmp/set_led_keys.gptk เฉพาะสคริปต์ (a/b=enter, x/y=esc,
  select=tab, start=enter) และเลิก fallback ไป /opt/inttools/keys.gptk
- เพิ่ม export ESCDELAY=10, global --backtitle ("Set LED | A,B = OK | X,Y = BACK")
  และ confirm_exit() เมื่อกด X/Y ที่หน้า Main Menu (<Exit> ออกทันที)
- เปลี่ยนปุ่มยืนยันเป็น <Select> / <Exit> และเพิ่ม dialog --infobox แสดงสถานะขณะ
  apply/restore ไฟและรีสตาร์ท batt_led.service
- อัปเดตเอกสาร README.txt ให้ตรงกับโครงสร้างปัจจุบันและเป้าหมาย Deploy หลัก /roms/tools/
