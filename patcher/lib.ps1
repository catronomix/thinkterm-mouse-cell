$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$script:RepoUrl = 'https://github.com/RoversX/ThinkTerm.git'
$script:PatcherRoot = Join-Path $env:LOCALAPPDATA 'ThinkTerm\patcher'
$script:WorkRoot = Join-Path $script:PatcherRoot 'work'
$script:Src = Join-Path $script:WorkRoot 'src'
$script:Target = Join-Path $script:WorkRoot 'target'
$script:StatePath = Join-Path $script:PatcherRoot 'state.json'
$script:LogPath = Join-Path $script:WorkRoot 'patcher.log'

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Note {
    param([string]$Message)
    Write-Host "    $Message" -ForegroundColor DarkGray
}

function Show-AvReminder {
    $avast = Get-Service -Name 'AvastSvc' -ErrorAction SilentlyContinue
    if ($avast) {
        Write-Note "Avast detected: if this build stalls or the new GUI vanishes, add exceptions for $script:PatcherRoot and the installed thinkterm-gui.exe (scripts/allow-av.ps1)."
    }
}

function Add-Log {
    param([string]$Message)
    $line = "{0} {1}" -f (Get-Date).ToString('s'), $Message
    $dir = Split-Path -Parent $script:LogPath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    Add-Content -LiteralPath $script:LogPath -Value $line
}

function Invoke-Git {
    param([string[]]$Arguments)
    & git @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed with exit code $LASTEXITCODE"
    }
}

function Get-PinnedVersion {
    param([string]$RepoRoot)
    $pin = Join-Path $RepoRoot 'pin.txt'
    if (-not (Test-Path $pin)) { return 'latest' }
    $value = (Get-Content -LiteralPath $pin -Raw).Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { return 'latest' }
    return $value
}

function Get-LatestTag {
    Write-Step "Looking up the latest official ThinkTerm tag"
    $raw = & git ls-remote --tags --refs $script:RepoUrl 'refs/tags/*' 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git ls-remote failed: $($raw -join ' ')"
    }
    $versions = @()
    foreach ($line in $raw) {
        if ($line -notmatch '^refs/tags/(\d+\.\d+\.\d+)$') {
            $text = [string]$line
            if ($text -match 'refs/tags/(\d+\.\d+\.\d+)$') {
                $versions += [version]$Matches[1]
            }
        } else {
            $versions += [version]$Matches[1]
        }
    }
    if ($versions.Count -eq 0) { throw 'no numeric release tags found' }
    $latest = ($versions | Sort-Object | Select-Object -Last 1).ToString()
    Write-Note "latest tag: $latest"
    return $latest
}

function Resolve-Tag {
    param([string]$Requested, [switch]$Latest)
    if ($Latest -or $Requested -eq 'latest' -or [string]::IsNullOrWhiteSpace($Requested)) {
        return Get-LatestTag
    }
    $tag = $Requested.Trim()
    if ($tag -notmatch '^\d+\.\d+\.\d+$') {
        throw "version must look like 0.6.7 (got '$tag')"
    }
    return $tag
}

function Clear-Work {
    if (Test-Path $script:WorkRoot) {
        Write-Step "Removing $script:WorkRoot"
        Remove-Item -LiteralPath $script:WorkRoot -Recurse -Force
    }
}

