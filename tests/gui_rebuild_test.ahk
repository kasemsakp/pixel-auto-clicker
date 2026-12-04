#Requires AutoHotkey v2.0
; ════════════════════════════════════════════════════════════
; Regression test: rebuild GUI จากภายใน event handler ต้องไม่ crash
;
; พิสูจน์ว่า pattern  SetTimer(rebuildFn, -1)  รอด เมื่อปุ่มถูกกดจริง
; ผ่าน message loop (ControlClick) แล้ว handler สั่ง Destroy+rebuild ตัวเอง
;
; ถ้าใครเปลี่ยนปุ่ม Add/Load/🗑 ใน main ไป Destroy ตรง ๆ ใน handler
; (ไม่ defer) pattern นี้จะ crash → process ตาย → ไม่ print PASS → exit!=0
;
; รัน:  AutoHotkey64.exe /ErrorStdOut tests\gui_rebuild_test.ahk
; ════════════════════════════════════════════════════════════

out(msg) => FileAppend(msg "`n", "*", "UTF-8")

global tBuilds := 0
global tGui := 0

BuildTestGui() {
    global tGui, tBuilds
    tBuilds++
    tGui := Gui("+AlwaysOnTop", "RebuildTest")
    ; handler สั่ง rebuild ตัวเอง — ต้อง defer ด้วย SetTimer(-1) (เหมือน main)
    tGui.Add("Button", "x10 y10 w120 h30", "Rebuild")
        .OnEvent("Click", (*) => SetTimer(DoRebuild, -1))
    tGui.Show("x0 y0 w150 h60")
}

DoRebuild(*) {
    global tGui
    tGui.Destroy()       ; <- จุดที่จะ crash ถ้าถูกเรียกตรง ๆ จาก handler
    BuildTestGui()
}

ClickIt(*) {
    try ControlClick("Button1", "RebuildTest")   ; กดปุ่มผ่าน message loop จริง
}

CheckResult(*) {
    global tBuilds, tGui
    ok := (tBuilds >= 2) && WinExist("RebuildTest")
    out("=== GUI rebuild regression test ===")
    if (ok)
        out("  PASS  rebuild-from-handler survived (builds=" tBuilds ")")
    else
        out("  FAIL  rebuild ไม่สำเร็จ (builds=" tBuilds ")")
    try tGui.Destroy()
    ExitApp(ok ? 0 : 1)
}

BuildTestGui()
SetTimer(ClickIt, -200)       ; กดปุ่มหลังเริ่ม 200ms
SetTimer(CheckResult, -900)   ; ตรวจผลที่ 900ms
