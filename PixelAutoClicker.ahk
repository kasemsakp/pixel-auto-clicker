#Requires AutoHotkey v2.0
#SingleInstance Force

/*
  Pixel Auto-Clicker v3.0
  ────────────────────────────────────────────────────────────
  แต่ละแถว กำหนดจุด (X, Y) บนหน้าจอ (จำนวนแถวปรับได้ด้วย ➕/➖)
  → Poll สีที่จุดนั้น
  → ถ้าสีเปลี่ยนเกิน Tolerance → คลิกที่จุดเดิมนั้นเลย
  → ถ้าหลายแถว trigger พร้อมกัน คลิกตามลำดับ มี Delay ระหว่างแถว

  Hotkeys:
    F5  – จับตำแหน่ง (ระหว่าง Pick mode)
    F6  – Toggle Start / Stop
    Esc – ยกเลิก Pick mode
  ────────────────────────────────────────────────────────────
*/

; pure logic (ColorDelta / SafeInt / ShouldTrigger / ArrayWithoutIndex) — แยกไว้ unit-test ได้
#Include %A_ScriptDir%\PixelLogic.ahk

CoordMode "Pixel", "Screen"
CoordMode "Mouse", "Screen"

; ── State ──────────────────────────────────────────────────
global isRunning  := false
global checkBusy  := false      ; ป้องกัน re-entry ใน CheckPixel
global isPicking  := false      ; อยู่ใน pick mode หรือเปล่า
global pickTarget := 0          ; index ของแถวที่กำลัง Pick
global pickStart  := 0          ; TickCount ตอนเริ่ม pick (debounce)

global MIN_ROWS := 1
global MAX_ROWS := 30
global rowCount := 10           ; จำนวนแถวปัจจุบัน — ปรับผ่าน ➕/➖ หรือ Load
global gWinX := "", gWinY := "" ; จำตำแหน่งหน้าต่างไว้ตอน rebuild

global rowBaseline  := []    ; integer 0xRRGGBB (ตั้งตอน Pick/Load)
global rowLastClick := []    ; A_TickCount ของคลิกล่าสุดแต่ละแถว (0 = ยังไม่เคยคลิก)
Loop rowCount {
    rowBaseline.Push(0)
    rowLastClick.Push(0)
}

; ── GUI Control References ──────────────────────────────────
global gOn  := []    ; Checkbox (Enable)
global gX   := []    ; X
global gY   := []    ; Y
global gClr := []    ; Text label แสดงสี baseline
global gArm := []    ; Text label แสดงสถานะ (🟢/🔴) ต่อแถว
global gTol, gDelay, gRepeat, gPoll
global gStatus, gStartBtn, MyGui

; ── Entry ───────────────────────────────────────────────────
BuildGUI()
Hotkey "F6",       ToggleRunning
Hotkey "~LButton", HandlePickClick
Hotkey "~Escape",  HandlePickEsc

; auto-load config ถ้ามีไฟล์
if FileExist(A_ScriptDir . "\PixelAutoClicker.ini")
    LoadConfig()