function Ensure-Checkout {
    param([string]$Tag)
    New-Item -ItemType Directory -Force $script:WorkRoot | Out-Null
    if (-not (Test-Path (Join-Path $script:Src '.git'))) {
        if (Test-Path $script:Src) {
            Remove-Item -LiteralPath $script:Src -Recurse -Force
        }
        Write-Step "Cloning ThinkTerm $Tag"
        & git clone --depth 1 --branch $Tag --recurse-submodules --shallow-submodules `
            $script:RepoUrl $script:Src
        if ($LASTEXITCODE -ne 0) {
            throw "git clone failed for tag $Tag"
        }
    } else {
        Write-Step "Fetching ThinkTerm $Tag"
        Invoke-Git @('-C', $script:Src, 'fetch', '--depth', '1', 'origin', 'tag', $Tag)
        Invoke-Git @('-C', $script:Src, 'checkout', '-f', 'FETCH_HEAD')
        Invoke-Git @('-C', $script:Src, 'reset', '--hard')
        Invoke-Git @('-C', $script:Src, 'clean', '-fdx')
        Invoke-Git @('-C', $script:Src, 'submodule', 'sync', '--recursive')
        Invoke-Git @('-C', $script:Src, 'submodule', 'update', '--init', '--recursive', '--depth', '1')
    }
    $head = (& git -C $script:Src rev-parse HEAD).Trim()
    Write-Note "HEAD $head"
    Add-Log "checkout $Tag at $head"
}

function Get-PatchDir {
    $local = Join-Path $PSScriptRoot 'patches'
    if (Test-Path $local) { return $local }
    return Join-Path (Split-Path -Parent $PSScriptRoot) 'patches'
}

function Invoke-PatchSeries {
    $patchDir = Get-PatchDir
    if (-not (Test-Path $patchDir)) {
        throw "no patches directory at $patchDir"
    }
    $patches = @(Get-ChildItem -LiteralPath $patchDir -Filter '*.patch' | Sort-Object Name)
    if ($patches.Count -eq 0) {
        throw "no .patch files in $patchDir"
    }
    foreach ($patch in $patches) {
        Write-Step "Applying $($patch.Name)"
        & git -C $script:Src apply --check --whitespace=nowarn $patch.FullName
        if ($LASTEXITCODE -ne 0) {
            Write-Note "plain apply failed; trying three-way merge"
            & git -C $script:Src apply --3way --check --whitespace=nowarn $patch.FullName
            if ($LASTEXITCODE -ne 0) {
                throw "patch $($patch.Name) no longer applies to this tag. Update the patch series for the new upstream context."
            }
        }
        & git -C $script:Src apply --whitespace=nowarn $patch.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "failed to apply $($patch.Name)"
        }
        Add-Log "applied $($patch.Name)"
    }
}

function Add-BuildToolsToPath {
    # The official Windows build is MSVC + Strawberry Perl. openssl-src needs a
    # native Perl; the trimmed Perl in Git for Windows is not enough.
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Strawberry\perl\bin'),
        (Join-Path $env:USERPROFILE '.local\strawberry-perl\perl\bin')
    )
    if (-not (Get-Command perl -ErrorAction SilentlyContinue)) {
        foreach ($candidate in $candidates) {
            if (Test-Path (Join-Path $candidate 'perl.exe')) {
                $env:PATH = "$candidate;$env:PATH"
                Write-Note "using Perl from $candidate"
                break
            }
        }
    }
    if (-not (Get-Command perl -ErrorAction SilentlyContinue)) {
        throw 'Strawberry Perl was not found. Install it, or unpack the portable build at %USERPROFILE%\.local\strawberry-perl.'
    }
}

function Get-CargoInvocation {
    if (-not (Get-Command rustup -ErrorAction SilentlyContinue)) {
        return @('cargo')
    }
    $toolchain = 'stable-x86_64-pc-windows-msvc'
    $installed = & rustup toolchain list 2>$null
    if ($LASTEXITCODE -eq 0 -and ($installed | Where-Object { $_ -like "$toolchain*" })) {
        return @('cargo', "+$toolchain")
    }
    return @('cargo')
}

function Invoke-Build {
    param([int]$Jobs)
    if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
        throw 'cargo was not found on PATH. Install Rust (rustup) first.'
    }
    Add-BuildToolsToPath
    New-Item -ItemType Directory -Force $script:Target | Out-Null
    $drive = (Get-Item $script:Target).PSDrive
    # An incremental build needs far less than the first one. Refuse only
    # when there is not enough room for relinking and a fresh artifact.
    $need = if (Test-Path (Join-Path $script:Target 'release\thinkterm-gui.exe')) {
        4GB
    } else {
        8GB
    }
    if ($drive.Free -lt $need) {
        throw "not enough free space on $($drive.Name): need about $([math]::Round($need / 1GB, 0)) GB, have $([math]::Round($drive.Free / 1GB, 1)) GB"
    }
    $oldTarget = $env:CARGO_TARGET_DIR
    $env:CARGO_TARGET_DIR = $script:Target
    Push-Location $script:Src
    try {
        $cargo = Get-CargoInvocation
        $exe = $cargo[0]
        $prefix = @()
        if ($cargo.Count -gt 1) { $prefix = $cargo[1..($cargo.Count - 1)] }
        $args = $prefix + @('build', '--release', '--locked', '-p', 'wezterm-gui')
        if ($Jobs -gt 0) { $args += @('--jobs', [string]$Jobs) }
        Write-Step "Building wezterm-gui (this can take a while)"
        Write-Note "log: $script:LogPath"
        # Cargo writes progress to stderr. With ErrorActionPreference=Stop,
        # PowerShell turns the first progress line into a terminating error.
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $exe @args 2>&1 |
                Tee-Object -FilePath $script:LogPath -Append |
                Out-Host
        } finally {
            $ErrorActionPreference = $oldEap
        }
        if ($LASTEXITCODE -ne 0) {
            throw "cargo build failed; see $script:LogPath"
        }
    } finally {
        Pop-Location
        $env:CARGO_TARGET_DIR = $oldTarget
    }
    $binary = Join-Path $script:Target 'release\thinkterm-gui.exe'
    if (-not (Test-Path $binary)) {
        throw "build finished but $binary is missing"
    }
    Write-Note "built $binary"
    Add-Log "built $binary"
    return [string]$binary
}

function Find-InstallDir {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'ThinkTerm'),
        (Join-Path ${env:ProgramFiles(x86)} 'ThinkTerm'),
        (Join-Path $env:LOCALAPPDATA 'Programs\ThinkTerm')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path (Join-Path $candidate 'thinkterm-gui.exe'))) {
            return (Resolve-Path $candidate).Path
        }
    }
    $cmd = Get-Command thinkterm.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) {
        return (Split-Path -Parent $cmd.Source)
    }
    throw 'could not find the ThinkTerm install directory'
}

function Stop-Gui {
    param([string]$InstallDir)
    $exe = Join-Path $InstallDir 'thinkterm-gui.exe'
    $procs = @(Get-Process -Name 'thinkterm-gui' -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { return }
    Write-Step "Closing ThinkTerm"
    foreach ($proc in $procs) {
        try {
            if ($proc.MainWindowHandle -ne 0) {
                [void]$proc.CloseMainWindow()
            }
        } catch {
            # A process that vanished between enumeration and close is fine.
        }
    }
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 250
        $procs = @(Get-Process -Name 'thinkterm-gui' -ErrorAction SilentlyContinue)
        if ($procs.Count -eq 0) { return }
    }
    Write-Note "GUI did not exit cleanly; stopping it"
    Get-Process -Name 'thinkterm-gui' -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 750
}

function Copy-FileElevated {
    param([string]$Source, [string]$Destination)
    try {
        Copy-Item -LiteralPath $Source -Destination $Destination -Force
        return
    } catch [System.UnauthorizedAccessException] {
        Write-Note 'elevation required for the install directory'
    } catch [System.IO.IOException] {
        if (-not (Test-Path $Destination)) { throw }
        Write-Note 'destination is locked; elevation required'
    }
    $command = "Copy-Item -LiteralPath '$($Source.Replace("'", "''"))' -Destination '$($Destination.Replace("'", "''"))' -Force"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
    $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -PassThru `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded)
    if ($proc.ExitCode -ne 0) {
        throw "elevated copy failed with exit code $($proc.ExitCode)"
    }
}

