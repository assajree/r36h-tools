==============================================================================
Power Button Hold-to-Shutdown Suite for R36H (playOS / dArkOS / ArkOS)
==============================================================================

[ภาษาไทย]
ชุดเครื่องมือ All-in-One สำหรับจัดการระบบปุ่ม Power บนเครื่อง R36H
โดยมอนิเตอร์ชิป RK8xx PMIC ช่วยให้สามารถกดปุ่ม Power ค้างเพื่อสั่งปิดเครื่อง
พร้อมหน้าจอกราฟิกนับถอยหลัง โดยระบบจะทำการบันทึกข้อมูล ปิดเกม และสั่ง sync SD Card
อย่างปลอดภัยก่อนปิดเครื่อง เพื่อถนอมอุปกรณ์และไม่ทำให้การ์ดความจำเสียหาย

จุดเด่นสำคัญ:
- สถาปัตยกรรม Archetype 2 (Side-by-Side Packaging) รองรับทั้ง /roms/ports/ และ /roms/tools/
- ตัวจัดการ All-in-One TUI (Power_Button_Setup.sh) ควบคุมด้วยจอยเกมผ่าน Native dialog + gptokeyb (ไม่ใช้ fb0_mirror)
- เมนูแยกระหว่างก่อนติดตั้ง (แสดง Install Default / Custom) และหลังติดตั้ง (แสดงเมนูตั้งค่าและ Uninstall)
- ตั้งค่าไดนามิกได้ 3 ส่วน:
  1. Hold Duration: ระยะเวลากดค้างก่อนนับถอยหลัง (1.0 วิ, 2.0 วิ, 3.0 วิ)
  2. Countdown Duration: เวลานับถอยหลังปิดเครื่อง (0 วิ ปิดทันที, 3 วิ, 5 วิ, 10 วิ)
  3. Short Press Action: พฤติกรรมเมื่อกดปุ่มสั้น (Sleep พักเครื่อง / Screen Off ดับจอ / None ไม่ทำอะไร)
- หน้าจอกราฟิกนับถอยหลัง (countdown_ui): รองรับการกดยกเลิกเฉพาะปุ่มหน้าจอย A, B, X, Y เท่านั้น
  (ป้องกัน Stick Drift หรือ D-pad ลั่นยกเลิกเอง)
- ออกจากโปรแกรมทันที (exit 0) หลังติดตั้งหรือถอนการติดตั้งเสร็จ เพื่อคืนหน้าจอสู่เกมทันที

โครงสร้างชุดไฟล์:
power_button/
├── Power_Button_Setup.sh         <-- ตัวจัดการ All-in-One TUI (เปิดจากเมนู Ports หรือ Tools)
├── README.txt                    <-- คู่มือการใช้งาน
├── images/                       <-- ภาพหน้าปก 512x512
│   └── Power_Button_Setup-thumb.png
└── power_button/                 <-- โฟลเดอร์ข้อมูลภายใน (วางคู่กับตัวเปิด)
    ├── Power_Button_Setup.sh     <-- สำเนาสคริปต์
    ├── app/
    │   ├── Power_Button_Setup-thumb.png
    │   └── status.conf           <-- ไฟล์คอนฟิกสถานะ
    └── daemon/
        ├── countdown_ui          <-- ไบนารี Overlay นับถอยหลัง (รับปุ่ม A, B, X, Y)
        ├── power_button_daemon.py<-- สคริปต์ Daemon ตรวจจับปุ่ม Power
        └── power-button-daemon.service

บันทึกการเปลี่ยนแปลง (Changelog):
[2026-12-17]
- เพิ่มตัวเลือก Countdown 0 วินาที (Instant Shutdown) ใน Power_Button_Setup.sh และ power_button_daemon.py (สั่นเตือนสั้นๆ แล้วปิดเครื่องทันทีโดยไม่เปิดหน้าจอ countdown_ui)
- ปรับสีตัวเลขและแถบความคืบหน้าใน countdown_ui เป็น 3 ช่วงตามเวลาที่ตั้ง/3: เขียว (> 2/3) -> เหลือง (> 1/3) -> แดง (1/3 สุดท้าย)
- เพิ่มระบบ Auto-sync ใน Power_Button_Setup.sh ให้ซิงค์ไฟล์ daemon และ countdown_ui ไปยังระบบอัตโนมัติเมื่อเปิดเมนูหลังอัปเดตไฟล์ใหม่
- รองรับ FindManager Auto Mode และ CLI flags (--auto, --status) สำหรับติดตั้ง/ตรวจสอบสถานะแบบ non-interactive
- ปรับมาตรฐานปุ่มควบคุม TUI (A/B = เลือก/ตกลง, X/Y = ย้อนกลับ พร้อม ESCDELAY=10) และเพิ่มการยืนยันก่อนออกจากเมนูหลัก

------------------------------------------------------------------------------
[English]
Power Button Hold-to-Shutdown Suite for R36H Handheld Console.
Monitors RK8xx PMIC power key with dynamic hold, countdown, and short-press handling.

Features:
- Native /dev/tty1 ncurses dialog with gptokeyb (zero fb0_mirror).
- State-aware menu: Clean install modes (Default / Custom) and post-install configuration.
- Custom countdown overlay cancellable strictly via face buttons A, B, X, Y.
- Graceful shutdown sequence: flushes save states and syncs SD card cleanly before poweroff.

Changelog:
[2026-12-17]
- Added 0-second (Instant Shutdown) countdown option in Power_Button_Setup.sh and power_button_daemon.py (triggers short haptic rumble and shuts down immediately without launching countdown_ui).
- Updated countdown_ui digit and progress bar colors to 3-tier intervals based on total duration / 3: Green (> 2/3) -> Yellow (> 1/3) -> Red (final 1/3).
- Added auto-sync in Power_Button_Setup.sh to automatically update installed daemon binaries and restart the service when newer files are detected.
- Added FindManager Auto Mode and CLI flags (--auto, --status) for non-interactive setup and status checks.
- Standardized TUI gamepad controls (A/B = enter, X/Y = esc with ESCDELAY=10) and added exit confirmation (--defaultno --yesno) on the Main Menu.
==============================================================================
