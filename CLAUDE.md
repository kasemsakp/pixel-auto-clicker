# PixelAutoClicker

เครื่องมือ Windows automation สำหรับตรวจจับการเปลี่ยนแปลงสีของ pixel บนหน้าจอ แล้วคลิกโดยอัตโนมัติ

## Stack

- **Language**: AutoHotkey v2.0 (ต้องติดตั้ง AHK v2 ก่อน — ไม่ใช่ v1)
- **Platform**: Windows เท่านั้น
- **No build step**: รันตรงจาก `.ahk` script
- **No external libs**: ใช้ built-in AHK ล้วน

## Files

```
PixelAutoClicker.ahk      ← main: GUI + monitoring loop + save/load (~560 บรรทัด; หน้าต่างกว้าง 500)
PixelLogic.ahk            ← logic ที่ทดสอบได้ (#Include โดย main + tests) — ไม่แตะ GUI/จอ
PixelAutoClicker.ini      ← config / calibration ที่ user save ไว้ (auto-generated)
tests\run_tests.ahk       ← unit tests pure logic (assert harness, ไม่พึ่ง framework)
tests\gui_rebuild_test.ahk← regression: rebuild GUI จาก handler ต้องไม่ crash
tests\run_tests.ps1       ← runner: รันทั้งสองไฟล์ แล้วคืน exit code
tests\MANUAL_CHECKLIST.md ← เช็คลิสต์ส่วน GUI/คลิกจอ (auto-test ไม่ได้)
```

## วิธีรัน

```
autohotkey PixelAutoClicker.ahk
```

หรือ double-click ที่ไฟล์ `.ahk` ใน Explorer (ต้องมี AHK v2 associate ไว้)

## Hotkeys

| Key | Action |
|-----|--------|
| **F6** | Toggle Start / Stop monitoring |
| **F5** | Capture coordinate ขณะอยู่ใน pick mode |
| **Esc** | ยกเลิก pick mode |
| **Left-click** | เลือก pixel target ขณะอยู่ใน pick mode |

## Architecture

### State globals (บรรทัดหลัก)

| Variable | Role |
|----------|------|
| `isRunning` | monitoring on/off |
| `isPicking` | กำลัง pick coordinate อยู่ |
| `checkBusy` | re-entry guard กัน overlapping timer callback |
| `rowCount` | จำนวนแถวปัจจุบัน (dynamic, `MIN_ROWS`=1 … `MAX_ROWS`=30) — ทุก loop ใช้ค่านี้ ไม่ใช่ literal 10 |
| `rowBaseline[]` | baseline color แต่ละ row (integer RGB) — ตั้งตอน **Pick/Load** เท่านั้น ไม่ทับตอน START |
| `rowLastClick[]` | timestamp คลิกล่าสุด (0 = พร้อมคลิก) — ใช้ทำ Repeat cooldown |
| `gWinX/gWinY` | จำตำแหน่งหน้าต่างไว้ก่อน rebuild เพื่อ show ที่เดิม |

### Timer loop

- `SetTimer CheckPixel, Poll` — polling เดียว, ไม่มี multi-thread
- `checkBusy` flag ป้องกัน callback ซ้อนกัน
- `CoordMode "Pixel", "Screen"` — coordinate เป็น absolute screen เสมอ

### Color delta algorithm

```
delta = max(|ΔR|, |ΔG|, |ΔB|) / 2.55   → range 0–100
trigger when delta > Tolerance
```

### Config (`.ini`)

```ini
[Settings]
Tolerance=20   ; 0–100, color diff threshold
Poll=100       ; ms ระหว่าง color check แต่ละรอบ
Delay=100      ; ms ระหว่าง row clicks (sequential)
Repeat=500     ; ms cooldown ก่อนคลิก row เดิมซ้ำ
RowCount=10    ; จำนวนแถว (โหลดแล้ว rebuild GUI ให้ตรง); ถ้าไม่มี key นี้ (ini เก่า) → นับ [RowN] section เอง

[Row1]
On=1           ; 1=enabled
X=237
Y=1154
Color=#003250F ; hex display เท่านั้น
Baseline=...   ; integer RGB ใช้ compare จริง
```

Row sections มี `[Row1]` ถึง `[Row{RowCount}]` — Save จะลบ section แถวที่เกินทิ้ง (ถ้าเคยมีมากกว่า)

## การทำงานตอน monitoring (รายละเอียด — เคยเข้าใจผิดบ่อย)

### ลำดับ detect → click
`CheckPixel()` ทำงานทุก `Poll` ms แบ่งเป็น 2 phase:
- **Phase 1 — scan:** วน `Loop rowCount` ทีละ row → อ่านสี → เทียบ baseline → row ไหน `delta > tol` เก็บลง `triggered[]` (**ยังไม่คลิก**)
- **Phase 2 — click:** scan ครบทุก row ก่อน แล้วค่อยวน `triggered[]` คลิกตามลำดับ row น้อย→มาก มี `Delay` คั่นแต่ละครั้ง

