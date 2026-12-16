# Build a standalone procedural-generation experiment. No DFHack files or
# nonstandard Lua loaders are needed at runtime.
[CmdletBinding()]
param([string]$OutputDirectory)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'sdk/Archive.ps1')
if (!$OutputDirectory) { $OutputDirectory=Join-Path $root 'dist' }
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
[void][IO.Directory]::CreateDirectory($dest)
Assert-AnvilPath $dest $true
$source=Join-Path $root 'experimental/worldgen'
$modules=Join-Path $root 'mod/anvilweave/scripts_modinstalled/internal/anvilweave'
$info=Join-Path $source 'info.txt'
$version=Read-AnvilField $info '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'displayed version'
$code=[IO.File]::ReadAllText((Join-Path $source 'init.lua.in'))
if (!$code.Contains("local version='$version'")) { throw 'Worldgen API and package versions must agree' }
foreach ($name in 'versions','claims') {
    $file=Join-Path $modules "$name.lua"
    Assert-AnvilPath $file $false
    $module=[IO.File]::ReadAllText($file)
    if ($module -match '\b(dfhack|reqscript|require|loadfile|dofile|package|io|os)\b') {
        throw "$name needs a host API. Review it before including it in vanilla Lua."
    }
    $token="-- INSERT $name"
    if (!$code.Contains($token)) { throw "Missing $token" }
    $code=$code.Replace($token,$module.TrimEnd())
}
$stage=Join-Path $dest ('.worldgen-'+[guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $stage) { throw 'Temporary directory already exists' }
try {
    $null=New-Item -ItemType Directory -Path "$stage/scripts" -Force
    Copy-Item -LiteralPath $info -Destination $stage
    Copy-Item -LiteralPath "$source/README.md" -Destination $stage
    Copy-Item -LiteralPath "$root/LICENSE" -Destination $stage
    [IO.File]::WriteAllText("$stage/scripts/init.lua",($code -replace '\r\n',([string][char]10)),[Text.UTF8Encoding]::new($false))
    $package=@{Name='anvilweave-worldgen';Source=$stage;Paths=@('LICENSE','README.md','info.txt','scripts/init.lua')}
    Publish-AnvilArchive $package (Join-Path $dest "anvilweave-worldgen-$version.zip")
} finally {
    if (Test-Path -LiteralPath $stage) {
        Assert-AnvilPath $stage $true
        $resolved=(Get-Item -LiteralPath $stage).FullName
        if ([IO.Path]::GetDirectoryName($resolved) -cne (Get-Item -LiteralPath $dest).FullName.TrimEnd('\','/') -or
                [IO.Path]::GetFileName($resolved) -cnotmatch '^\.worldgen-[0-9a-f]{32}$') { throw 'Unexpected staging path' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
