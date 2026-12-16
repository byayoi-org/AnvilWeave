# Standalone optional component for DFHack's Windows x64 Lua 5.3 runtime.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory,[string]$Zig=$env:AW_ZIG)
$ErrorActionPreference='Stop'
if (!$Zig) { $Zig='zig' }
$compiler=(Get-Command -Name $Zig -CommandType Application -ErrorAction Stop).Source
if ((& $compiler version) -cne '0.13.0') { throw 'Use Zig 0.13.0 for the reviewed relay build' }
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$target=Join-Path $dir 'awrelay.dll'
if (Test-Path -LiteralPath $target) { throw "Relay output exists at $target" }
[void][IO.Directory]::CreateDirectory($dir)
$src=Join-Path (Split-Path -Parent $PSScriptRoot) 'native/relay/awrelay.zig'
$stage=Join-Path $dir ('.relay-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $stage
try {
    $output=Join-Path $stage 'awrelay.dll'
    & $compiler build-lib $src -target x86_64-windows-gnu -O ReleaseSafe -dynamic -fstrip -lkernel32 -ladvapi32 "-femit-bin=$output"
    if ($LASTEXITCODE) { throw 'Relay build failed' }
    [IO.File]::Copy($output,$target,$false)
} finally {
    $folder=Get-Item -LiteralPath $stage -Force
    if ($folder.FullName -ne [IO.Path]::GetFullPath($stage) -or
        $folder.Parent.FullName -ne (Get-Item -LiteralPath $dir -Force).FullName -or
        ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw "Unexpected build directory $stage"}
    Remove-Item -LiteralPath $folder.FullName -Recurse -Force
}
# Normalize the COFF timestamp of our own newly compiled, unsigned DLL.
$bytes=[IO.File]::ReadAllBytes($target)
$pe=[BitConverter]::ToInt32($bytes,60)
if ($pe -lt 64 -or $pe+24 -gt $bytes.Length -or [BitConverter]::ToUInt32($bytes,$pe) -ne 0x4550 -or
    [BitConverter]::ToUInt16($bytes,$pe+4) -ne 0x8664) { throw 'Expected a Windows x64 relay DLL' }
[Array]::Clear($bytes,$pe+8,4)
[IO.File]::WriteAllBytes($target,$bytes)
(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
