$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$failed = $false

Write-Host "Parsing PowerShell..."
$scripts = @(Get-ChildItem -Path $root -Recurse -Filter '*.ps1' |
    Where-Object { $_.FullName -notmatch '\\work\\' })
foreach ($script in $scripts) {
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $script.FullName,
        [ref]$null,
        [ref]$errors
    )
    if ($errors -and $errors.Count -gt 0) {
        $failed = $true
        Write-Host "  FAIL $($script.FullName)"
        $errors | ForEach-Object { Write-Host "       $($_.Message)" }
    } else {
        Write-Host "  ok   $($script.Name)"
    }
}

Write-Host "Checking patch series..."
$patches = @(Get-ChildItem -Path (Join-Path $root 'patches') -Filter '*.patch' | Sort-Object Name)
if ($patches.Count -lt 2) {
    Write-Host "  FAIL expected at least two patches"
    $failed = $true
}
foreach ($patch in $patches) {
    $lines = Get-Content -LiteralPath $patch.FullName -TotalCount 5
    $hasHeader = $lines | Where-Object { $_ -match '^diff --git ' }
    if (-not $hasHeader) {
        Write-Host "  FAIL $($patch.Name): no git diff header"
        $failed = $true
    } else {
        Write-Host "  ok   $($patch.Name)"
    }
}

if (Test-Path (Join-Path $root 'pin.txt')) {
    $pin = (Get-Content -LiteralPath (Join-Path $root 'pin.txt') -Raw).Trim()
    if ($pin -notmatch '^(\d+\.\d+\.\d+|latest)$') {
        Write-Host "  FAIL pin.txt is neither latest nor X.Y.Z"
        $failed = $true
    } else {
        Write-Host "  ok   pin.txt ($pin)"
    }
} else {
    Write-Host "  FAIL pin.txt missing"
    $failed = $true
}

if ($failed) {
    exit 1
}
Write-Host "All checks passed."
