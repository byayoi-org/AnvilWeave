#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Zig,[Parameter(Mandatory)][string]$MinHook,
      [Parameter(Mandatory)][string]$Out,[switch]$Probe)
$ErrorActionPreference='Stop'
if((& $Zig version) -ne '0.13.0'){throw 'Use Zig 0.13.0'}
$files=@("$PSScriptRoot/native/map.c")+@('buffer.c','hook.c','trampoline.c','hde/hde64.c'|ForEach-Object{"$MinHook/src/$_"})
$opts=@('-target','x86_64-windows-gnu','-std=c11','-O2','-Wall','-Wextra','-Wno-unused-parameter','-I',"$MinHook/include",'-shared','-s')
if($Probe){$opts+='-DAW_PIXEL_QA'}
& $Zig cc @opts @files -o $Out -lkernel32
if($LASTEXITCODE){throw 'Build failed'}
# Normalize Zig's PE timestamp for reproducible hashes.
$data=[IO.File]::ReadAllBytes($Out)
$pe=[BitConverter]::ToInt32($data,60)
if ($pe -lt 64 -or $pe+24 -gt $data.Length -or [BitConverter]::ToUInt32($data,$pe) -ne 0x4550 -or
    [BitConverter]::ToUInt16($data,$pe+4) -ne 0x8664) {throw 'Expected x64 DLL'}
[Array]::Clear($data,$pe+8,4)
[IO.File]::WriteAllBytes($Out,$data)
(Get-FileHash -LiteralPath $Out).Hash.ToLowerInvariant()
