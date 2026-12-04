# pixel-auto-clicker

สคริปต์ AutoHotkey v2 สำหรับ Windows ที่เฝ้าดูสีของจุดบนหน้าจอได้หลายจุด (สูงสุด 30 จุด) เมื่อสีของจุดไหนเปลี่ยนเกินค่า Tolerance จะคลิกที่จุดนั้นให้อัตโนมัติ

## วิธีใช้

1. ติดตั้ง [AutoHotkey v2](https://www.autohotkey.com/)
2. รัน `PixelAutoClicker.ahk`
3. กด Pick ในแต่ละแถวแล้วคลิกเลือกจุดบนจอ (หรือกด F5) เพื่อจำสี baseline
4. กด F6 เพื่อเริ่ม/หยุดเฝ้าดู

| Key | Action |
|-----|--------|
| F6  | Start / Stop |
| F5  | จับตำแหน่งระหว่าง Pick mode |
| Esc | ยกเลิก Pick mode |

ค่าที่ตั้งไว้จะ Save ลง `PixelAutoClicker.ini` ข้างสคริปต์ และโหลดกลับอัตโนมัติตอนเปิด

## Tests

```powershell
powershell -File tests\run_tests.ps1
```

ส่วนที่ทดสอบอัตโนมัติไม่ได้ (GUI/คลิกจอ) อยู่ใน `tests\MANUAL_CHECKLIST.md`
