#Requires -Version 7.3
# Compare original ZIP bytes to a repository pin. Never trust a replacement
# checksum file in the directory being tested, and never rewrite that directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CandidateDirectory,
    [string]$RelayDirectory,
    [switch]$StandardOnly,
    [switch]$Published,
    [ValidatePattern('\A(?:Auto|[0-9]+\.[0-9]+\.[0-9]+)\z')][string]$BaselineVersion='Auto',
    [switch]$PassThru
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/sdk/Archive.ps1"
$records = Join-Path $root 'tests/fixtures/releases'
$versions = @(Get-ChildItem -LiteralPath $records -File -Filter '*.json' |
    Where-Object BaseName -CMatch '\A[0-9]+\.[0-9]+\.[0-9]+\z' | ForEach-Object BaseName)
if ($BaselineVersion -eq 'Auto') {
    # A filename selects a repository pin, never a checksum supplied by the caller.
    $found=@($versions | Where-Object {
        Test-Path -LiteralPath (Join-Path $CandidateDirectory "anvilweave-$_.zip") -PathType Leaf
    })
    if ($found.Count -ne 1) { throw 'Expected one release core. Select an explicit -BaselineVersion.' }
    $BaselineVersion=$found[0]
} elseif ($BaselineVersion -cnotin $versions) {
    throw "No pinned release record for $BaselineVersion"
}
$record=Get-Content -Raw -LiteralPath "$records/$BaselineVersion.json" |
    ConvertFrom-Json -AsHashtable
if ($record.version -cne $BaselineVersion -or $record.candidate.Count -ne 7 -or
        $record.relay.Count -ne 6 -or $record.sourceCommit -cnotmatch '^[a-f0-9]{40}$') {
    throw 'Invalid release record'
}
if ($Published -and ($StandardOnly -or !$record.extras)) {
    throw 'Published requires a pinned full download set including the extra packages'
}

function Test-AnvilPinnedArchives([string]$directory, $pins, [string[]]$names) {
    $directory=(Get-Item -LiteralPath $directory -Force).FullName
    Assert-AnvilPath $directory $true
    foreach ($name in $names) {
        if (($name -cne 'SHA256SUMS.txt' -and $name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9.-]+\.zip$') -or
                $pins[$name] -cnotmatch '^[0-9a-f]{64}$') {
            throw "Invalid package pin for $name"
        }
        $path=Join-Path $directory $name
        Assert-AnvilPath $path $false
        $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($digest -ne $pins[$name]) { throw "Baseline $BaselineVersion SHA-256 mismatch for $name" }
    }
    if (!$PassThru) { "PASS $($names.Count) pinned files for AW $BaselineVersion ($($record.sourceCommit))" }
}

$names=if ($StandardOnly) {
    foreach ($package in 'anvilweave','anvilweave-demo','anvilweave-demo-fr') { "$package-$BaselineVersion.zip" }
} else { $record.candidate.Keys }
if ($Published) {
    $extras=@("AnvilWeave-$BaselineVersion-author-trial.zip",
              "anvilweave-relay-test-kit-$BaselineVersion.zip",'SHA256SUMS.txt')
    if ($record.extras.Count -ne $extras.Count) { throw 'Incomplete public release record' }
    Test-AnvilPinnedArchives $CandidateDirectory ($record.candidate + $record.extras) (@($names) + $extras)
} else {
    Test-AnvilPinnedArchives $CandidateDirectory $record.candidate $names
}
if ($RelayDirectory) { Test-AnvilPinnedArchives $RelayDirectory $record.relay $record.relay.Keys }
if ($PassThru) { $record }
