# PixelAutoClicker

A Windows automation tool that detects color changes of pixels on the screen and clicks them automatically.

## Stack

- **Language**: AutoHotkey v2.0 (AHK v2 must be installed first, not v1)
- **Platform**: Windows only
- **No build step**: runs directly from the `.ahk` script
- **No external libs**: built-in AHK only

## Files

```
PixelAutoClicker.ahk      ← main: GUI + monitoring loop + save/load (~560 lines; window width 500)
PixelLogic.ahk            ← testable logic (#Included by main + tests); never touches GUI/screen
PixelAutoClicker.ini      ← config / calibration saved by the user (auto-generated, not committed)
tests\run_tests.ahk       ← pure-logic unit tests (own assert harness, no framework)
tests\gui_rebuild_test.ahk← regression: rebuilding the GUI from a handler must not crash
tests\run_tests.ps1       ← runner: runs both files and returns an exit code
tests\MANUAL_CHECKLIST.md ← checklist for GUI/screen-click behavior (cannot be auto-tested)
```

## How to run

```
autohotkey PixelAutoClicker.ahk
```

Or double-click the `.ahk` file in Explorer (AHK v2 must be associated with it).

## Hotkeys

| Key | Action |
|-----|--------|
| **F6** | Toggle Start / Stop monitoring |
| **F5** | Capture coordinate while in pick mode |
| **Esc** | Cancel pick mode |
| **Left-click** | Select the pixel target while in pick mode |

## Architecture

### State globals (main ones)

| Variable | Role |
|----------|------|
| `isRunning` | monitoring on/off |
| `isPicking` | currently picking a coordinate |
| `checkBusy` | re-entry guard against overlapping timer callbacks |
| `rowCount` | current number of rows (dynamic, `MIN_ROWS`=1 … `MAX_ROWS`=30); every loop uses this, never a literal 10 |
| `rowBaseline[]` | baseline color per row (integer RGB); set only on **Pick/Load**, never overwritten on START |
| `rowLastClick[]` | timestamp of the last click (0 = ready to click); used for the Repeat cooldown |
| `gWinX/gWinY` | window position remembered before a rebuild so it reappears in the same place |

### Timer loop

- `SetTimer CheckPixel, Poll`: a single poll, no multi-threading
- The `checkBusy` flag prevents overlapping callbacks
- `CoordMode "Pixel", "Screen"`: coordinates are always absolute screen coordinates

### Color delta algorithm

```
delta = max(|ΔR|, |ΔG|, |ΔB|) / 2.55   → range 0–100
trigger when delta > Tolerance
```

### Config (`.ini`)

```ini
[Settings]
Tolerance=20   ; 0–100, color diff threshold
Poll=100       ; ms between color checks
Delay=100      ; ms between row clicks (sequential)
Repeat=500     ; ms cooldown before clicking the same row again
RowCount=10    ; number of rows (GUI is rebuilt to match on load); if missing (old ini) → counts [RowN] sections instead

[Row1]
On=1           ; 1=enabled
X=237
Y=1154
Color=#003250F ; hex, display only
Baseline=...   ; integer RGB, used for the actual comparison
```

Row sections go from `[Row1]` to `[Row{RowCount}]`. Save deletes sections for rows beyond that (if there used to be more).

## Monitoring behavior (details, often misunderstood)

### Detect → click order
`CheckPixel()` runs every `Poll` ms in 2 phases:
- **Phase 1 (scan):** `Loop rowCount` row by row → read color → compare to baseline → rows with `delta > tol` go into `triggered[]` (**no click yet**)
- **Phase 2 (click):** only after every row is scanned, loop over `triggered[]` and click in row order (low → high), with `Delay` between clicks

→ In short: **detection covers all points at once** (one loop, <1ms), but **clicks are queued**. Later rows wait longer (the last row ≈ (rowCount−1)×`Delay`).

### Re-check before clicking
Before clicking each row in phase 2, the color is **read again** and compared to the baseline:
- Button still there (delta > tol) → click + set `rowLastClick = now`
- Button disappeared while queued (delta ≤ tol) → **skip, no click** + reset `rowLastClick = 0` (ready to trigger next round)

This prevents stray clicks when a button disappears while waiting in the queue, which matters for later rows that wait longer.

