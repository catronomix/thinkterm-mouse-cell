$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist "thinkterm-mouse-cell-$version"
$zip = Join-Path $dist "thinkterm-mouse-cell-$version.zip"
$sum = "$zip.sha256"

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check.ps1')
if ($LASTEXITCODE -ne 0) {
    throw 'project checks failed'
}

if (Test-Path $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
if (Test-Path $zip) { Remove-Item -LiteralPath $zip -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

$files = @('README.md', 'DESIGN.md', 'AGENTS.md', 'CONTRIBUTING.md', 'LICENSE', 'VERSION', 'pin.txt')
foreach ($name in $files) {
    Copy-Item -LiteralPath (Join-Path $root $name) -Destination $stage
}
foreach ($name in @('patcher', 'patches', 'scripts')) {
    Copy-Item -LiteralPath (Join-Path $root $name) -Destination $stage -Recurse
}

Compress-Archive -LiteralPath $stage -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
"$hash  $(Split-Path -Leaf $zip)" | Set-Content -LiteralPath $sum -Encoding ascii
Remove-Item -LiteralPath $stage -Recurse -Force

Write-Host ""
Write-Host "Package: $zip" -ForegroundColor Green
Get-Item $zip | Select-Object FullName, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 2) } }
Write-Host "SHA256: $hash"
Write-Host "Sums:   $sum"
