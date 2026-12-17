#Requires -Version 7.3
# Assemble only the two reviewed packages, public instructions and sample provider.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CandidateDirectory,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'sdk/Archive.ps1')
$pins=@{
    'anvilweave-1.54.1.zip'='b5cb80f7806fc00e35bb46acdd22e22652bed0fdc8c5eba46db44174584124e7'
    'anvilweave-sdk-0.6.8.zip'='8cda5483b69e35a31eb2e9e199f0dd839900a1deff1c51d4384dc4eb70abddff'
}
$out=(New-Item -ItemType Directory -Path $OutputDirectory).FullName
$stage=(New-Item -ItemType Directory -Path "$out/inputs").FullName
$null=New-Item -ItemType Directory -Path "$stage/providers"
foreach ($name in $pins.Keys) {
    $file=Join-Path $CandidateDirectory $name
    Assert-AnvilPath $file $false
    Copy-Item -LiteralPath $file -Destination "$stage/$name"
    if ((Get-FileHash -LiteralPath "$stage/$name").Hash -ne $pins[$name]) {
        throw "Trial input changed $name"
    }
}
$sample='orchard-2.0.0.zip'
Copy-Item -LiteralPath "$repo/tests/fixtures/clients/$sample" -Destination "$stage/providers/$sample"
if ((Get-FileHash -LiteralPath "$stage/providers/$sample").Hash -ne '71f165125cfadb5371d55f8a1c56f9c4acb61eb4a93e9a05680a437eca93388b') {
    throw 'Sample provider differs from the reviewed ZIP'
}
Copy-Item -LiteralPath "$repo/AUTHOR-TRIAL.md" -Destination "$stage/README.md"
Copy-Item -LiteralPath "$repo/LICENSE" -Destination $stage
$form=[IO.File]::ReadAllText("$repo/.github/ISSUE_TEMPLATE/independent-integration.md")
[IO.File]::WriteAllText("$stage/FEEDBACK.md",($form -replace '(?s)^---\r?\n.*?\r?\n---\r?\n',''))
[string[]]$paths=@(Get-AnvilSourcePaths $stage '')
[Array]::Sort($paths,[StringComparer]::Ordinal)
$lines=foreach ($path in $paths) {
    (Get-FileHash -LiteralPath "$stage/$path").Hash.ToLowerInvariant()+'  '+$path
}
[IO.File]::WriteAllText("$stage/SHA256SUMS.txt",($lines -join [char]10)+[char]10)
$package=@{Name='AW-Author-Trial';Source=$stage;Paths=$paths+@('SHA256SUMS.txt')}
Publish-AnvilArchive $package "$out/AnvilWeave-1.54.1-author-trial.zip"