; ════════════════════════════════════════════════════════════
BuildGUI() {
    global MyGui, gOn, gX, gY, gClr, gArm
    global gTol, gDelay, gRepeat, gPoll, gStatus, gStartBtn
    global rowCount, MAX_ROWS, gWinX, gWinY

    ; reset control arrays — rebuild ใหม่ทุกครั้ง (กัน push ทับของเก่า)
    gOn := [], gX := [], gY := [], gClr := [], gArm := []

    MyGui := Gui("+AlwaysOnTop -Resize", "🎯 Pixel Auto-Clicker v3.0")
    MyGui.SetFont("s9", "Segoe UI")
    MyGui.OnEvent("Close", (*) => ExitApp())

    ; ── Column Headers ─────────────────────────────────────
    MyGui.Add("Text", "x10  y10 w24 +Right",  "#")
    MyGui.Add("Text", "x86  y10 w58 +Center", "X")
    MyGui.Add("Text", "x148 y10 w75 +Center", "Y")
    MyGui.Add("Text", "x228 y10 w95 +Center", "Baseline")

    ; ── Rows (dynamic — rowCount แถว) ──────────────────────
    rowY := 30
    Loop rowCount {
        i := A_Index
        MyGui.Add("Text",     "x10  y" (rowY+3) " w24 +Right",  i ".")
        cb  := MyGui.Add("Checkbox", "x38  y" (rowY+2) " w44", "On")
        ex  := MyGui.Add("Edit",     "x86  y"  rowY    " w58", "0")
        ey  := MyGui.Add("Edit",     "x148 y"  rowY    " w75", "0")
        clr := MyGui.Add("Text",  "x228 y" (rowY+3) " w85", "—")
        arm := MyGui.Add("Text",  "x316 y" (rowY+3) " w18", "")
        MyGui.Add("Button", "x338 y" (rowY-1) " w65 h23", "📍 Pick")
            .OnEvent("Click", MakePickFn(i))
        MyGui.Add("Button", "x406 y" (rowY-1) " w50 h23", "🎯 Go")
            .OnEvent("Click", MakeGoFn(i))
        MyGui.Add("Button", "x459 y" (rowY-1) " w30 h23", "🗑")
            .OnEvent("Click", MakeDeleteFn(i))
        gOn.Push(cb)
        gX.Push(ex)
        gY.Push(ey)
        gClr.Push(clr)
        gArm.Push(arm)
        rowY += 26
    }

    ; ── Add row (ลบแถวใช้ปุ่ม 🗑 ต่อแถว) ───────────────────
    arY := rowY + 4
    ; defer: เรียก Destroy/rebuild ตรง ๆ ใน handler → crash (invalid memory) ต้อง SetTimer(-1)
    MyGui.Add("Button", "x8 y" arY " w90 h24", "➕ Add row")
        .OnEvent("Click", (*) => SetTimer(AddRow, -1))
    MyGui.Add("Text", "x110 y" (arY+5) " w300", "Rows: " rowCount " / " MAX_ROWS "    🗑 = delete row")

    ; ── Settings ───────────────────────────────────────────
    settY := arY + 34
    MyGui.Add("GroupBox", "x8 y" settY " w388 h90", "Settings")
    MyGui.Add("Text",  "x20 y" (settY+20), "Tolerance (0–100):")
    gTol    := MyGui.Add("Edit", "x148 y" (settY+18) " w55", "20")
    MyGui.Add("Text",  "x216 y" (settY+20), "Delay between rows (ms):")
    gDelay  := MyGui.Add("Edit", "x356 y" (settY+18) " w32", "100")
    MyGui.Add("Text",  "x20  y" (settY+43), "Poll interval (ms):")
    gPoll   := MyGui.Add("Edit", "x148 y" (settY+41) " w55", "100")
    MyGui.Add("Text",  "x216 y" (settY+43), "Repeat if held (ms):")
    gRepeat := MyGui.Add("Edit", "x356 y" (settY+41) " w32", "500")

    ; ── Control Row ────────────────────────────────────────
    ctlY := settY + 78
    MyGui.Add("Button", "x8  y" ctlY " w75 h28", "💾 Save")
        .OnEvent("Click", (*) => SaveConfig())
    MyGui.Add("Button", "x87 y" ctlY " w75 h28", "📂 Load")
        .OnEvent("Click", (*) => SetTimer(LoadConfig, -1))   ; defer: Load อาจ rebuild GUI
    gStartBtn := MyGui.Add("Button", "x166 y" ctlY " w100 h28", "▶  START")
    gStartBtn.OnEvent("Click", ToggleRunning)
    gStatus := MyGui.Add("Text", "x272 y" (ctlY+6) " w126",
        "Idle  |  F6=Toggle")

    if (gWinX != "" && gWinY != "")
        MyGui.Show("x" gWinX " y" gWinY " w500 h" (ctlY + 40))
    else
        MyGui.Show("w500 h" (ctlY + 40))
}

MakePickFn(i)   => ((*) => StartPick(i))
MakeGoFn(i)     => ((*) => GoToPoint(i))

