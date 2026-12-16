# Publish one complete local candidate, or verify an existing one byte for byte.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Mods,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$VerifyOnly
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'sdk/Archive.ps1')
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory).TrimEnd('\','/')
$parent=Split-Path -Parent $dest
if (!$parent) { throw 'Choose a dedicated output directory' }
if ($VerifyOnly -or (Test-Path -LiteralPath $dest)) { Assert-AnvilPath $dest $true }
if (!$VerifyOnly) { [void][IO.Directory]::CreateDirectory($parent) }
Assert-AnvilPath $parent $true
$stage=Join-Path $parent ('.candidate-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $stage
try {
    & "$PSScriptRoot/build.ps1" -OutputDirectory $stage | Out-Null
    & "$PSScriptRoot/build-components.ps1" -Mods $Mods -CoreDirectory $stage -OutputDirectory $stage | Out-Null
    & "$PSScriptRoot/build-sdk.ps1" -OutputDirectory $stage | Out-Null
    & "$PSScriptRoot/build-worldgen.ps1" -OutputDirectory $stage | Out-Null
    & "$PSScriptRoot/build-components.ps1" -Mods $Mods -CoreDirectory $stage -OutputDirectory $stage -VerifyOnly | Out-Null
    [string[]]$archives=@(Get-ChildItem -LiteralPath $stage -File -Filter '*.zip' | ForEach-Object Name)
    [Array]::Sort($archives,[StringComparer]::Ordinal)
    if ($archives.Count -ne 7) { throw 'Expected seven candidate archives' }
    $lines=foreach ($name in $archives) {
        $sha=(Get-FileHash -LiteralPath (Join-Path $stage $name) -Algorithm SHA256).Hash
        $sha.ToLowerInvariant()+'  '+$name
    }
    [IO.File]::WriteAllText((Join-Path $stage 'SHA256SUMS.txt'),($lines -join [char]10)+[char]10,[Text.Encoding]::ASCII)
    if (Test-Path -LiteralPath $dest) {
        Assert-AnvilPath $dest $true
        $files=@(Get-ChildItem -LiteralPath $stage -Force)
        if (@(Get-ChildItem -LiteralPath $dest -Force).Count -ne $files.Count) {
            throw 'Unexpected candidate file set. Choose a dedicated output directory.'
        }
        foreach ($item in $files) {
            $other=Join-Path $dest $item.Name
            Assert-AnvilPath $other $false
            if ((Get-FileHash -LiteralPath $other).Hash -ne (Get-FileHash -LiteralPath $item.FullName).Hash) {
                throw "Different candidate file $other. Increase the version or use a new directory."
            }
        }
    } elseif (!$VerifyOnly) {
        [IO.Directory]::Move($stage,$dest)
    } else { throw 'Missing candidate directory' }
    Write-Output "Verified seven archives and both checksum manifests in $dest"
} finally {
    if (Test-Path -LiteralPath $stage) {
        Assert-AnvilPath $stage $true
        $path=(Get-Item -LiteralPath $stage).FullName
        if ([IO.Path]::GetDirectoryName($path) -ne (Get-Item -LiteralPath $parent).FullName.TrimEnd('\','/') -or
                [IO.Path]::GetFileName($path) -cnotmatch '^\.candidate-[0-9a-f]{32}$') { throw 'Unexpected staging path' }
        Remove-Item -LiteralPath $path -Recurse -Force
    }
}
