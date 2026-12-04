# Run all AutoHotkey tests for PixelAutoClicker
#   PS>  .\tests\run_tests.ps1
# Exit code = total failed tests (0 = all passed)
# (ASCII-only on purpose: Windows PowerShell 5.1 mis-decodes non-ASCII .ps1 without a BOM)

$ErrorActionPreference = "Stop"

$ahkCandidates = @(
    "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe",
    "C:\Program Files\AutoHotkey\v2\AutoHotkey.exe",
    "C:\Program Files\AutoHotkey\AutoHotkey.exe"
)
$ahk = $ahkCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $ahk) { Write-Error "AutoHotkey v2 not found - please install it first"; exit 2 }

# unit tests (pure logic) + gui rebuild regression (flashes a tiny window briefly)
$tests = @("run_tests.ahk", "gui_rebuild_test.ahk")
$totalFail = 0

foreach ($t in $tests) {
    $path = Join-Path $PSScriptRoot $t
    if (-not (Test-Path $path)) { Write-Host "skip (missing): $t" -ForegroundColor Yellow; continue }
    Write-Host "`n----- $t -----" -ForegroundColor Cyan
    $outF = [System.IO.Path]::GetTempFileName()
    $errF = [System.IO.Path]::GetTempFileName()
    $p = Start-Process -FilePath $ahk -ArgumentList @("/ErrorStdOut", "`"$path`"") `
        -PassThru -Wait -RedirectStandardOutput $outF -RedirectStandardError $errF -WindowStyle Hidden
    Get-Content $outF -Raw -Encoding UTF8
    $e = Get-Content $errF -Raw -Encoding UTF8
    if ($e) { Write-Host "STDERR: $e" -ForegroundColor Yellow }
    Remove-Item $outF, $errF -ErrorAction SilentlyContinue
    $totalFail += $p.ExitCode
}

if ($totalFail -eq 0) { Write-Host "`nAll tests passed." -ForegroundColor Green }
else { Write-Host "`n$totalFail test(s) failed." -ForegroundColor Red }
exit $totalFail