GoToPoint(idx) {
    global gX, gY, gStatus
    CoordMode "Mouse", "Screen"
    px := SafeInt(gX[idx].Value)
    py := SafeInt(gY[idx].Value)
    if (px = 0 && py = 0) {
        gStatus.Value := "Row " idx " has no point picked yet"
        return
    }
    MouseMove px, py, 0
    gStatus.Value := "Row " idx " → (" px ", " py ")"
}
; defer: DeleteRow เรียก Destroy → ห้ามรันใน handler ตรง ๆ (crash) ต้อง SetTimer(-1)
MakeDeleteFn(i) => ((*) => SetTimer(DeleteRow.Bind(i), -1))

; ════════════════════════════════════════════════════════════
; Dynamic Rows — เพิ่ม/ลด จำนวนแถว แล้ว rebuild GUI
; ════════════════════════════════════════════════════════════

AddRow(*) {
    global rowCount
    SetRowCount(rowCount + 1)
}

; 🗑 — ลบ row เฉพาะจุด แล้วเลื่อนแถวล่างขึ้น (rebuild pattern เหมือน SetRowCount)
DeleteRow(idx, *) {
    global rowCount, MIN_ROWS, MyGui, isRunning
    global gOn, gX, gY, gClr, gArm, gPoll, gStartBtn, gStatus
    global rowBaseline, rowLastClick, gWinX, gWinY

    ; เหลือแถวเดียว ลบไม่ได้ (ต้องมี ≥ MIN_ROWS) → reset แทน
    if (rowCount <= MIN_ROWS) {
        gOn[idx].Value    := 0
        gX[idx].Value     := 0
        gY[idx].Value     := 0
        gClr[idx].Value   := "—"
        gArm[idx].Value   := ""
        rowBaseline[idx]  := 0
        rowLastClick[idx] := 0
        gStatus.Value     := "Only one row left - cleared instead of deleted"
        return
    }

    wasRunning := isRunning
    if isRunning
        SetTimer CheckPixel, 0

    ; อ่านค่าทุกแถวจาก control แล้วตัด idx ออกด้วย ArrayWithoutIndex (logic ที่ unit-test ไว้)
    allOn := [], allX := [], allY := [], allClr := []
    Loop rowCount {
        i := A_Index
        allOn.Push(gOn[i].Value)
        allX.Push(gX[i].Value)
        allY.Push(gY[i].Value)
        allClr.Push(gClr[i].Value)
    }
    snapOn  := ArrayWithoutIndex(allOn,  idx)
    snapX   := ArrayWithoutIndex(allX,   idx)
    snapY   := ArrayWithoutIndex(allY,   idx)
    snapClr := ArrayWithoutIndex(allClr, idx)
    rowBaseline  := ArrayWithoutIndex(rowBaseline,  idx)   ; index เลื่อนลงแล้ว
    rowLastClick := ArrayWithoutIndex(rowLastClick, idx)

    MyGui.GetPos(&gWinX, &gWinY)
    rowCount := rowCount - 1
    MyGui.Destroy()
    BuildGUI()

    ; restore (snapshot เรียง index ใหม่ตรงกับแถวที่เหลือพอดี)
    Loop rowCount {
        i := A_Index
        gOn[i].Value  := snapOn[i]
        gX[i].Value   := snapX[i]
        gY[i].Value   := snapY[i]
        gClr[i].Value := snapClr[i]
    }

    if wasRunning {
        ArmRows()
        ControlSetText("⏹  STOP", gStartBtn)
        SetTimer CheckPixel, Max(SafeInt(gPoll.Value, 100), 10)
        gStatus.Value := "Monitoring…"
    } else {
        gStatus.Value := "Deleted row " idx "  (rows: " rowCount ")"
    }
}

