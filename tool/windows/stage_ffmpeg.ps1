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

# The "latest" release is rebuilt daily and its asset names carry the FFmpeg
# version, so a hard-coded name goes stale as soon as a release branch is
# dropped (n7.1 is no longer built). Ask the GitHub API for the oldest release
# branch that is still built and fall back to the master build, whose asset
# name never changes, when the API cannot be reached.
function Resolve-FfmpegDownloadUrl {
    $releaseApi = 'https://api.github.com/repos/FFmpeg-Builds/FFmpeg-Builds/releases/tags/latest'
    $masterBuild = 'https://github.com/FFmpeg-Builds/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-lgpl.zip'
    $releaseAsset = '^ffmpeg-n(\d+(?:\.\d+)+)-latest-win64-lgpl-(?:\d+(?:\.\d+)+)\.zip$'
    try {
        $release = Invoke-RestMethod -Uri $releaseApi -Headers @{ 'User-Agent' = 'nuanlin-windows-release' } -TimeoutSec 60
        $candidates = @(
            foreach ($asset in $release.assets) {
                if ($asset.name -match $releaseAsset) {
                    [pscustomobject]@{
                        Version = [version]($Matches[1])
                        Url     = $asset.browser_download_url
                    }
                }
            }
        )
        if ($candidates.Count -gt 0) {
            $chosen = $candidates | Sort-Object -Property Version | Select-Object -First 1
            Write-Host "FFmpeg release build $($chosen.Version)"
            return $chosen.Url
        }
        Write-Warning 'No release-branch win64 LGPL FFmpeg asset was listed; using the master build'
    } catch {
        Write-Warning "Could not list the FFmpeg-Builds assets ($($_.Exception.Message)); using the master build"
    }
    return $masterBuild
}

$url = Resolve-FfmpegDownloadUrl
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
# `-match` filters the output lines; `-notmatch` would be true whenever any
# line lacks h264_mf, which is always the case in the encoder listing.
if (-not ($encoders -match 'h264_mf')) {
    throw 'Bundled ffmpeg.exe does not provide the h264_mf encoder'
}
Write-Host "Staged $ffmpeg"
Get-Item -LiteralPath $ffmpeg, $ffprobe | Format-List FullName, Length
