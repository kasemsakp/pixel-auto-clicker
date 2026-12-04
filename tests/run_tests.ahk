#Requires AutoHotkey v2.0
; ════════════════════════════════════════════════════════════
; Unit tests สำหรับ PixelLogic.ahk (pure logic เท่านั้น)
; รัน:  AutoHotkey64.exe /ErrorStdOut tests\run_tests.ahk
; exit code = จำนวน test ที่ fail (0 = ผ่านหมด)
; ════════════════════════════════════════════════════════════
#Include %A_ScriptDir%\..\PixelLogic.ahk

global _pass := 0, _fail := 0

out(msg) => FileAppend(msg "`n", "*", "UTF-8")

check(name, cond) {
    global _pass, _fail
    if (cond) {
        _pass++
        out("  PASS  " name)
    } else {
        _fail++
        out("  FAIL  " name)
    }
}

eq(name, actual, expected) {
    check(name " (got=" actual " want=" expected ")", actual = expected)
}

near(name, actual, expected, tol := 0.01) {
    check(name " (got=" Round(actual, 4) " want≈" Round(expected, 4) ")",
          Abs(actual - expected) <= tol)
}

out("=== PixelAutoClicker unit tests ===")

; ── ColorDelta ─────────────────────────────────────────────
near("ColorDelta: สีเดียวกัน = 0",       ColorDelta(0x123456, 0x123456), 0)
near("ColorDelta: ดำ↔ขาว = 100",         ColorDelta(0x000000, 0xFFFFFF), 100)
near("ColorDelta: แดงเต็ม↔ดำ = 100",     ColorDelta(0xFF0000, 0x000000), 100)
near("ColorDelta: เลือก max channel (B)", ColorDelta(0x0A14FF, 0x000000), 100)
near("ColorDelta: เขียวครึ่ง",           ColorDelta(0x008000, 0x000000), 128/255*100)
near("ColorDelta: symmetric",            ColorDelta(0x102030, 0x304050),
                                         ColorDelta(0x304050, 0x102030))

; ── SafeInt ────────────────────────────────────────────────
eq("SafeInt: เลขปกติ",        SafeInt("42"), 42)
eq("SafeInt: ว่าง → default",  SafeInt("", 7), 7)
eq("SafeInt: ขยะ → default",   SafeInt("abc", 99), 99)
eq("SafeInt: default = 0",     SafeInt("xx"), 0)
eq("SafeInt: ติดลบ",           SafeInt("-5"), -5)

; ── ShouldTrigger ──────────────────────────────────────────
check("ShouldTrigger: delta<=tol → ไม่",          !ShouldTrigger(10, 20, 0, 1000, 500))
check("ShouldTrigger: delta==tol → ไม่ (strict)", !ShouldTrigger(20, 20, 0, 1000, 500))
check("ShouldTrigger: delta>tol ไม่เคยคลิก → ใช่", ShouldTrigger(30, 20, 0, 1000, 500))
check("ShouldTrigger: ยังไม่พ้น cooldown → ไม่",   !ShouldTrigger(30, 20, 800, 1000, 500)) ; Δ=200<500
check("ShouldTrigger: พ้น cooldown → ใช่",         ShouldTrigger(30, 20, 400, 1000, 500)) ; Δ=600>=500
check("ShouldTrigger: พอดี cooldown → ใช่",        ShouldTrigger(30, 20, 500, 1000, 500)) ; Δ=500>=500

; ── ArrayWithoutIndex ──────────────────────────────────────
a := [10, 20, 30, 40]
r := ArrayWithoutIndex(a, 2)
eq("ArrayWithoutIndex: ยาวลดลง 1",        r.Length, 3)
eq("ArrayWithoutIndex: ก่อน idx คงเดิม",   r[1], 10)
eq("ArrayWithoutIndex: หลัง idx เลื่อนขึ้น", r[2], 30)
eq("ArrayWithoutIndex: ตัวสุดท้าย",         r[3], 40)
check("ArrayWithoutIndex: ของเดิมไม่ถูกแก้", a.Length = 4)
eq("ArrayWithoutIndex: ลบตัวแรก",   ArrayWithoutIndex([1,2,3], 1)[1], 2)
eq("ArrayWithoutIndex: ลบตัวสุดท้าย", ArrayWithoutIndex([1,2,3], 3)[2], 2)
eq("ArrayWithoutIndex: ลบตัวเดียว → ว่าง", ArrayWithoutIndex([5], 1).Length, 0)

; ── CountRowSections ───────────────────────────────────────
; สร้าง ini ชั่วคราวด้วย IniWrite (encoding ตรงกับที่ IniRead อ่าน)
ti := A_Temp "\pac_logic_test_" A_TickCount ".ini"
try FileDelete(ti)
IniWrite("10", ti, "Row1", "X")
IniWrite("20", ti, "Row2", "X")
IniWrite("30", ti, "Row3", "X")
eq("CountRowSections: 3 ติดกัน", CountRowSections(ti), 3)
IniWrite("50", ti, "Row5", "X")            ; ข้าม Row4 → ต้องหยุดที่ 3
eq("CountRowSections: หยุดที่ช่องว่าง", CountRowSections(ti), 3)
try FileDelete(ti)

ti2 := A_Temp "\pac_logic_test2_" A_TickCount ".ini"
try FileDelete(ti2)
IniWrite("20", ti2, "Settings", "Tolerance")   ; ไม่มี [RowN] เลย
eq("CountRowSections: ไม่มีแถว = 0", CountRowSections(ti2), 0)
try FileDelete(ti2)

; ── summary ────────────────────────────────────────────────
out("")
out("=== " _pass " passed, " _fail " failed ===")
ExitApp(_fail > 0 ? 1 : 0)
