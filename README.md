# pixel-auto-clicker

An AutoHotkey v2 script for Windows that watches the color of multiple points on the screen (up to 30). When the color at a point changes by more than the Tolerance, it clicks that point automatically.

## Usage

1. Install [AutoHotkey v2](https://www.autohotkey.com/)
2. Run `PixelAutoClicker.ahk`
3. Press Pick on a row, then click a point on the screen (or press F5) to capture its baseline color
4. Press F6 to start or stop monitoring

| Key | Action |
|-----|--------|
| F6  | Start / Stop |
| F5  | Capture position while in Pick mode |
| Esc | Cancel Pick mode |

Settings are saved to `PixelAutoClicker.ini` next to the script and loaded automatically on startup.

## Tests

```powershell
powershell -File tests\run_tests.ps1
```

Checks that cannot be automated (GUI and screen clicks) are listed in `tests\MANUAL_CHECKLIST.md`.
