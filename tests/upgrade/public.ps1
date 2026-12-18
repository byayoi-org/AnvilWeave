#Requires -Version 7.3
# Optional offline release check. The caller supplies all ten published files.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Directory,
    [ValidateNotNullOrEmpty()][string]$BaselineVersion='Auto'
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$check=Join-Path $root 'tools/test-release-baseline.ps1'
$record=& $check -CandidateDirectory $Directory -Published -BaselineVersion $BaselineVersion -PassThru
$version=$record.version
$files=$record.candidate + $record.extras
$scratch=[IO.Directory]::CreateTempSubdirectory('aw-pins-').FullName
try {
    foreach ($name in $files.Keys) {
        [IO.File]::Copy((Join-Path $Directory $name),(Join-Path $scratch $name))
    }
    # Two recognized releases must never be chosen by directory order.
    $other=Get-ChildItem -LiteralPath "$root/tests/fixtures/releases" -File -Filter '*.json' |
        Where-Object { $_.BaseName -ne $version -and $_.BaseName -cmatch '^\d+\.\d+\.\d+$' } |
        Select-Object -First 1 -ExpandProperty BaseName
    if ($other) {
        $extra=Join-Path $scratch "anvilweave-$other.zip"
        try {
            [IO.File]::WriteAllText($extra,'placeholder')
            try {
                & $check -CandidateDirectory $scratch -Published
                throw 'Automatically chose an ambiguous baseline'
            } catch {
                if ($_.Exception.Message -cne 'Expected one release core. Select an explicit -BaselineVersion.') { throw }
            }
            $selected=& $check -CandidateDirectory $scratch -Published -BaselineVersion $version -PassThru
            if ($selected.sourceCommit -cne $record.sourceCommit) { throw 'Wrong baseline selected' }
            'PASS rejected ambiguous baseline and honored explicit choice'
        } finally { [IO.File]::Delete($extra) }
    }
    $sums=Join-Path $scratch 'SHA256SUMS.txt'
    $original=[IO.File]::ReadAllText($sums)
    foreach ($name in "anvilweave-$version.zip","AnvilWeave-$version-author-trial.zip",
            "anvilweave-relay-test-kit-$version.zip",'SHA256SUMS.txt') {
        $path=Join-Path $scratch $name
        [IO.File]::AppendAllText($path,'changed')
        if ($path -ne $sums) {
            # A replaced archive with a matching local checksum must still fail.
            $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
            [IO.File]::WriteAllText($sums,$original.Replace($files[$name],$digest))
        }
        try {
            & $check -CandidateDirectory $scratch -Published -BaselineVersion $version
            throw "Accepted substituted $name"
        } catch {
            if ($_.Exception.Message -cne "Baseline $version SHA-256 mismatch for $name") { throw }
        }
        "PASS rejected substituted $name"
        [IO.File]::Copy((Join-Path $Directory $name),$path,$true)
        [IO.File]::WriteAllText($sums,$original)
    }
    & $check -CandidateDirectory $scratch -Published -BaselineVersion $version
} finally {
    foreach ($name in $files.Keys) { [IO.File]::Delete((Join-Path $scratch $name)) }
    [IO.Directory]::Delete($scratch)
}