SetRowCount(n) {
    global rowCount, MIN_ROWS, MAX_ROWS, MyGui, isRunning
    global gOn, gX, gY, gClr, gPoll, gStartBtn, gStatus
    global rowBaseline, rowLastClick, gWinX, gWinY

    n := Max(MIN_ROWS, Min(MAX_ROWS, n))
    if (n = rowCount)
        return

    ; pause timer ระหว่าง rebuild
    wasRunning := isRunning
    if isRunning
        SetTimer CheckPixel, 0

    ; snapshot ค่าที่แก้ได้ของแถวเดิม (On/X/Y/Color) — อยู่ใน control ที่กำลังจะถูก destroy
    snapOn := [], snapX := [], snapY := [], snapClr := []
    Loop rowCount {
        i := A_Index
        snapOn.Push(gOn[i].Value)
        snapX.Push(gX[i].Value)
        snapY.Push(gY[i].Value)
        snapClr.Push(gClr[i].Value)
    }

    ; ปรับขนาด array baseline/lastClick (อยู่ใน memory — รอด rebuild)
    while (rowBaseline.Length < n) {
        rowBaseline.Push(0)
        rowLastClick.Push(0)
    }
    while (rowBaseline.Length > n) {
        rowBaseline.Pop()
        rowLastClick.Pop()
    }

    ; จำตำแหน่งหน้าต่างไว้ก่อน destroy
    MyGui.GetPos(&gWinX, &gWinY)

    rowCount := n
    MyGui.Destroy()
    BuildGUI()

    ; คืนค่าแถวที่ยังอยู่
    Loop rowCount {
        i := A_Index
        if (i <= snapOn.Length) {
            gOn[i].Value  := snapOn[i]
            gX[i].Value   := snapX[i]
            gY[i].Value   := snapY[i]
            gClr[i].Value := snapClr[i]
        }
    }

    ; ถ้ากำลัง monitoring อยู่ → re-arm + resume timer
    if wasRunning {
        ArmRows()
        ControlSetText("⏹  STOP", gStartBtn)
        SetTimer CheckPixel, Max(SafeInt(gPoll.Value, 100), 10)
        gStatus.Value := "Monitoring…"
    } else {
        gStatus.Value := "Rows: " rowCount
    }
}

; ════════════════════════════════════════════════════════════
; Pick Mode
; ════════════════════════════════════════════════════════════

StartPick(idx) {
    global pickTarget, isPicking, pickStart, MyGui, isRunning, checkBusy
    pickTarget := idx
    isPicking  := true
    pickStart  := A_TickCount

    if isRunning {
        SetTimer CheckPixel, 0
        checkBusy := false
    }

    MyGui.Hide()
    ToolTip "Row " . idx . "  - left-click the target point`nEsc = cancel"
}

; ~LButton handler — ทำงานเฉพาะตอน isPicking = true
HandlePickClick(*) {
    global isPicking, pickStart, pickTarget, MyGui, rowBaseline
    global gX, gY, gClr, gOn, gStatus

    if !isPicking
        return
    if (A_TickCount - pickStart) < 300    ; debounce
        return

    isPicking := false
    ToolTip

    MouseGetPos &mx, &my
    idx := pickTarget

    col := PixelGetColor(mx, my, "RGB")
    rowBaseline[idx] := Integer(col)
    gX[idx].Value    := mx
    gY[idx].Value    := my
    gClr[idx].Value  := "#" . SubStr(col, 3)
    gOn[idx].Value   := 1

    gStatus.Value := "Row " . idx . " → (" . mx . ", " . my
        . ")  #" . SubStr(col, 3)

    MyGui.Show()
    ResumeTimer()
}

; ~Escape handler — ยกเลิก pick mode
HandlePickEsc(*) {
    global isPicking, MyGui
    if !isPicking
        return
    isPicking := false
    ToolTip
    MyGui.Show()
    ResumeTimer()
}

; resume timer ถ้า isRunning อยู่
ResumeTimer() {
    global isRunning, gPoll
    if isRunning {
        pollMs := Max(SafeInt(gPoll.Value, 100), 10)
        SetTimer CheckPixel, pollMs
    }
}

