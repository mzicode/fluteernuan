# Copies the LGPL FFmpeg tools next to customer.exe.
# The app shells out to this separate executable to turn BMP/HEIC and
# MKV/WMV/FLV/MPEG into JPEG or H.264 MP4. It is not linked into the app.
param(
    [Parameter(Mandatory = $true)]
    [string]$ReleaseDir
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if (-not (Test-Path -LiteralPath $ReleaseDir)) {
    throw "Release directory does not exist: $ReleaseDir"
}

$ffmpeg = Join-Path $ReleaseDir 'ffmpeg.exe'
$ffprobe = Join-Path $ReleaseDir 'ffprobe.exe'
if ((Test-Path -LiteralPath $ffmpeg) -and (Test-Path -LiteralPath $ffprobe)) {
    Write-Host "FFmpeg already present in $ReleaseDir"
    exit 0
}

$url = 'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-n7.1-latest-win64-lgpl.zip'
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("nuanlin-ffmpeg-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null
try {
    $zip = Join-Path $tempRoot 'ffmpeg.zip'
    Write-Host "Downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    $unzipped = Join-Path $tempRoot 'unzipped'
    Expand-Archive -LiteralPath $zip -DestinationPath $unzipped -Force
    $found = Get-ChildItem -Path $unzipped -Recurse -Filter 'ffmpeg.exe' | Select-Object -First 1
    if (-not $found) { throw 'ffmpeg.exe was not found in the FFmpeg archive' }
    $probe = Join-Path $found.DirectoryName 'ffprobe.exe'
    if (-not (Test-Path -LiteralPath $probe)) { throw 'ffprobe.exe was not found next to ffmpeg.exe' }
    Copy-Item -LiteralPath $found.FullName -Destination $ffmpeg -Force
    Copy-Item -LiteralPath $probe -Destination $ffprobe -Force
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$encoders = & $ffmpeg -hide_banner -encoders
if ($encoders -notmatch 'h264_mf') {
    throw 'Bundled ffmpeg.exe does not provide the h264_mf encoder'
}
Write-Host "Staged $ffmpeg"
Get-Item -LiteralPath $ffmpeg, $ffprobe | Format-List FullName, Length