### Baseline is set during setup, not on START ← important
- The baseline comes only from **Pick** (when selecting the point) or **Load** (from the `.ini`)
- Pressing **START** does **not re-read colors over the baseline**; it only resets `rowLastClick`, shows 🟢 and starts polling
- Result: if a button is already showing **before** START is pressed → the delta against the old baseline is high immediately → **clicked in the first scan** (intended behavior)
- ⚠️ History: an older version re-read colors into the baseline on START, so a button already showing became the baseline and was never clicked (fixed; **do not revert to reading colors in `ToggleRunning`**)

### Guard for rows not yet picked
- A row that is enabled but has `X=0 && Y=0` (the default before Pick) is **skipped** in the scan: no polling, no clicking
- On START such rows show **⚠️** instead of 🟢
- Prevents stray clicks in the screen corner (0,0). Trade-off: a real point exactly at (0,0) is skipped too (practically never happens)

### Per-row status (`gArm`)
- 🟢 armed (color matches baseline) · 🔴 triggered (color changed beyond tol) · ⚠️ enabled but not picked · empty = off
- Repeat: after a click, the row can be clicked again once `Repeat` ms has passed; if the color returns to baseline first → `rowLastClick=0` is reset immediately (ready to click again without waiting for the cooldown)

### 🗑 Delete button (per row)
- **Actually removes that row** and shifts the rows below it up (`rowCount--`) via `DeleteRow(idx)`
- With only one row left (`rowCount = MIN_ROWS`) it cannot be deleted → the row's values are reset instead
- Changes only the screen; **you must press 💾 Save** to write the `.ini` (Save also deletes sections of removed rows)

### Dynamic rows: ➕ Add / 🗑 Delete (rebuild pattern)
AHK v2 cannot remove individual controls, so it uses **snapshot → destroy → rebuild → restore**:

`SetRowCount(n)` (used by ➕ Add and Load; adds/removes at the end):
1. Clamp `n` to `[MIN_ROWS, MAX_ROWS]` (1–30); if `n = rowCount`, return without doing anything
2. If running → `SetTimer CheckPixel, 0` (pause)
3. **Snapshot** On/X/Y/Color of the existing rows (they live in controls about to be destroyed)
4. Resize `rowBaseline[]` / `rowLastClick[]` at the end of the arrays (in memory, they survive the rebuild)
5. Remember the window position (`MyGui.GetPos`) → `MyGui.Destroy()` → `BuildGUI()`
6. **Restore** values into the new controls (only for rows that still exist)
7. If it was running → `ArmRows()` + switch the button to STOP + resume the timer

`DeleteRow(idx)` (used by 🗑; removes one specific row): same pattern, but the snapshot **skips `idx`** for both control values *and* `rowBaseline/rowLastClick` (new arrays are assigned outright) → rows below shift their index up on restore

**Key pitfall:** after a rebuild every control is a new instance (default values) → **never set control values before calling `SetRowCount`**, they will be lost. See `LoadConfig`, which calls `SetRowCount` first and only then sets `gTol/gDelay/...` and populates rows.

`BuildGUI()` must **reset `gOn/gX/gY/gClr/gArm := []` at the start of the function**, otherwise a rebuild will `Push` onto the old arrays → wrong indexes.

**🔴 Critical pitfall: never call `MyGui.Destroy()` directly from an event handler of a button on the same GUI**
When the handler returns to the message loop of the GUI that was just destroyed → it accesses freed memory → **crash "Invalid memory read/write"** (call stack: `Gui`). So buttons that trigger a rebuild (➕ Add / 📂 Load / 🗑 Delete) must **defer** the work outside the handler:
```ahk
.OnEvent("Click", (*) => SetTimer(AddRow, -1))          ; ✅ runs after the handler returns
.OnEvent("Click", (*) => SetTimer(DeleteRow.Bind(i), -1))
; .OnEvent("Click", AddRow)   ; ❌ AddRow→Destroy inside the handler → crash
```
(Calling `LoadConfig`/`SetRowCount` at startup around line ~58 does not need deferring, because it runs in the auto-execute thread, not in an event handler.)

## Features

