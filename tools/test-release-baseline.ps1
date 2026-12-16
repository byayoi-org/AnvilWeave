#Requires -Version 7.3
# Compare original ZIP bytes to a repository pin. Never trust a replacement
# checksum file in the directory being tested, and never rewrite that directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CandidateDirectory,
    [string]$RelayDirectory,
    [switch]$StandardOnly,
    [ValidateSet('1.48.1')][string]$BaselineVersion='1.48.1'
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/sdk/Archive.ps1"
$record=Get-Content -Raw -LiteralPath "$root/tests/fixtures/releases/$BaselineVersion.json" |
    ConvertFrom-Json -AsHashtable
if ($record.version -cne $BaselineVersion -or $record.candidate.Count -ne 7 -or
        $record.relay.Count -ne 6 -or $record.sourceCommit -cnotmatch '^[a-f0-9]{40}$') {
    throw 'Invalid release record'
}

function Test-AnvilPinnedArchives([string]$directory, $pins, [string[]]$names) {
    $directory=(Get-Item -LiteralPath $directory -Force).FullName
    Assert-AnvilPath $directory $true
    foreach ($name in $names) {
        if ($name -cnotmatch '^[a-z0-9][a-z0-9.-]+\.zip$' -or $pins[$name] -cnotmatch '^[0-9a-f]{64}$') {
            throw "Invalid package pin for $name"
        }
        $path=Join-Path $directory $name
        Assert-AnvilPath $path $false
        $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($digest -ne $pins[$name]) { throw "Baseline $BaselineVersion SHA-256 mismatch for $name" }
    }
    "PASS $($names.Count) original archives for AW $BaselineVersion ($($record.sourceCommit))"
}

$names=if ($StandardOnly) {
    foreach ($package in 'anvilweave','anvilweave-demo','anvilweave-demo-fr') { "$package-$BaselineVersion.zip" }
} else { $record.candidate.Keys }
Test-AnvilPinnedArchives $CandidateDirectory $record.candidate $names
if ($RelayDirectory) { Test-AnvilPinnedArchives $RelayDirectory $record.relay $record.relay.Keys }
