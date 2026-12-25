#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$Lua = 'lua',
    [switch]$UsePython
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Push-Location -LiteralPath $PSScriptRoot
try {
    $entry = 'reframework/autorun/HornTint.lua'
    $scriptText = Get-Content -LiteralPath $entry -Raw -Encoding utf8
    if ($scriptText -notmatch '(?m)^local VERSION = "(\d+\.\d+\.\d+)"') {
        throw 'Missing semantic VERSION in HornTint.lua'
    }
    $version = $Matches[1]
    $readme = Get-Content -LiteralPath 'README.md' -Raw -Encoding utf8
    if (-not $readme.StartsWith("# Horn Tint $version", [StringComparison]::Ordinal)) {
        throw 'Update the README heading to match VERSION.'
    }
    if ($scriptText -match '(?i)HornTint_debug|\bdiag\b|\bpreview\b|log\.(debug|info|warn|error)\s*\(|保存诊断|半程显示测试') {
        throw 'Remove development instrumentation before packaging.'
    }

    if ($UsePython) {
        & py -3 -X utf8 -c 'from lupa.lua54 import LuaRuntime; LuaRuntime().execute("dofile([[tests/run.lua]])")'
    } else {
        & $Lua 'tests/run.lua'
    }
    if ($LASTEXITCODE -ne 0) { throw 'Lua tests failed.' }

    # A strict allowlist keeps saves, local settings and work files out of both archives.
    $release = @(
        $entry
        'reframework/fonts/HornTint/SourceHanSansCN-Medium.otf'
        'reframework/fonts/HornTint/LICENSE.txt'
        'README.md'
    )
    $source = $release + @('build.ps1','tests/run.lua')
    $dist = Join-Path $PSScriptRoot 'dist'
    New-Item -ItemType Directory -Path $dist -Force | Out-Null

    function Write-HornTintArchive([string]$Name, [string[]]$Files) {
        $target = Join-Path $dist $Name
        $stream = [System.IO.MemoryStream]::new()
        try {
            $zip = [System.IO.Compression.ZipArchive]::new($stream,'Create',$true)
            try {
                foreach ($file in $Files) {
                    $item = $zip.CreateEntry($file,[System.IO.Compression.CompressionLevel]::Optimal)
                    $item.LastWriteTime = [DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
                    $writer = $item.Open()
                    try { $writer.Write([System.IO.File]::ReadAllBytes((Join-Path $PSScriptRoot $file))) }
                    finally { $writer.Dispose() }
                }
            } finally { $zip.Dispose() }
            $stream.Position = 0
            $check = [System.IO.Compression.ZipArchive]::new($stream,'Read',$true)
            try {
                if ($check.Entries.Count -ne $Files.Count) { throw 'Unexpected ZIP entries.' }
                foreach ($file in $Files) {
                    $inputStream = $check.GetEntry($file).Open()
                    try { $digest = (Get-FileHash -InputStream $inputStream -Algorithm SHA256).Hash }
                    finally { $inputStream.Dispose() }
                    if ($digest -ne (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash) {
                        throw "ZIP verification failed for $file"
                    }
                }
            } finally { $check.Dispose() }
            [System.IO.File]::WriteAllBytes($target,$stream.ToArray())
            Write-Output "Verified $Name ($($Files.Count) files)"
        } finally { $stream.Dispose() }
    }
    Write-HornTintArchive "HornTint-$version.zip" $release
    Write-HornTintArchive "HornTint-$version-source.zip" $source
} finally {
    Pop-Location
}
