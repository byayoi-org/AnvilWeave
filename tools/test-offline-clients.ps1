# Verify the original local delivery clients with AW from a release or source.
# Read only frozen artifacts. The live trade project may already be newer.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Runner,
    [Parameter(Mandatory)][string]$LuaDll,
    [ValidateSet('53.17-r1','53.17-r2')][string]$DFHackVersion='53.17-r2',
    [string]$CoreDirectory,
    [string]$RoadsDirectory,
    [string]$ExampleDirectory
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo=Split-Path -Parent $PSScriptRoot
if (!$CoreDirectory) { $CoreDirectory=Join-Path $repo 'mod/anvilweave' }
if (!$RoadsDirectory) { $RoadsDirectory=Join-Path (Split-Path -Parent $repo) 'anvil-roads' }
if (!$ExampleDirectory) { $ExampleDirectory=Join-Path $repo 'dist/delivery-1430/examples' }
$archives=Join-Path $RoadsDirectory 'dist'
$exe=(Get-Command -Name $Runner -CommandType Application).Source
$dll=(Get-Item -LiteralPath $LuaDll).FullName
$scripts=(Get-Item -LiteralPath (Join-Path $CoreDirectory 'scripts_modinstalled')).FullName
$parent=[IO.DirectoryInfo]::new([IO.Path]::GetTempPath())
$name='aw-offline-check-'+[guid]::NewGuid().ToString('N')
$stage=Join-Path $parent.FullName $name
$project=Join-Path $stage 'clients'
$mods=Join-Path $project 'mod'
$beforeVersion=$env:AW_TEST_DFHACK_VERSION
$beforeOrder=$env:AW_FIRST_EXAMPLE

function Expand-FrozenClient([string]$Folder,[string]$Archive,[string]$Digest,[string]$Destination) {
    $path=Join-Path $Folder "$Archive.zip"
    # Keep the same file open without write sharing until extraction ends.
    $stream=[IO.File]::OpenRead($path)
    try {
        if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ne $Digest) {
            throw "Unexpected SHA-256 for $Archive.zip"
        }
        [IO.Compression.ZipFile]::ExtractToDirectory($path,$Destination)
        Write-Output "Verified $Archive.zip $Digest"
    } finally { $stream.Dispose() }
}
function Invoke-ClientSuite([string]$Suite) {
    $result=@(& $exe $dll "tests/$Suite.lua")
    if ($LASTEXITCODE -ne 0 -or !($result -match '^PASS ')) {
        throw "Offline suite $Suite failed ($LASTEXITCODE). $($result -join ' ')"
    }
    $result
}

$null=New-Item -ItemType Directory -Path $stage
try {
    $core=Join-Path $stage 'anvilweave/mod/anvilweave'
    $null=[IO.Directory]::CreateDirectory($core)
    Copy-Item -LiteralPath $scripts -Destination $core -Recurse
    $null=[IO.Directory]::CreateDirectory($mods)
    Expand-FrozenClient $archives 'anvil-roads-0.1.0' '5fe32742b0a86d0e6a5fc8b89976aeaca34e4946291e898982d5c5f421ecc4ac' (Join-Path $project 'legacy')
    Expand-FrozenClient $archives 'aw-silk-road-0.1.1' 'dd5c790d92ee82202426741a41fcc0d38113106753c03579466cefd95b01c43c' $mods
    Expand-FrozenClient $archives 'aw-silk-road-0.1.1-source' 'd66c87d12e6594ac45b0ac1118b20bd3fe49c8f221913ef256100a8a9432c6ee' $stage
    Expand-FrozenClient $ExampleDirectory 'aw-depot-0.1.0' '3c9603bf079e0a0135b977ae54cdb4654bdc60e86d9a7cf2553cd2df85ddc1b9' $mods
    Expand-FrozenClient $ExampleDirectory 'aw-quest-0.1.0' 'e777a32f64f7f5d197876d0ef96a863f1c4ed0e490135734750302cf51790443' $mods
    Copy-Item -LiteralPath (Join-Path $stage 'aw-silk-road/tests') -Destination $project -Recurse
    Copy-Item -LiteralPath (Join-Path $repo 'tests/relay-native/offline.lua') -Destination (Join-Path $project 'tests')
    $env:AW_TEST_DFHACK_VERSION=$DFHackVersion
    Push-Location -LiteralPath $project
    try {
        foreach ($suite in 'commands','routes','panel','upgrade') { Invoke-ClientSuite $suite }
        foreach ($first in 'aw-depot','aw-quest') {
            $env:AW_FIRST_EXAMPLE=$first
            Invoke-ClientSuite offline
        }
        if (Get-ChildItem -LiteralPath $stage -Recurse -Filter 'anvilweave-remote*') {
            throw 'Disabled relay wrote installation state'
        }
        Write-Output "PASS $DFHackVersion offline local delivery compatibility"
    } finally { Pop-Location }
} finally {
    $env:AW_TEST_DFHACK_VERSION=$beforeVersion
    $env:AW_FIRST_EXAMPLE=$beforeOrder
    $dir=Get-Item -LiteralPath $stage -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($stage) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $stage" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