- Monitors many points at once; number of rows adjustable 1–30 (default 10): ➕ Add appends, 🗑 deletes one row
- Each row has an enable toggle, XY inputs, baseline color preview, status indicator (🟢/🔴/⚠️), a 📍 Pick button, a 🎯 Go button and a 🗑 Delete button
- 🎯 Go (`GoToPoint(idx)`): just moves the mouse to that row's (X, Y) without clicking, to check where the saved point is on screen; for rows not yet picked (X=0 && Y=0) it reports in the status bar and does not move the mouse. Bound via the closure `MakeGoFn(i)` and does not rebuild the GUI, so it needs no `SetTimer` defer
- The **On** field per row is a checkbox with its own "On" label (no separate On column header); it toggles that point on/off (unchecked = skipped in both scan and click)
- All on-screen text (labels / status / tooltips) is in English; use English for any new text. Thai appears only in code comments
- Settings panel: Tolerance, Poll, Delay, Repeat
- Save/Load config to/from `.ini` (including the number of rows)
- Auto-loads config on startup (if the file exists)
- Always-on-top GUI window

## Testing

Logic lives in `PixelLogic.ahk` (`ColorDelta` · `SafeInt` · `ShouldTrigger` · `ArrayWithoutIndex` · `CountRowSections`). Both main and tests `#Include` the same file, so the tests **cannot drift** from production. (`CountRowSections` reads an ini file so it is not pure, but it is deterministic per path; it is tested with a temporary ini created via `IniWrite`.)

```
powershell -File tests\run_tests.ps1
# or call directly:
"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /ErrorStdOut tests\run_tests.ahk
```
- Results print to stdout; **exit code = number of failures** (0 = pass), usable in CI
- `run_tests.ps1` runs 2 files: `run_tests.ahk` (unit, 28 cases) + `gui_rebuild_test.ahk` (regression: rebuild-from-handler must not crash; a small window flashes briefly)
- Covers: color delta, number parsing, trigger/cooldown decision, array shift on row delete, row section counting, and the defer-rebuild pattern
- **GUI and real screen clicks cannot be auto-tested** (they need real mouse movement and pixel reads) → use `tests\MANUAL_CHECKLIST.md`
- If you create a test `.ini` yourself, don't use `Set-Content -Encoding utf8` (it adds a BOM → `IniRead` cannot find the first section); use `[System.IO.File]::WriteAllText()` (no BOM) instead

To add testable logic → write it as a pure function in `PixelLogic.ahk` (no GUI/screen/global state) and add asserts in `run_tests.ahk`. **Don't** put Thai characters in the `.ps1` runner: Windows PowerShell 5.1 reads a `.ps1` without BOM as ANSI and the parser breaks (so the runner is pure ASCII).

## Cautions when editing the code

1. **AHK v2 syntax only**: `%var%` style is v1; v2 uses `var` directly, and `%var%` inside strings means something different
2. **CoordMode must be set before using `PixelGetColor` / `MouseClick`**: `CheckPixel` sets it again every round because the timer thread may not inherit it
3. **`checkBusy` is set `true` before the click loop and `false` at the end of `CheckPixel`** (no try/finally): if you add an early return or an exception in between, the flag gets stuck = monitoring stops. Clear it on every exit path
4. **GUI control arrays**: the real names are `gOn`, `gX`, `gY`, `gClr`, `gArm` (index `1..rowCount` matches the row) plus the singles `gTol/gDelay/gRepeat/gPoll/gStatus/gStartBtn`. Pick/Go/Delete buttons are bound via the closures `MakePickFn(i)` / `MakeGoFn(i)` / `MakeDeleteFn(i)`
5. **The `.ini` stores `Baseline` as an integer** but `Color` as a hex string (display only); don't mix them up. START uses `rowBaseline[]` and does not re-read colors
6. **Don't hardcode `10`**: every loop over rows must use `rowCount` (`BuildGUI`/`CheckPixel`/`ArmRows`/`SaveConfig`/`LoadConfig`). Adding rows = `SetRowCount` (➕), deleting a specific row = `DeleteRow(idx)` (🗑); don't modify controls/arrays directly (see the rebuild pattern above)
7. **Tests**: pure logic has unit tests (`tests\run_tests.ps1`, see Testing); after editing `PixelLogic.ahk` they must pass. Put logic you want to test in `PixelLogic.ahk`, not main (GUI can't be tested). GUI/screen clicks → manual checklist
8. **🔴 Never call `MyGui.Destroy()` in an event handler of a button on the same GUI** → crash "Invalid memory read/write". Buttons that rebuild (Add/Load/Delete) must defer with `SetTimer(fn, -1)` (see details and examples in the rebuild pattern section)
9. **Quick syntax check**: `AutoHotkey64.exe /ErrorStdOut PixelAutoClicker.ahk` (loads = no parse errors; the GUI will pop up, just close it)