→ สรุป: **detect พร้อมกันทุกจุด** (ใน loop เดียว เร็วระดับ <1ms) แต่ **คลิกต่อคิว** — row ท้าย ๆ รอนานกว่า (row สุดท้าย ≈ (rowCount−1)×`Delay`)

### Re-check ก่อนคลิก
ก่อนคลิกแต่ละ row ใน phase 2 จะ **อ่านสีซ้ำอีกครั้ง** เทียบ baseline:
- ปุ่มยังอยู่ (delta > tol) → คลิก + set `rowLastClick = now`
- ปุ่มหายไปแล้วระหว่างต่อคิว (delta ≤ tol) → **ข้าม ไม่คลิก** + reset `rowLastClick = 0` (พร้อม trigger รอบหน้า)

กันคลิกหลงตำแหน่งเมื่อปุ่มหายระหว่างรอคิว — สำคัญกับ row ท้าย ๆ ที่รอนาน

### baseline ถูกตั้งตอน setup ไม่ใช่ตอน START ← สำคัญ
- baseline มาจาก **Pick** (ตอนคลิกเลือกจุด) หรือ **Load** (จาก `.ini`) เท่านั้น
- กด **START** จะ **ไม่อ่านสีใหม่ทับ baseline** — แค่ reset `rowLastClick` + ติด 🟢 แล้วเริ่ม poll
- ผล: ถ้ามีปุ่มเด้งค้างรออยู่ **ก่อน**กด START → delta เทียบ baseline เดิมพุ่งทันที → **คลิกได้ในรอบ scan แรก** (พฤติกรรมที่ตั้งใจ)
- ⚠️ ประวัติ: เวอร์ชันเก่าเคยอ่านสีทับ baseline ตอน START ทำให้ปุ่มที่เด้งค้างถูกจำเป็น baseline → ไม่คลิก (แก้แล้ว — **ห้าม revert กลับไปอ่านสีใน `ToggleRunning`**)

### Guard row ที่ยังไม่ได้ Pick
- row ที่ enable แต่ `X=0 && Y=0` (default ตอนยังไม่ Pick) ถูก **ข้าม** ทั้งใน scan — ไม่ poll ไม่คลิก
- ตอนกด START row แบบนี้ขึ้น **⚠️** แทน 🟢
- กันคลิกหลงมุมจอ (0,0) — ข้อแลก: ถ้าจุดจริงอยู่ที่ (0,0) พอดีจะโดนข้ามด้วย (แทบไม่เกิดจริง)

### สถานะต่อ row (`gArm`)
- 🟢 armed (สีตรง baseline) · 🔴 triggered (สีเปลี่ยนเกิน tol) · ⚠️ enable แต่ยังไม่ Pick · ว่าง = ปิด
- Repeat: หลังคลิก row จะคลิกซ้ำได้เมื่อผ่าน `Repeat` ms; ถ้าสีกลับมา baseline ก่อนครบ → reset `rowLastClick=0` ทันที (พร้อมคลิกใหม่โดยไม่รอ cooldown)

### ปุ่ม 🗑 Delete (ต่อ row)
- **ลบ row นั้นทิ้งจริง** แล้วเลื่อนแถวล่างขึ้นมาแทน (`rowCount--`) — ผ่าน `DeleteRow(idx)`
- เหลือแถวเดียว (`rowCount = MIN_ROWS`) ลบไม่ได้ → reset ค่าในแถวแทน
- เปลี่ยนแค่บนหน้าจอ — **ต้องกด 💾 Save เอง** ถึงจะเขียน `.ini` (Save ลบ section แถวที่หายไปให้ด้วย)

### Dynamic rows — ➕ Add / 🗑 Delete (rebuild pattern)
AHK v2 ลบ control ทีละตัวไม่ได้ จึงใช้ **snapshot → destroy → rebuild → restore**:

`SetRowCount(n)` (ใช้โดย ➕ Add และ Load — เพิ่ม/ลดที่ท้าย):
1. clamp `n` เข้า `[MIN_ROWS, MAX_ROWS]` (1–30); ถ้า `n = rowCount` คืนเลย ไม่ทำอะไร
2. ถ้ากำลัง run → `SetTimer CheckPixel, 0` (pause)
3. **snapshot** ค่า On/X/Y/Color ของแถวเดิม (อยู่ใน control ที่กำลังจะถูก destroy)
4. ปรับขนาด `rowBaseline[]` / `rowLastClick[]` ที่ท้าย array (อยู่ใน memory — รอด rebuild)
5. จำตำแหน่งหน้าต่าง (`MyGui.GetPos`) → `MyGui.Destroy()` → `BuildGUI()`
6. **restore** ค่ากลับเข้า control ใหม่ (เฉพาะแถวที่ยังอยู่)
7. ถ้าเดิม run อยู่ → `ArmRows()` + เปลี่ยนปุ่มเป็น STOP + resume timer