function Install-Gui {
    param([string]$Binary, [string]$InstallDir, [switch]$NoLaunch)
    $dest = Join-Path $InstallDir 'thinkterm-gui.exe'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupDir = Join-Path $script:PatcherRoot "backups\$stamp"
    New-Item -ItemType Directory -Force $backupDir | Out-Null
    Write-Step "Backing up the current GUI"
    Copy-Item -LiteralPath $dest -Destination (Join-Path $backupDir 'thinkterm-gui.exe') -Force
    Write-Note "backup: $backupDir"

    Stop-Gui -InstallDir $InstallDir
    Write-Step "Installing the patched GUI"
    Copy-FileElevated -Source $Binary -Destination $dest
    $sourceHash = (Get-FileHash -LiteralPath $Binary -Algorithm SHA256).Hash
    $destHash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
    if ($sourceHash -ne $destHash) {
        throw "copy verification failed: $dest does not match $Binary"
    }
    Write-Note "installed $dest"
    Add-Log "installed $dest from $Binary"

    if (-not $NoLaunch) {
        Write-Step "Relaunching ThinkTerm"
        $launched = Start-Process -FilePath $dest -PassThru
        Start-Sleep -Seconds 3
        $launched.Refresh()
        if ($launched.HasExited) {
            # A quick exit right after the old GUI lets go is usually the
            # single-instance handoff losing the race, not a crash.
            Write-Note "first launch exited; retrying once"
            Start-Sleep -Seconds 2
            Start-Process -FilePath $dest | Out-Null
        }
    }
}

function Install-Patcher {
    param([string]$SourceRoot)
    $dest = (New-Item -ItemType Directory -Force $script:PatcherRoot).FullName
    $sourcePatcher = Join-Path $SourceRoot 'patcher'
    if (-not (Test-Path $sourcePatcher)) { return }
    $sourcePatcher = (Resolve-Path $sourcePatcher).Path
    if ($sourcePatcher -ne $dest) {
        Write-Step "Installing the patcher for the Update button"
        Copy-Item -Path (Join-Path $sourcePatcher '*') -Destination $dest -Recurse -Force
    }
    $sourcePatches = Join-Path $SourceRoot 'patches'
    if (Test-Path $sourcePatches) {
        $destPatches = Join-Path $dest 'patches'
        New-Item -ItemType Directory -Force $destPatches | Out-Null
        Copy-Item -Path (Join-Path $sourcePatches '*') -Destination $destPatches -Recurse -Force
    }
    $sourcePin = Join-Path $SourceRoot 'pin.txt'
    if (Test-Path $sourcePin) {
        Copy-Item -LiteralPath $sourcePin -Destination $dest -Force
    }
    $avScript = Join-Path $SourceRoot 'scripts\allow-av.ps1'
    if (Test-Path $avScript) {
        Copy-Item -LiteralPath $avScript -Destination (Join-Path $dest 'allow-av.ps1') -Force
    }
    Write-Note "patcher: $dest"
}

function Write-State {
    param([string]$Tag, [string]$Binary, [string]$InstallDir)
    $state = [ordered]@{
        tag = $Tag
        binary = $Binary
        install_dir = $InstallDir
        installed_at = (Get-Date).ToString('o')
    }
    $dir = Split-Path -Parent $script:StatePath
    New-Item -ItemType Directory -Force $dir | Out-Null
    $state | ConvertTo-Json | Set-Content -LiteralPath $script:StatePath -Encoding UTF8
}
