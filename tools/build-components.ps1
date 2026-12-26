# Build an alternative, complete Windows package. Never add binaries to the
# standard library, a live game installation or the standalone Lua SDK.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Mods,
    [string]$OutputDirectory,
    [string]$CoreDirectory,
    [switch]$VerifyOnly
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'sdk/Archive.ps1')
if (!$OutputDirectory) { $OutputDirectory=Join-Path $root 'dist' }
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$base=(Get-Item -LiteralPath $Mods).FullName
Assert-AnvilPath $base $true
$source=Join-Path $root 'mod/anvilweave'
$version=Read-AnvilField (Join-Path $source 'info.txt') '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'version'
$library='scripts_modinstalled/internal/anvilweave'
$catalog=Join-Path $source "$library/components.lua"
$profile='unit-renderer-v1'
$extras=[ordered]@{
    'dwarf-actions-renderer.dll'='dwarf-actions/scripts_modinstalled/internal/dwarf-actions'
    'dwarf-step-native.dll'='dwarf-walking/scripts_modinstalled/internal/dwarf-step'
    'LICENSE'='dwarf-actions'
    'MinHook-LICENSE.txt'='dwarf-actions'
}
$hashes=@{
    'LICENSE'='329b4a02eb6ae3512a9526ecd59f33945bdb7c52295ab98b4c78ea3bf1cb84ee'
    'MinHook-LICENSE.txt'='4f21f857550d7be854da6ea5f2da4e6775ca4e3fbb535e4f3d961c47d0bf3335'
}
$inputs=@{}
foreach ($file in $extras.Keys) {
    if ($file.EndsWith('.dll')) {
        $pattern="^\s*\['"+[regex]::Escape($file)+"'\]='([a-f0-9]{64})',\s*$"
        $hashes[$file]=Read-AnvilField $catalog $pattern $file
    }
    $parent=$base
    foreach ($segment in $extras[$file].Split('/')) {
        $parent=Join-Path $parent $segment
        Assert-AnvilPath $parent $true
    }
    $inputs[$file]=Join-Path $parent $file
    Assert-AnvilPath $inputs[$file] $false
    if ((Get-FileHash -LiteralPath $inputs[$file]).Hash -ne $hashes[$file]) {
        throw "Unreviewed component or notice: $file"
    }
}
# Verify the pure package against the strict source allowlist first.
if (!$CoreDirectory) { $CoreDirectory=Join-Path $root 'dist' }
& (Join-Path $PSScriptRoot 'build.ps1') -OutputDirectory $CoreDirectory -VerifyOnly | Out-Null
$pure=Join-Path $CoreDirectory "anvilweave-$version.zip"
if (!$VerifyOnly) { [void][IO.Directory]::CreateDirectory($dest) }
Assert-AnvilPath $dest $true
$fileName="anvilweave-$version-windows-x64.zip"
$target=Join-Path $dest $fileName
$stage=Join-Path $dest ('.components-'+[guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $stage) { throw 'Temporary directory already exists' }
try {
    [IO.Compression.ZipFile]::ExtractToDirectory($pure,$stage)
    $folder=Join-Path $stage 'anvilweave'
    [IO.File]::WriteAllText((Join-Path $folder "$library/component-mode.txt"),"windows-v1`n",[Text.Encoding]::ASCII)
    $provider=Join-Path $folder "$library/$profile"
    $null=New-Item -ItemType Directory -Path $provider
    foreach ($file in $extras.Keys) {
        $copy=Join-Path $provider $file
        Copy-Item -LiteralPath $inputs[$file] -Destination $copy
        if ((Get-FileHash -LiteralPath $copy).Hash -ne $hashes[$file]) { throw "Changed while staging: $file" }
    }
    $audio=Join-Path $folder "$library/audio-v1"
    $expected=Read-AnvilField $catalog "^\s*\['aw-audio\.dll'\]='([a-f0-9]{64})',\s*$" 'audio digest'
    $actual=& "$PSScriptRoot/build-audio.ps1" -OutputDirectory $audio
    if ($expected -cne $actual) { throw "Unreviewed audio component ($actual)" }
    & "$root/classic/stage.ps1" -Scripts "$folder/scripts_modinstalled" -BuildDirectory $stage
    [string[]]$paths=@(Get-AnvilSourcePaths $folder '')
    [Array]::Sort($paths,[StringComparer]::Ordinal)
    $package=@{Name='anvilweave';Source=$folder;Paths=$paths}
    if ($VerifyOnly) {
        Assert-AnvilPath $target $false
        Assert-AnvilArchive $package $target
        Write-Output "Verified $fileName"
    } else {
        Publish-AnvilArchive $package $target
    }
} finally {
    if (Test-Path -LiteralPath $stage) {
        Assert-AnvilPath $stage $true
        $resolved=(Get-Item -LiteralPath $stage).FullName
        if ([IO.Path]::GetDirectoryName($resolved) -cne (Get-Item -LiteralPath $dest).FullName.TrimEnd('\','/') -or
                [IO.Path]::GetFileName($resolved) -cnotmatch '^\.components-[0-9a-f]{32}$') { throw 'Unexpected staging path' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
