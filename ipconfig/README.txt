================================================================================
IPConfig Manager v1.0 - Wi-Fi Fixed / Dynamic IP Manager for R36H (playOS / ArkOS)
================================================================================

เครื่องมือ TUI แบบไฟล์เดียวจบ (Single-File Archetype 3) สำหรับสลับการตั้งค่า IP
ของ Wi-Fi ที่กำลังเชื่อมต่ออยู่ปัจจุบันระหว่าง Fixed IP (Static) และ Dynamic IP (DHCP)
ผ่าน NetworkManager (nmcli) โดยควบคุมด้วยจอย R36H ได้เต็มรูปแบบไม่ต้องต่อคีย์บอร์ด

คุณสมบัติหลัก:
1. แสดงสถานะเครือข่ายปัจจุบันแบบเรียลไทม์ (SSID, Mode, IP/Prefix, Gateway, DNS, MAC)
2. ปุ่มลัด Fixed IP (<subnet>.47 เช่น 192.168.1.47) และปุ่มล็อก IP ปัจจุบันเป็น Static
3. หน้า Custom Fixed IP Picker ปรับเลข IPv4 ทีละหลักด้วย D-Pad / L1 / R1
4. ตรวจสอบ IP ชนอัตโนมัติ (ping + ARP / ip neigh) ก่อนสลับ พร้อมหน้าเตือนยืนยันหากพบเครื่องอื่นใช้งานอยู่
5. ดึง Gateway/Subnet ปัจจุบันอัตโนมัติ และตั้ง DNS เป็น Gateway, 1.1.1.1, 8.8.8.8
6. ปุ่มสลับกลับ Dynamic IP (DHCP) ในคลิกเดียว
7. รองรับการทำงานทั้งจากเมนู PORTS/TOOLS บนหน้าจอเครื่อง (/dev/tty1 + gptokeyb) และผ่าน SSH

การติดตั้ง (Deploy ลง R36H):
  คัดลอกไฟล์ไปวางใน /roms/ports/ (หรือ /roms/tools/):
    - IPConfig.sh                -> /roms/ports/IPConfig.sh (chmod 755)
    - images/IPConfig-thumb.png  -> /roms/ports/images/IPConfig-thumb.png

การควบคุมบนจอย R36H:
  - D-Pad Up / Down    : เลือกเมนู / เปลี่ยนตัวเลข 0-9 ในหลักที่เลือก (หน้า Custom Picker, Auto-Clamp 0-255)
  - D-Pad Left / Right : สลับปุ่ม Select/Exit / เลื่อนหลักตัวเลขทีละหลัก 1-12 (เริ่มที่หลักหน่วยของชุดสุดท้าย)
  - L1 / R1            : กระโดดข้ามไปชุดตัวเลข (Octet) ก่อนหน้า / ถัดไป (ในหน้า Custom Picker)
  - A / Start / Enter  : ยืนยัน (ปรับตามค่า swap_ab ของ playfe/ES อัตโนมัติ)
  - B / Select / ESC   : ยกเลิก / ออกจากโปรแกรม
