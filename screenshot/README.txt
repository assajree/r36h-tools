==============================================================================
Screenshot Suite & Hotkey Daemon for R36H (playOS / ArkOS / ARM64)
==============================================================================

ชุดเครื่องมือจับภาพหน้าจอ (Screen Capture) ความเร็วสูง ออกแบบเฉพาะสำหรับ
เครื่องเล่นเกมพกพา R36H (Rockchip RK3326) บนระบบปฏิบัติการ playOS / ArkOS

คุณสมบัติเด่น (Features):
------------------------------------------------------------------------------
1. คีย์ลัดระดับระบบ (Global Hotkey: Volume Up + Volume Down):
   - ทำงานเป็น Background Daemon ผ่าน systemd service (screenshot-daemon.service)
   - กด [Volume Up + Volume Down] พร้อมกันเพื่อจับภาพหน้าจอได้ตลอดเวลา
   - ถ่ายภาพเพียง 1 รูปต่อการกด 1 ครั้ง (ต้องปล่อยปุ่มอย่างน้อยหนึ่งปุ่มก่อนกดซ้ำ)
   - ใช้งานได้ทั้งในหน้าเมนู playfe, EmulationStation, หน้าจอ TUI (/dev/tty1) และขณะเล่นเกม

2. ตัวจับภาพ DRM/KMS ความเร็วสูง (drm_snap):
   - รอ VBlank แล้ว memcpy เฟรมลง RAM ทันที (~9.8 ms, รวมบันทึก PNG ~58 ms)
   - แก้ปัญหาภาพขาด (Tearing) ขณะเลื่อนเมนูหรือเล่นเกม 60 FPS
   - รองรับทั้ง playfe, เกม และ ncurses TUI โดยไม่พึ่ง ffmpeg หรือ fbdev

3. เอฟเฟกต์ชัตเตอร์กล้อง (Camera Flash Effect) & Cooldown:
   - กะพริบแสงหน้าจอชั่วขณะ (~80 ms) หลังเซฟภาพสำเร็จ
   - มี Cooldown 1.2 วินาที ป้องกันการกดลั่นซ้ำ
   - บันทึกไฟล์ที่ /roms/00_screenshots/screenshot_YYYYMMDD_HHMMSS.png (สิทธิ์ ark:ark)

4. All-in-One TUI Manager (Screenshot_Setup.sh):
   - จัดการติดตั้ง, เริ่ม/หยุด/รีสตาร์ต Daemon, ดูสถานะ/ภาพล่าสุด และถอนการติดตั้ง
     ได้จากหน้าเมนูบนตัวเครื่องโดยตรงผ่าน ncurses dialog + gptokeyb

5. คำสั่ง CLI สำหรับ SSH และ Terminal:
   - สั่งแคปภาพจาก SSH/Terminal ด้วยคำสั่ง 'screenshot' หรือ 'screenshot 3'
   - ไม่พิมพ์ข้อความลง /dev/tty1 จึงไม่รบกวนหน้าจอ TUI หรือเกมที่กำลังเปิดอยู่


โครงสร้างไฟล์ (Archetype 2 - Flat Side-by-Side):
------------------------------------------------------------------------------
screenshot/
├── Screenshot_Setup.sh              <-- All-in-One TUI Manager (เมนูหลัก)
├── README.txt                       <-- เอกสารคู่มือการใช้งานฉบับนี้
├── images/
│   └── Screenshot_Setup-thumb.png   <-- Cover art 512x512
└── screenshot/                      <-- โฟลเดอร์ข้อมูลภายในแบบแบน (Zero .sh)
    ├── drm_snap                     <-- ARM64 binary จับภาพผ่าน DRM/KMS (VBlank)
    ├── drm_snap.c                   <-- ซอร์สโค้ดภาษา C ของ drm_snap
    ├── screenshot-cli               <-- สคริปต์คำสั่ง CLI (/usr/local/bin/screenshot)
    ├── screenshot_daemon.py         <-- Python Daemon ตรวจจับ Volume Up + Volume Down
    ├── screenshot-daemon.service    <-- Systemd service unit template
    └── images/
        └── Screenshot_Setup-thumb.png


วิธีติดตั้งและใช้งาน:
------------------------------------------------------------------------------
1. คัดลอก Screenshot_Setup.sh, images/ และโฟลเดอร์ screenshot/ ไปไว้ที่
   /roms/tools/ (หรือ /roms/ports/) แบบ side-by-side
2. เปิด Screenshot_Setup.sh จากเมนูบนเครื่อง (หรือรันผ่าน SSH ด้วย sudo bash)
   แล้วเลือก "Install Screenshot (Daemon + CLI)"
3. กด [Volume Up + Volume Down] พร้อมกันเมื่อต้องการจับภาพหน้าจอ
   หรือสั่งผ่าน SSH: sudo screenshot
