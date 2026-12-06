$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$patcherRoot = Join-Path $env:LOCALAPPDATA 'ThinkTerm\patcher'
$installGui = Join-Path $env:ProgramFiles 'ThinkTerm\thinkterm-gui.exe'

Write-Host ""
Write-Host "Antivirus exceptions for local ThinkTerm builds" -ForegroundColor White
Write-Host ""
Write-Host "Avast flags Rust build-script executables under the Cargo target and can"
Write-Host "also hold the unsigned patched GUI. Add these narrow exceptions:"
Write-Host ""
Write-Host "  1. Folder: $patcherRoot\*" -ForegroundColor Cyan
Write-Host "  2. File:   $installGui" -ForegroundColor Cyan
Write-Host ""
Write-Host "Avast: Menu > Settings > General > Exceptions > Add exception >"
Write-Host "       File/Folder. Keep Behavior Shield, File Shield, CyberCapture and"
Write-Host "       Hardened Mode ticked for the build folder."
Write-Host ""
Write-Host "Do not disable shields globally, and do not exclude all of %TEMP%."
Write-Host ""

if (-not (Test-Path $patcherRoot)) {
    Write-Host "The build folder does not exist yet; it appears on the first build."
}

$defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
if ($defender -and $defender.AntivirusEnabled) {
    Write-Host "Windows Defender is active. To add its exclusions too, run an"
    Write-Host "elevated PowerShell:"
    Write-Host ""
    Write-Host "  Add-MpPreference -ExclusionPath '$patcherRoot'" -ForegroundColor DarkGray
    Write-Host "  Add-MpPreference -ExclusionPath '$installGui'" -ForegroundColor DarkGray
    Write-Host ""
} else {
    Write-Host "Windows Defender is not the active antivirus; Avast needs the UI step."
    Write-Host ""
}

if ($args -contains '-OpenAvast' -or $args -contains '--open-avast') {
    $avast = Join-Path $env:ProgramFiles 'Avast Software\Avast\AvastUI.exe'
    if (Test-Path $avast) {
        Start-Process -FilePath $avast | Out-Null
        Write-Host "Opened Avast. Use Menu > Settings > General > Exceptions."
    } else {
        Write-Host "AvastUI.exe was not found at $avast"
    }
}
