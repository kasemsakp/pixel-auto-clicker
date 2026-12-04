# Manual Test Checklist — PixelAutoClicker

ส่วน GUI + การคลิกจอจริง auto-test ไม่ได้ (ต้องขยับเมาส์/อ่าน pixel จริง)
ไล่เช็คด้วยมือตามนี้ก่อน release. Logic ล้วน (delta/trigger/array) ครอบคลุมโดย `run_tests.ahk` แล้ว

## Pick & baseline
- [ ] กด 📍 Pick row ใด ๆ → GUI ซ่อน, ขึ้น tooltip
- [ ] คลิกบนจุดเป้าหมาย → GUI กลับมา, X/Y/Color ของ row นั้นถูกเซ็ต, checkbox ติ๊กอัตโนมัติ
- [ ] กด Esc ระหว่าง pick → ยกเลิกได้ ไม่เซ็ตค่า

## Go to point (🎯 Go)
- [ ] row ที่ Pick แล้ว → กด 🎯 Go → เมาส์เลื่อนไปที่ (X, Y) ของ row นั้นพอดี, status แสดงพิกัด, ไม่มีการคลิก
- [ ] แก้ X/Y ในช่องด้วยมือแล้วกด 🎯 Go → เมาส์ไปที่พิกัดใหม่
- [ ] row ที่ยังไม่ Pick (X=Y=0) → กด 🎯 Go → status ขึ้น "Row N has no point picked yet", เมาส์ไม่ขยับ
- [ ] กด 🎯 Go ขณะ monitoring อยู่ → เมาส์เลื่อนได้ ไม่ crash และ monitoring ยังทำงานต่อ
- [ ] หลัง Add/Delete row → 🎯 Go ของแต่ละ row ยังชี้ไปที่ row ของตัวเอง (index ไม่เพี้ยน)

## Monitoring (START/STOP)
- [ ] Pick จุดที่สีจะเปลี่ยน → START → พอสีเปลี่ยนเกิน Tolerance มันคลิกที่จุดนั้น
- [ ] ปุ่มที่เด้ง**ค้างรออยู่ก่อน**กด START → ถูกคลิกในรอบแรก (baseline จาก Pick ไม่ถูกทับ)
- [ ] ปุ่มหายระหว่างต่อคิวคลิก (หลาย row) → row นั้นถูกข้าม ไม่คลิกหลง
- [ ] row ที่ enable แต่ยังไม่ Pick (X=Y=0) → ขึ้น ⚠️ ตอน START, ไม่ poll/คลิกมุมจอ
- [ ] F6 = toggle START/STOP ได้เหมือนกดปุ่ม
- [ ] Repeat: row เดิมไม่ถูกคลิกรัวเกิน `Repeat` ms; สีกลับ baseline แล้วพร้อมคลิกใหม่ทันที

## Dynamic rows
- [ ] ➕ Add row → เพิ่มแถวท้าย, หน้าต่างสูงขึ้น, ป้าย Rows อัปเดต
- [ ] 🗑 บนแถวกลาง → แถวนั้นหาย, แถวล่างเลื่อนขึ้นมาแทน, ค่าตรงกัน
- [ ] เพิ่มจนชน MAX (30) → กด ➕ แล้วไม่เกิน
- [ ] ลบจนเหลือ 1 แถว → 🗑 จะ reset ค่าแทนการลบ (ลบไม่ได้)
- [ ] Add/Delete ขณะ monitoring อยู่ → rebuild แล้วยัง monitor ต่อ (ปุ่มยัง STOP, timer ทำงาน)
- [ ] หน้าต่างไม่กระโดดตำแหน่งหลัง rebuild

## Save / Load
- [ ] 💾 Save → เขียน `.ini` (เปิดดู `RowCount` + section ครบตามจำนวนแถว)
- [ ] ลดจำนวนแถวแล้ว Save → section แถวที่เกินถูกลบออกจาก `.ini`
- [ ] ปิดโปรแกรมแล้วเปิดใหม่ → auto-load คืนค่าทุกแถว + จำนวนแถวถูกต้อง
- [ ] 📂 Load ด้วยตัวเอง → rebuild ให้ตรง RowCount แล้วเติมค่าครบ
