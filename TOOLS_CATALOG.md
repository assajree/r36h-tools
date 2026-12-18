# TOOLS_CATALOG.md - Master Tool Catalog & Workspace Blueprint

สารบัญเครื่องมือ โครงสร้างไฟล์ และสถานะการทำงานของชุด Utility Tools ทั้งหมดสำหรับ **R36H** (`playOS 4.0`)

---

## 1. ตารางสรุปภาพรวมเครื่องมือ (Quick Reference Table)

| ไดเรกทอรี | Archetype | รายการเมนูใน `/roms/tools/` | หน้าที่หลัก & คำอธิบายสั้น |
| :--- | :--- | :--- | :--- |
| [`mercusys_wifi/`](mercusys_wifi/) | Archetype 4 (Driver) | *(ซ่อนใน gamelist.xml)* | ติดตั้งไดรเวอร์ RTL8188EU (`8188eu.ko`) สำหรับ USB Wi-Fi ดองเกิล Mercusys MW150US |
| [`WebFileManager/`](WebFileManager/) | Archetype 1 (Service) | `WebFileManager.sh` | เว็บเบราว์เซอร์จัดการไฟล์แบบไร้สาย (Filebrowser พอร์ต 80) รวม Start/Stop/Auto-Start ใน TUI เดียว |
| [`remote_services/`](remote_services/) | Archetype 3 (One-Shot) | `Remote_Services.sh` | All-in-One TUI เปิด/ปิด Auto-Start และ Start/Stop ทันทีสำหรับ Samba (`smbd`+`nmbd`), FileBrowser และ SSH (`sshd`) |
| [`web_terminal/`](web_terminal/) | Archetype 1 (Service) | `Start_Web_Terminal.sh`<br>`Stop_Web_Terminal.sh` | เว็บเทอร์มินัลไร้สาย (ttyd พอร์ต 7681) สิทธิ์ Root Shell ควบคุมเครื่องผ่านเบราว์เซอร์ |
| [`check_usb/`](check_usb/) | Archetype 3 (One-Shot) | `check_usb.sh` | ตรวจสอบอุปกรณ์ USB OTG, ชิปเซ็ตที่เชื่อมต่อ, และไดรเวอร์เคอร์เนลที่โหลดอยู่ |
| [`speedtest/`](speedtest/) | Archetype 3 (One-Shot) | `Speedtest.sh` | วัดความเร็วอินเทอร์เน็ต (Ping / Download / Upload) แสดงผลสองภาษาบนหน้าจอเครื่อง |
| [`screenshot/`](screenshot/) | Archetype 2 & 3 | `Screenshot.sh` | จับภาพหน้าจอ Framebuffer (`/dev/fb0`) + Background Daemon ฟังปุ่ม SELECT+Y |
| [`quick_tools/`](quick_tools/) | Archetype 4 (Mount) | *(ซ่อนใน gamelist.xml)* | สร้างทางลัด `/roms/00_tools` แบบ Bind Mount เพื่อให้เข้าถึง Tools ได้จากหน้าแรก |
| [`tools_menu/`](tools_menu/) | Archetype 3 (One-Shot) | `Tools_Menu.sh` *(ใน `/roms/ports/`)* | All-in-One TUI เปิด/ปิดแท็บหมวดหมู่ `TOOLS` (`/roms/tools/`) ใน `es_systems.cfg` บน playOS 4.0 พร้อมตัวเลือก Reboot |
| [`set_led/`](set_led/) | Archetype 3 (One-Shot) | `Set_LED.sh` | All-in-One TUI สลับสีไฟสถานะ LED (Green/Blue Default <-> Red Night Mode) จำค่าข้ามการรีบูต + อัปเดต `batt_led.service` |
| [`ipconfig/`](ipconfig/) | Archetype 3 (One-Shot) | `IPConfig.sh` | All-in-One Zero-Flicker Curses TUI สลับ Fixed (Static) / Dynamic (DHCP) IP สำหรับ Wi-Fi ปัจจุบัน พร้อม D-Pad IP Picker และเช็ค IP ชนอัตโนมัติ |
| [`nfsu2_thai/`](file:///d:/me/nfsu2-r36s/tools/nfsu2_thai/) | Archetype 3 (One-Shot) | `NFSU2_Thai.sh` | All-in-One Smart TUI จัดการภาษาไทย NFSU2, สลับภาษาไทย/อังกฤษ, เปิด/ปิด Fast Boot, และถอนการติดตั้ง |
| [`nfsu2_reset_controls/`](file:///d:/me/nfsu2-r36s/tools/nfsu2_reset_controls/) | Archetype 3 (One-Shot) | `NFSU2_Reset_Controls.sh` | All-in-One TUI ซ่อมแซมและรีเซ็ตค่าปุ่มเกม NFSU2 กลับค่าเริ่มต้นโรงงาน พร้อมระบบสำรองและกู้คืนเซฟ |
| [`screen_off/`](screen_off/) | Archetype 2 & 3 | `Screen_Off.sh`<br>`Screen_Off_Setup.sh` | สั่งดับไฟหน้าจอ (Backlight) ทันทีแบบเงียบสนิท + เมนูจัดการตั้งค่า All-in-One TUI (Screen_Off_Setup.sh) บน playfe / Tools menu |
| [`power_button/`](power_button/) | Archetype 2 (Daemon) | `Power_Button_Setup.sh` | All-in-One TUI Manager ดักฟังปุ่ม Power (ตั้งเวลา Hold 1-3s, Countdown 3-10s, Short Press Action, รับยกเลิกเฉพาะ A/B/X/Y) |
| [`wifi_fix/`](wifi_fix/) | Archetype 3 (One-Shot) | `WiFi_Fix.sh` | One-Shot ตั้งค่า Wi-Fi Stability หลังลง playOS (`8821cu`/`8188eu` no-powersave, `wifi_monitor.sh` ไม่ auto-kill) + Diagnostics (`--auto`/`--status`/`--restore`) |
| [`setup_ui/`](setup_ui/) | Engine / Shared | `Demo_Setup.sh`<br>`Demo_Dialog_TUI.sh` | ไลบรารีกลาง C/SDL2 KMSDRM UI Setup Wizard และ `fb0_mirror` สำหรับแสดง TUI จริง |
| [`rtl/`](rtl/) | Assets / Firmware | — | คลังไฟล์ Microcode เฟิร์มแวร์ Realtek RTL8xxx จาก dArkOS |
| [`XNL RTL8188FTV/`](XNL%20RTL8188FTV/) | Reference | — | ซอร์สโค้ดและไฟล์อ้างอิงไดรเวอร์ RTL8188FU จากผู้ผลิต |

---

## 2. แผนผังโครงสร้างไฟล์อย่างละเอียด (Complete Workspace Tree)

```text
d:\me\r36h\tools\
├── AGENTS.md                         <-- Master workspace rules & specifications
├── .agents/skills/r36h-tool-archetypes/SKILL.md                     <-- Standardized tool archetypes & layout rules
├── TOOLS_CATALOG.md                  <-- This file (Master catalog & directory blueprint)
├── .agents/skills/playfe-integration/SKILL.md              <-- playOS 4.0 Frontend (playfe) menu & cover art guide
├── .agents/skills/r36h-tui-fb0-mirror/SKILL.md              <-- Genuine Linux ncurses TUI (dialog + fb0_mirror) guide
├── LED_HARDWARE_GUIDE.md             <-- R36H Power/Status LED hardware architecture & sysfs guide
├── WIFI_HARDWARE_GUIDE.md            <-- Realtek USB Wi-Fi (RTL8188EU) architecture & quirks guide
├── mercusys_wifi/                    <-- Wi-Fi Driver & Persistence Tool
│   ├── Install_Mercusys_WiFi.sh     <-- All-in-one standalone installer
│   ├── Uninstall_Mercusys_WiFi.sh   <-- Clean uninstaller script
│   ├── README.txt                    <-- User guide
│   ├── driver/                       <-- Kernel module & firmware binary subfolder
│   │   ├── 8188eu.ko                 <-- Compiled 4.4.189 kernel module
│   │   └── rtl8188eufw.bin           <-- Realtek firmware microcode
│   └── tools/                        <-- Diagnostics & helper scripts subfolder
│       ├── Repair_Mercusys_WiFi.sh  <-- Diagnostic & repair tool
│       ├── Check_WiFi_Signal.sh     <-- Wi-Fi signal & status monitor
│       └── *.sh                      <-- Individual helper scripts
├── WebFileManager/                   <-- Wireless Web File Browser (PortMaster Standard)
│   ├── WebFileManager.sh            <-- All-in-One TUI Manager launcher (Ports entrypoint)
│   ├── README.txt                   <-- User guide & instructions
│   ├── images/                      <-- Pre-packaged cover art folder
│   │   └── WebFileManager-thumb.png <-- 512x512 cover art for Ports/Tools menu
│   └── webfilemanager/              <-- Internal data subfolder (PortMaster flat hierarchy)
│       ├── filebrowser              <-- ARM64 standalone binary
│       ├── filebrowser.service      <-- Systemd service template
│       ├── status.conf              <-- Persistent state config
│       └── images/
│           └── WebFileManager-thumb.png
├── web_terminal/                     <-- Wireless Web Terminal (ttyd)
│   ├── Install_Web_Terminal.sh      <-- Setup script
│   ├── Uninstall_Web_Terminal.sh    <-- Clean uninstaller script
│   ├── README.txt                    <-- User guide
│   └── app/                          <-- Internal application subfolder
│       ├── ttyd                      <-- ARM64 standalone binary
│       ├── Start_Web_Terminal.sh     <-- Launcher with on-screen IP display
│       └── Stop_Web_Terminal.sh      <-- Teardown script to reclaim RAM for games
├── check_usb/                        <-- USB Hardware Diagnostics
│   ├── check_usb.sh                 <-- lsusb & loaded module inspector
│   └── check_usb_wait_power.sh      <-- Power / OTG diagnostic script
├── speedtest/                        <-- Network Benchmark Utility (Ping/DL/UL)
│   ├── speedtest.py                 <-- Bundled & patched speedtest CLI module
│   ├── speedtest_runner.py          <-- Python UI runner & Thai display formatter
│   ├── speedtest.sh                 <-- Dual-output launcher for EmulationStation & CLI
│   ├── Install_Speedtest.sh         <-- Standalone installer for /roms/tools/ & PATH
│   └── README.txt                   <-- User guide & instructions
├── screenshot/                       <-- Framebuffer Screen Capture Utility & Hotkey Daemon
│   ├── Install_Screenshot.sh        <-- Standalone installer (CLI & Systemd Daemon)
│   ├── Status_Screenshot.sh         <-- Status inspector & realtime Button Tester
│   ├── Uninstall_Screenshot.sh      <-- Clean uninstaller (removes daemon & CLI)
│   ├── README.txt                   <-- User guide & instructions
│   ├── app/                         <-- Internal application subfolder
│   │   └── screenshot.sh            <-- CLI capture script (fbdev /dev/fb0)
│   └── daemon/                      <-- Internal daemon subfolder
│       ├── screenshot_daemon.py     <-- Python SELECT+Y listener with shutter flash
│       └── screenshot-daemon.service <-- Systemd background service unit
├── quick_tools/                      <-- Top-level Shortcut Utility (00_tools)
│   ├── Install_Quick_Tools.sh       <-- Standalone installer for /roms/00_tools bind mount
│   ├── Uninstall_Quick_Tools.sh     <-- Clean uninstaller for /roms/00_tools
│   └── README.txt                   <-- User guide & instructions
├── tools_menu/                       <-- playOS 4.0 TOOLS Menu Manager TUI
│   ├── Tools_Menu.sh                 <-- All-in-One TUI to Enable/Disable <name>tools</name> in es_systems.cfg
│   └── images/
│       └── Tools_Menu-thumb.png      <-- playOS Tools Menu Cover Art
├── set_led/                          <-- Power LED Color Switcher TUI (Green/Blue <-> Red)
│   ├── Set_LED.sh                    <-- Single-File All-in-One TUI (Native dialog + gptokeyb)
│   ├── README.txt                    <-- User guide & instructions
│   └── images/
│       └── Set_LED-thumb.png         <-- 512x512 Minimalist (#121212) Red LED Cover Art
├── ipconfig/                         <-- Wi-Fi Fixed / Dynamic IP Manager TUI (nmcli)
│   ├── IPConfig.sh                   <-- Single-File Zero-Flicker Curses TUI (Preset .47, Lock, D-Pad Picker, DHCP, Conflict Check)
│   ├── README.txt                    <-- User guide & instructions
│   └── images/
│       └── IPConfig-thumb.png        <-- 512x512 Minimalist (#121212) Wi-Fi IP Cover Art
├── nfsu2_thai/                       <-- NFSU2 Thai Manager (PortMaster Flat)
│   ├── NFSU2_Thai.sh                <-- Master Smart TUI Manager (Install, Language, Fast Boot, Uninstall)
│   ├── README.txt                   <-- User guide & instructions
│   ├── images/
│   │   └── NFSU2_Thai-thumb.png     <-- 512x512 Minimalist (#121212) Cover Art
│   └── nfsu2thai/                   <-- Flat lowercase data subfolder (Auto-Hidden by stem-match)
│       ├── README.txt
│       ├── gamedata/                <-- Thai localization game assets
│       │   ├── SPEED2.EXE           <-- Pre-patched Thai executable (4.78 MB)
│       │   └── LANGUAGES/           <-- Thailand.bin & LanguageTextures.bin
│       └── images/
│           └── NFSU2_Thai-thumb.png
├── nfsu2_reset_controls/            <-- NFSU2 Save Controls Reset Tool (PortMaster Flat)
│   ├── NFSU2_Reset_Controls.sh      <-- Master Save Controls Reset & Backup/Restore TUI
│   ├── README.txt                   <-- User guide & instructions
│   ├── images/
│   │   └── NFSU2_Reset_Controls-thumb.png <-- 512x512 Minimalist (#121212) Cover Art
│   └── nfsu2resetcontrols/          <-- Flat lowercase data subfolder (Auto-Hidden by stem-match)
│       ├── README.txt
│       └── images/
│           └── NFSU2_Reset_Controls-thumb.png
├── screen_off/                       <-- Screen Preserver / Backlight Shutoff Utility Suite
│   ├── Screen_Off_Setup.sh          <-- Top-level launcher (All-in-one TUI manager)
│   ├── README.txt                   <-- User guide & instructions
│   ├── images/                      <-- Pre-packaged cover arts for Ports/Tools
│   │   ├── Screen_Off-thumb.png     <-- Cover art thumbnail for Screen_Off.sh
│   │   └── Screen_Off_Setup-thumb.png <-- Cover art thumbnail for Screen_Off_Setup.sh
│   └── screen_off/                  <-- Internal data subfolder (side-by-side layout)
│       ├── app/                     <-- Application launchers, cover arts & status config
│       │   ├── Screen_Off.sh        <-- Silent instant screen blackout & smart wake launcher
│       │   ├── Screen_Off-thumb.png
│       │   ├── Screen_Off_Setup-thumb.png
│       │   └── status.conf          <-- Persistent status configuration
│       └── daemon/                  <-- Auto screen off background daemon
│           ├── auto_screen_off_daemon.py <-- Python idle listener (configurable timeout in minutes)
│           └── auto-screen-off.service  <-- Systemd background service unit
├── power_button/                     <-- Power Button Hold-to-Shutdown Suite (Archetype 2)
│   ├── Power_Button_Setup.sh         <-- All-in-One TUI Manager (Install, Config, Uninstall)
│   ├── README.txt                    <-- User guide & instructions
│   ├── images/                       <-- Cover arts for Ports / Tools frontend
│   │   └── Power_Button_Setup-thumb.png
│   └── power_button/                 <-- Internal data subfolder (side-by-side)
│       ├── Power_Button_Setup.sh     <-- Launcher mirror
│       ├── app/                      <-- Runtime status config & cover arts
│       │   ├── Power_Button_Setup-thumb.png
│       │   └── status.conf           <-- Persistent settings config
│       └── daemon/                   <-- Background system daemon
│           ├── countdown_ui          <-- Standalone ARM64 Countdown Overlay (cancellable via A/B/X/Y)
│           ├── power_button_daemon.py<-- Dynamic config PMIC event listener
│           └── power-button-daemon.service <-- Systemd background service unit
├── setup_ui/                         <-- Universal Setup UI & Framebuffer Mirror Engine (SDL2 KMSDRM)
│   ├── setup_ui.c                   <-- Direct SDL2 KMSDRM Universal Setup UI source
│   ├── fb0_mirror.c                 <-- /dev/fb0 (/dev/tty1) to KMSDRM mirror & TIOCSTI input bridge
│   ├── countdown_ui.c               <-- Direct SDL2 KMSDRM Countdown Overlay source
│   ├── setup_ui                     <-- Pre-compiled ARM64 Setup UI binary for any tool
│   ├── fb0_mirror                   <-- Pre-compiled ARM64 /dev/fb0 mirror binary for real dialog TUIs
│   ├── Demo_Setup.sh                <-- Template launcher script for setup_ui (inline config)
│   ├── Demo_Dialog_TUI.sh           <-- Template launcher script for real Linux dialog + fb0_mirror
│   └── README.txt                   <-- Integration & customization manual
├── rtl/                              <-- Realtek firmware repository (dArkOS origin)
└── XNL RTL8188FTV/                   <-- Reference RTL8188FU driver archive
```