`DeleteRow(idx)` (ใช้โดย 🗑 — ลบเฉพาะจุด): pattern เดียวกัน แต่ snapshot **ข้าม `idx`** ทั้ง control values *และ* `rowBaseline/rowLastClick` (assign array ใหม่ทับเลย) → แถวล่างเลื่อน index ขึ้นเองตอน restore

**กับดักสำคัญ:** หลัง rebuild ทุก control เป็น instance ใหม่ (ค่า default) → **ห้าม set ค่า control ก่อนเรียก `SetRowCount`** เพราะจะหาย. ดู `LoadConfig` ที่เรียง `SetRowCount` ก่อนแล้วค่อย set `gTol/gDelay/...` และ populate row

`BuildGUI()` ต้อง **reset `gOn/gX/gY/gClr/gArm := []` ที่ต้นฟังก์ชัน** ไม่งั้นรอบ rebuild จะ `Push` ทับ array เดิม → index ผิด

**🔴 กับดักร้ายแรง — ห้ามเรียก `MyGui.Destroy()` ตรง ๆ จาก event handler ของปุ่มบน GUI ตัวเดียวกัน**
พอ handler return กลับไปที่ message loop ของ Gui ที่เพิ่งถูก destroy → เข้าถึง memory ที่ free แล้ว → **crash "Invalid memory read/write"** (call stack: `Gui`). ดังนั้นปุ่มที่ทำให้ rebuild (➕ Add / 📂 Load / 🗑 Delete) ต้อง **defer** ออกไปรันนอก handler:
```ahk
.OnEvent("Click", (*) => SetTimer(AddRow, -1))          ; ✅ run หลัง handler return
.OnEvent("Click", (*) => SetTimer(DeleteRow.Bind(i), -1))
; .OnEvent("Click", AddRow)   ; ❌ AddRow→Destroy ใน handler → crash
```
(การเรียก `LoadConfig`/`SetRowCount` ตอน startup ที่ line ~58 ไม่ต้อง defer เพราะอยู่ใน auto-execute thread ไม่ใช่ event handler)

## Features

- Monitor หลายจุดพร้อมกัน — ปรับจำนวนแถวได้ 1–30 (default 10): ➕ Add เพิ่มท้าย, 🗑 ลบทีละแถว
- แต่ละ row มี enable toggle, XY input, baseline color preview, status indicator (🟢/🔴/⚠️), ปุ่ม 📍 Pick + ปุ่ม 🎯 Go + ปุ่ม 🗑 Delete
- ปุ่ม 🎯 Go (`GoToPoint(idx)`): เลื่อนเมาส์ไปที่ (X, Y) ของแถวนั้นเฉยๆ ไม่คลิก — ใช้ตรวจว่าจุดที่บันทึกไว้อยู่ตรงไหนของจอ; แถวที่ยังไม่ Pick (X=0 && Y=0) จะแจ้งใน status แล้วไม่ขยับเมาส์. ผูก handler ผ่าน closure `MakeGoFn(i)` และไม่ rebuild GUI จึงไม่ต้อง defer ด้วย `SetTimer`
- ช่อง **On** ต่อแถวคือ checkbox ที่มีข้อความ "On" กำกับในตัว (ไม่มีหัวคอลัมน์ On แยก) — toggle เปิด/ปิดจุดนั้น (ไม่ติ๊ก = ข้ามทั้ง scan และคลิก)
- ข้อความบนหน้าจอ (label / status / tooltip) เป็นภาษาอังกฤษทั้งหมด — ถ้าเพิ่มข้อความใหม่ให้ใช้อังกฤษ; ภาษาไทยอยู่แค่ในคอมเมนต์โค้ดกับเอกสารนี้
- Settings panel: Tolerance, Poll, Delay, Repeat
- Save/Load config ไป/จาก `.ini` (รวมจำนวนแถว)
- Auto-load config ตอนเปิดโปรแกรม (ถ้าไฟล์มีอยู่)
- Always-on-top GUI window

## Testing

Logic แยกอยู่ใน `PixelLogic.ahk` (`ColorDelta` · `SafeInt` · `ShouldTrigger` · `ArrayWithoutIndex` · `CountRowSections`) — ทั้ง main และ tests `#Include` ไฟล์เดียวกัน เทสต์จึง**ไม่ drift** จาก production. (`CountRowSections` อ่านไฟล์ ini จึงไม่ pure แต่ deterministic ตาม path — เทสต์ด้วย ini ชั่วคราวที่สร้างด้วย `IniWrite`)

