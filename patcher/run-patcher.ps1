$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

# Parse both -flag and --flag. A normal PowerShell param block rejects the
# GNU-style double dash the Update button and the docs use.
$Latest = $false
$Version = ''
$BuildOnly = $false
$NoLaunch = $false
$Clean = $false
$DryRun = $false
$Jobs = 4
for ($i = 0; $i -lt $args.Count; $i++) {
    $arg = [string]$args[$i]
    switch -Regex ($arg) {
        '^--?latest$' { $Latest = $true; continue }
        '^--?version$' {
            $i++
            if ($i -ge $args.Count) { throw '--version needs a tag such as 0.6.7' }
            $Version = [string]$args[$i]
            continue
        }
        '^--?build-only$' { $BuildOnly = $true; continue }
        '^--?no-launch$' { $NoLaunch = $true; continue }
        '^--?clean$' { $Clean = $true; continue }
        '^--?dry-run$' { $DryRun = $true; continue }
        '^--?jobs$' {
            $i++
            if ($i -ge $args.Count) { throw '--jobs needs a number' }
            $Jobs = [int]$args[$i]
            continue
        }
        '^--?help$|^-\?$' {
            Write-Host 'usage: run-patcher.ps1 [--latest | --version X.Y.Z] [--build-only] [--no-launch] [--clean] [--dry-run] [--jobs N] (default 4)'
            exit 0
        }
        default { throw "unknown argument: $arg" }
    }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$pinRoot = if (Test-Path (Join-Path $repoRoot 'pin.txt')) {
    $repoRoot
} else {
    $PSScriptRoot
}
. (Join-Path $PSScriptRoot 'lib.ps1')

Write-Host ""
Write-Host "ThinkTerm mouse-cell patcher" -ForegroundColor White
Write-Host ""

if ($Clean) {
    Clear-Work
}

if (-not $Version) {
    $Version = Get-PinnedVersion -RepoRoot $pinRoot
}
$tag = Resolve-Tag -Requested $Version -Latest:$Latest
Write-Host "Target: $tag"
Show-AvReminder

if ($DryRun) {
    Ensure-Checkout -Tag $tag
    Invoke-PatchSeries
    Write-Step "Dry run complete: patches apply to $tag"
    exit 0
}

Ensure-Checkout -Tag $tag
Invoke-PatchSeries
$binary = Invoke-Build -Jobs $Jobs

if ($BuildOnly) {
    Write-Host ""
    Write-Host "Build only: $binary" -ForegroundColor Green
    exit 0
}

$installDir = Find-InstallDir
Install-Patcher -SourceRoot $repoRoot
Install-Gui -Binary $binary -InstallDir $installDir -NoLaunch:$NoLaunch
Write-State -Tag $tag -Binary $binary -InstallDir $installDir

Write-Host ""
Write-Host "Done: ThinkTerm $tag patched and installed at $installDir" -ForegroundColor Green
if (-not $NoLaunch) {
    Write-Host "Sessions in the mux server were left running."
}
exit 0
