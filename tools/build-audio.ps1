# Build the optional Windows short-sound module. No DFHack installation needed.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory,[string]$Zig=$env:AW_ZIG)
$ErrorActionPreference='Stop'
if (!$Zig) { $Zig='zig' }
$cc=(Get-Command -Name $Zig -CommandType Application -ErrorAction Stop).Source
if ((& $cc version) -cne '0.13.0') { throw 'Use Zig 0.13.0 for the reviewed audio build' }
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$target=Join-Path $dir 'aw-audio.dll'
if (Test-Path -LiteralPath $target) { throw "Audio output exists at $target" }
[void][IO.Directory]::CreateDirectory($dir)
$src=Join-Path (Split-Path -Parent $PSScriptRoot) 'native/audio/aw-audio.c'
& $cc cc -target x86_64-windows-gnu -std=c11 -O2 -Wall -Wextra -Werror -s -shared $src -lole32 -lkernel32 -o $target
if ($LASTEXITCODE) { throw 'Audio build failed' }
# Zig 0.13's Windows linker stamps the current time in the COFF header.
# Only normalize our newly built unsigned file, before hashing and packaging.
$bytes=[IO.File]::ReadAllBytes($target)
$pe=[BitConverter]::ToInt32($bytes,60)
if ($pe -lt 64 -or $pe+24 -gt $bytes.Length -or [BitConverter]::ToUInt32($bytes,$pe) -ne 0x4550 -or
    [BitConverter]::ToUInt16($bytes,$pe+4) -ne 0x8664) { throw 'Expected a Windows x64 audio DLL' }
[Array]::Clear($bytes,$pe+8,4)
[IO.File]::WriteAllBytes($target,$bytes)
(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
