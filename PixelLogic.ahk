; ════════════════════════════════════════════════════════════
; PixelLogic.ahk — logic ที่ทดสอบได้ (ไม่แตะ GUI / ไม่อ่านจอ / ไม่ใช้ global state)
; แยกออกจาก main เพื่อให้ unit-test ได้
;   ทั้ง PixelAutoClicker.ahk และ tests\run_tests.ahk #Include ไฟล์นี้
;   → test ใช้ฟังก์ชันชุดเดียวกับ production ไม่มีทาง drift
;   ส่วนใหญ่ pure; CountRowSections อ่านไฟล์ ini (deterministic ตาม path ที่ส่งเข้า)
; ════════════════════════════════════════════════════════════

; delta สี 0–100 (max channel difference) จาก integer 0xRRGGBB สองค่า
ColorDelta(c1, c2) {
    r1 := (c1 >> 16) & 0xFF
    g1 := (c1 >>  8) & 0xFF
    b1 :=  c1        & 0xFF
    r2 := (c2 >> 16) & 0xFF
    g2 := (c2 >>  8) & 0xFF
    b2 :=  c2        & 0xFF
    return Max(Abs(r1-r2), Abs(g1-g2), Abs(b1-b2)) / 255 * 100
}

; parse เป็น integer, คืน default ถ้าไม่ใช่เลข
SafeInt(s, default := 0) {
    try return Integer(s)
    catch
        return default
}

; ตัดสินว่าแถวควร trigger (เข้าคิวคลิก) หรือไม่:
;   สีเปลี่ยนเกิน tol  และ  (ยังไม่เคยคลิก  หรือ  พ้น cooldown แล้ว)
ShouldTrigger(delta, tol, lastClick, now, repeatMs) {
    if (delta <= tol)
        return false
    return (lastClick = 0) || ((now - lastClick) >= repeatMs)
}

; คืน array ใหม่ที่ตัด element ตำแหน่ง idx ออก (element หลังเลื่อน index ขึ้น)
; ใช้ตอนลบแถวด้วยปุ่ม 🗑 — ของเดิมไม่ถูกแก้ (immutable)
ArrayWithoutIndex(arr, idx) {
    out := []
    Loop arr.Length {
        if (A_Index != idx)
            out.Push(arr[A_Index])
    }
    return out
}

; นับจำนวน [RowN] section ที่มีอยู่ติดกันจาก Row1 (หยุดที่ช่องว่างแรก)
; ใช้ตอน ini ไม่มี key RowCount (format เก่า) → จะได้รู้ว่าไฟล์มีกี่แถวจริง
; "มีอยู่" = อ่าน key X ได้ (ทุกแถวที่ถูก save จะมี X เสมอ)
CountRowSections(ini, maxRows := 100) {
    n := 0
    Loop maxRows {
        if (IniRead(ini, "Row" . A_Index, "X", "__MISSING__") = "__MISSING__")
            break
        n := A_Index
    }
    return n
}
