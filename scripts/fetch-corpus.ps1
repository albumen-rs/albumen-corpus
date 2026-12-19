<#
.Synopsis
   Downloads the corpus described by a manifest and verifies every file.
.Description
   Placeholder-grade: only exercised with a tiny synthetic manifest. Extend it
   (parallel downloads, resume, CSV quoting) when the manifest grows.
.Parameter Manifest
   Path to the manifest. Defaults to manifest.csv next to this repository.
.Parameter OutputDir
   Directory to write photos into. Defaults to photos.
.Example
   .\scripts\fetch-corpus.ps1
#>
[CmdletBinding()]
param(
    [string] $Manifest = (Join-Path (Split-Path -Parent $PSScriptRoot) 'manifest.csv'),
    [string] $OutputDir = 'photos'
)

$ErrorActionPreference = 'Stop'

function Fail([string] $Message) {
    Write-Error $Message
    exit 1
}

if (-not (Get-Command b3sum -ErrorAction SilentlyContinue)) {
    Fail 'b3sum is required: https://github.com/BLAKE3/BLAKE3'
}
if (-not (Test-Path -LiteralPath $Manifest -PathType Leaf)) {
    Fail "manifest not found: $Manifest"
}

$expectedHeader = 'filename, source_url, license, author, blake3, size, format, notes'
$lines = Get-Content -LiteralPath $Manifest
if ($lines.Count -eq 0 -or $lines[0] -ne $expectedHeader) {
    Fail "unexpected manifest header: $($lines[0])"
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("albumen-corpus-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

$ok = 0; $failed = 0; $skipped = 0

try {
    foreach ($line in $lines | Select-Object -Skip 1) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('#')) { continue }

        # Fields are separated by ", " (comma and space); trim the leading space.
        $fields = @($line.Split(',') | ForEach-Object { $_.TrimStart() })
        $filename = $fields[0]; $url = $fields[1]; $license = $fields[2]
        $expectedHash = $fields[4]; $size = $fields[5]; $format = $fields[6]

        if (-not $filename -or -not $url -or -not $license -or -not $expectedHash -or -not $size) {
            Write-Host "SKIP  incomplete row: $line"
            $skipped++
            continue
        }

        # Never write outside the output directory.
        if ($filename -match '[\\/]' -or $filename -eq '..' -or $filename -eq '.') {
            Write-Host "SKIP  unsafe filename: $filename"
            $skipped++
            continue
        }

        $dest = Join-Path $OutputDir $filename
        $part = Join-Path $tmp "$filename.part"

        try {
            Invoke-WebRequest -Uri $url -OutFile $part -UseBasicParsing
        } catch {
            Write-Host "FAIL  $filename download failed"
            $failed++
            continue
        }

        $actualHash = ((& b3sum $part) -split '\s+')[0]
        $actualSize = (Get-Item -LiteralPath $part).Length

        if ($actualHash -ne $expectedHash) {
            Write-Host "FAIL  $filename BLAKE3 mismatch (expected $expectedHash, got $actualHash)"
            $failed++
            continue
        }
        if ("$actualSize" -ne $size) {
            Write-Host "FAIL  $filename size mismatch (expected $size, got $actualSize)"
            $failed++
            continue
        }

        Move-Item -LiteralPath $part -Destination $dest -Force
        Write-Host "OK    $filename ($license, $format)"
        $ok++
    }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "done: $ok verified, $failed failed, $skipped skipped"
if ($failed -ne 0) { exit 1 }
