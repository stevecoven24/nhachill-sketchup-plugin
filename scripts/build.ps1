param(
  [string]$Version = "0.6.1"
)

$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $projectRoot "src"
$distRoot = Join-Path $projectRoot "dist"
$loader = Join-Path $sourceRoot "nhachill_studio.rb"
$pluginDirectory = Join-Path $sourceRoot "nhachill_studio"
$temporaryZip = Join-Path $distRoot "Nhachill_Studio_v$Version.zip"
$outputRbz = Join-Path $distRoot "Nhachill_Studio_v$Version.rbz"

if (-not (Test-Path -LiteralPath $loader -PathType Leaf)) {
  throw "Không tìm thấy loader: $loader"
}
if (-not (Test-Path -LiteralPath $pluginDirectory -PathType Container)) {
  throw "Không tìm thấy thư mục plugin: $pluginDirectory"
}

New-Item -ItemType Directory -Force -Path $distRoot | Out-Null
if (Test-Path -LiteralPath $temporaryZip) {
  Remove-Item -LiteralPath $temporaryZip -Force
}
if (Test-Path -LiteralPath $outputRbz) {
  Remove-Item -LiteralPath $outputRbz -Force
}

Compress-Archive `
  -Path $loader, $pluginDirectory `
  -DestinationPath $temporaryZip `
  -CompressionLevel Optimal

Move-Item -LiteralPath $temporaryZip -Destination $outputRbz

$hash = Get-FileHash -LiteralPath $outputRbz -Algorithm SHA256
Write-Host "Đã tạo: $outputRbz"
Write-Host "SHA256: $($hash.Hash)"