; ════════════════════════════════════════════════════════════
; Helpers — pure logic อยู่ใน PixelLogic.ahk (#Include ด้านบน) เพื่อ unit-test
;   ColorDelta() · SafeInt() · ShouldTrigger() · ArrayWithoutIndex()
; ════════════════════════════════════════════════════════════

; ════════════════════════════════════════════════════════════
; Timer Callback — ตรวจสีทุก pollMs
; ════════════════════════════════════════════════════════════

CheckPixel(*) {
    global isRunning, checkBusy, rowBaseline, rowLastClick
    global gOn, gX, gY, gTol, gDelay, gRepeat, gStatus, gArm, rowCount

    if (!isRunning || checkBusy)
        return

    ; ── ตั้ง CoordMode ให้แน่ใจในทุก thread ────────────────
    CoordMode "Pixel", "Screen"
    CoordMode "Mouse", "Screen"

    tol      := SafeInt(gTol.Value,    20)
    repeatMs := SafeInt(gRepeat.Value, 500)

    ; ── ตรวจทุกแถวที่ Enable ───────────────────────────────
    triggered := []
    maxDelta  := 0
    now       := A_TickCount

    Loop rowCount {
        i := A_Index
        if !gOn[i].Value
            continue
        px  := SafeInt(gX[i].Value)
        py  := SafeInt(gY[i].Value)
        if (px = 0 && py = 0)    ; ยังไม่ได้ Pick → ข้าม กัน click ที่มุม (0,0)
            continue
        cur := Integer(PixelGetColor(px, py, "RGB"))
        d   := ColorDelta(cur, rowBaseline[i])

        if (d > maxDelta)
            maxDelta := d

        if (ShouldTrigger(d, tol, rowLastClick[i], now, repeatMs)) {
            triggered.Push(i)          ; สีเปลี่ยนเกิน tol + พ้น cooldown → เข้าคิวคลิก
            gArm[i].Value := "🔴"
        } else if (d <= tol && rowLastClick[i] != 0) {
            rowLastClick[i] := 0       ; สีกลับมา baseline → reset
            gArm[i].Value   := "🟢"
        }
    }

    ; แสดง delta สูงสุดใน status เพื่อ debug
    if (triggered.Length = 0) {
        gStatus.Value := "Monitoring…  max Δ=" . Round(maxDelta, 1)
            . "  (trigger > " . tol . ")"
        return
    }

    ; ── มี trigger → คลิกตามลำดับ ─────────────────────────
    checkBusy := true
    delay := SafeInt(gDelay.Value, 100)

    trigStr := ""
    for idx in triggered
        trigStr .= (trigStr = "" ? "" : ", ") . idx
    gStatus.Value := "TRIGGERED: row " . trigStr

    for idx in triggered {
        px  := SafeInt(gX[idx].Value)
        py  := SafeInt(gY[idx].Value)
        cur := Integer(PixelGetColor(px, py, "RGB"))
        if (ColorDelta(cur, rowBaseline[idx]) > tol) {
            MouseClick "Left", px, py
            rowLastClick[idx] := A_TickCount
        } else {
            rowLastClick[idx] := 0
            gArm[idx].Value   := "🟢"
        }
        Sleep delay
    }

    checkBusy := false
    if isRunning
        gStatus.Value := "Monitoring…"
}

; ════════════════════════════════════════════════════════════
; Toggle Start / Stop
; ════════════════════════════════════════════════════════════

; arm ทุกแถวที่ Enable — ใช้ baseline ที่ตั้งไว้ตอน setup (Pick/Load) ไม่อ่านสีใหม่
; เพื่อให้ปุ่มที่เด้งรออยู่ก่อนกด START ถูกตรวจจับและคลิกได้ทันที
ArmRows() {
    global gOn, gX, gY, gArm, rowLastClick, rowCount
    Loop rowCount {
        i := A_Index
        if gOn[i].Value {
            px := SafeInt(gX[i].Value)
            py := SafeInt(gY[i].Value)
            if (px = 0 && py = 0) {
                gArm[i].Value := "⚠️"   ; enable แต่ยังไม่ได้ Pick
                continue
            }
            rowLastClick[i] := 0
            gArm[i].Value   := "🟢"
        } else {
            gArm[i].Value   := ""
        }
    }
}

ToggleRunning(*) {
    global isRunning, gPoll, gStatus, gStartBtn

    if !isRunning {
        ArmRows()
        pollMs    := Max(SafeInt(gPoll.Value, 100), 10)
        isRunning := true
        SetTimer CheckPixel, pollMs
        ControlSetText("⏹  STOP", gStartBtn)
        gStatus.Value   := "Monitoring…"
    } else {
        isRunning := false
        SetTimer CheckPixel, 0
        ControlSetText("▶  START", gStartBtn)
        gStatus.Value   := "Stopped"
    }
}

; ════════════════════════════════════════════════════════════
; Save / Load Config
; ════════════════════════════════════════════════════════════

SaveConfig() {
    global gOn, gX, gY, gClr, rowBaseline
    global gTol, gDelay, gRepeat, gPoll, gStatus, rowCount, MAX_ROWS

    ini := A_ScriptDir . "\PixelAutoClicker.ini"

    IniWrite SafeInt(gTol.Value,    20),  ini, "Settings", "Tolerance"
    IniWrite SafeInt(gDelay.Value,  100), ini, "Settings", "Delay"
    IniWrite SafeInt(gRepeat.Value, 500), ini, "Settings", "Repeat"
    IniWrite SafeInt(gPoll.Value,   100), ini, "Settings", "Poll"
    IniWrite rowCount,                    ini, "Settings", "RowCount"

    Loop rowCount {
        i   := A_Index
        sec := "Row" . i
        IniWrite gOn[i].Value,   ini, sec, "On"
        IniWrite gX[i].Value,    ini, sec, "X"
        IniWrite gY[i].Value,    ini, sec, "Y"
        IniWrite gClr[i].Value,  ini, sec, "Color"
        IniWrite rowBaseline[i], ini, sec, "Baseline"
    }

    ; ลบ section แถวที่เกินออก (เผื่อ config เก่ามีแถวมากกว่านี้)
    i := rowCount + 1
    while (i <= MAX_ROWS) {
        try IniDelete(ini, "Row" . i)
        i++
    }

    gStatus.Value := "Saved ✓ (" rowCount " rows)"
}

LoadConfig() {
    global gOn, gX, gY, gClr, rowBaseline
    global gTol, gDelay, gRepeat, gPoll, gStatus, rowCount, MIN_ROWS, MAX_ROWS

    ini := A_ScriptDir . "\PixelAutoClicker.ini"

    if !FileExist(ini) {
        gStatus.Value := "Config file not found"
        return
    }

    ; ปรับจำนวนแถวก่อน (อาจ rebuild GUI) — ต้องทำก่อน set ค่าใด ๆ
    ; เพราะ rebuild จะ reset ทุก control กลับเป็น default
    wantRows := SafeInt(IniRead(ini, "Settings", "RowCount", 0))
    if (wantRows < MIN_ROWS)                       ; ไม่มี key RowCount (ini format เก่า)
        wantRows := Max(CountRowSections(ini, MAX_ROWS), MIN_ROWS)  ; → นับ [RowN] เอง
    SetRowCount(wantRows)

    gTol.Value    := IniRead(ini, "Settings", "Tolerance", "20")
    gDelay.Value  := IniRead(ini, "Settings", "Delay",     "100")
    gRepeat.Value := IniRead(ini, "Settings", "Repeat",    "500")
    gPoll.Value   := IniRead(ini, "Settings", "Poll",      "100")

    Loop rowCount {
        i   := A_Index
        sec := "Row" . i
        gOn[i].Value   := IniRead(ini, sec, "On",       "0")
        gX[i].Value    := IniRead(ini, sec, "X",        "0")
        gY[i].Value    := IniRead(ini, sec, "Y",        "0")
        gClr[i].Value  := IniRead(ini, sec, "Color",    "—")
        rowBaseline[i] := SafeInt(IniRead(ini, sec, "Baseline", "0"))
    }

    gStatus.Value := "Loaded ✓ (" rowCount " rows)"
}
