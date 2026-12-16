#Requires -Version 7.3
# Optional offline release check. The caller supplies all ten published files.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$check=Join-Path $root 'tools/test-release-baseline.ps1'
$version='1.49.0'
& $check -CandidateDirectory $Directory -Published -BaselineVersion $version
$record=Get-Content -Raw -LiteralPath "$root/tests/fixtures/releases/$version.json" | ConvertFrom-Json -AsHashtable
$files=$record.candidate + $record.extras
$scratch=[IO.Directory]::CreateTempSubdirectory('aw-pins-').FullName
try {
    foreach ($name in $files.Keys) {
        [IO.File]::Copy((Join-Path $Directory $name),(Join-Path $scratch $name))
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