```
powershell -File tests\run_tests.ps1
# หรือเรียกตรง:
"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /ErrorStdOut tests\run_tests.ahk
```
- ผล print ออก stdout, **exit code = จำนวน fail** (0 = ผ่าน) → ใช้ใน CI ได้
- `run_tests.ps1` รัน 2 ไฟล์: `run_tests.ahk` (unit, 28 เคส) + `gui_rebuild_test.ahk` (regression: rebuild-from-handler ต้องไม่ crash — เด้งหน้าต่างเล็ก ๆ แวบนึง)
- ครอบคลุม: color delta, parse ตัวเลข, trigger/cooldown decision, array-shift ตอนลบแถว, นับ row section, และ pattern defer-rebuild
- **GUI + คลิกจอจริง auto-test ไม่ได้** (ต้องขยับเมาส์/อ่าน pixel จริง) → ใช้ `tests\MANUAL_CHECKLIST.md`
- ถ้าจะสร้างไฟล์ `.ini` ทดสอบเอง อย่าใช้ `Set-Content -Encoding utf8` (ใส่ BOM → `IniRead` อ่าน section แรกไม่เจอ) ใช้ `[System.IO.File]::WriteAllText()` (ไม่มี BOM) แทน

อยากเพิ่ม logic ที่ test ได้ → เขียนเป็น pure function ใน `PixelLogic.ahk` (ห้ามแตะ GUI/จอ/global state) แล้วเพิ่ม assert ใน `run_tests.ahk`. **อย่า** validate `.ps1` runner ด้วยตัวอักษรไทย — Windows PowerShell 5.1 อ่าน `.ps1` ไม่มี BOM เป็น ANSI แล้ว parser พัง (runner จึง ASCII ล้วน)

## ข้อควรระวังเมื่อแก้โค้ด

1. **AHK v2 syntax เท่านั้น** — `%var%` style เป็น v1; v2 ใช้ `var` ตรง ๆ และ `%var%` ใน string ต่างกัน
2. **CoordMode ต้องตั้งก่อนใช้ `PixelGetColor` / `MouseClick`** — `CheckPixel` ตั้งซ้ำทุกรอบเพราะ timer thread อาจไม่ inherit
3. **`checkBusy` ตั้ง `true` ก่อน click loop แล้ว `false` ตอนจบ `CheckPixel`** (ไม่ได้ใช้ try/finally) — ถ้าเพิ่ม early-return หรือ exception ระหว่างนั้น flag จะค้าง = monitoring หยุด ต้องเคลียร์เองทุกทางออก
4. **GUI control arrays** — ชื่อจริงคือ `gOn`, `gX`, `gY`, `gClr`, `gArm` (index `1..rowCount` ตรง row) + ตัวเดี่ยว `gTol/gDelay/gRepeat/gPoll/gStatus/gStartBtn`. ปุ่ม Pick/Go/Delete ผูก handler ผ่าน closure `MakePickFn(i)` / `MakeGoFn(i)` / `MakeDeleteFn(i)`
5. **`.ini` เก็บ `Baseline` เป็น integer** แต่ `Color` เป็น hex string (display only) — อย่าสับสน; ตอน START ใช้ `rowBaseline[]` ไม่อ่านสีใหม่
6. **อย่า hardcode `10`** — ทุก loop ที่วน row ต้องใช้ `rowCount` (`BuildGUI`/`CheckPixel`/`ArmRows`/`SaveConfig`/`LoadConfig`). เพิ่มแถว = `SetRowCount` (➕), ลบแถวเฉพาะจุด = `DeleteRow(idx)` (🗑) — อย่าแก้ control/array ตรง ๆ (ดู rebuild pattern ด้านบน)
7. **Tests** — pure logic มี unit test (`tests\run_tests.ps1`, ดูหัวข้อ Testing); แก้ `PixelLogic.ahk` แล้วต้องรันให้ผ่าน. logic ที่อยาก test ให้ไว้ที่ `PixelLogic.ahk` ไม่ใช่ main (ผูก GUI test ไม่ได้). GUI/คลิกจอ → manual checklist
8. **🔴 อย่า `MyGui.Destroy()` ใน event handler ของปุ่มบน GUI ตัวเดียวกัน** → crash "Invalid memory read/write". ปุ่มที่ rebuild (Add/Load/Delete) ต้อง defer ด้วย `SetTimer(fn, -1)` (ดูรายละเอียด + ตัวอย่างในหัวข้อ rebuild pattern)
9. **Syntax check เร็ว ๆ** — `AutoHotkey64.exe /ErrorStdOut PixelAutoClicker.ahk` (โหลดได้ = ไม่มี error ตอน parse; GUI จะเด้ง ปิดได้เลย)
