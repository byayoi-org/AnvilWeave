# Offline integration against the reviewed SR 0.3.0 release, even when the
# neighboring project has moved on. No bridge process, network or game.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Runner,
    [Parameter(Mandatory)][string]$LuaDll,
    [ValidateSet('53.17-r1','53.17-r2')][string]$DFHackVersion='53.17-r2',
    [string]$CoreDirectory,
    [string]$RoadsDirectory
)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. "$repo/sdk/Archive.ps1"
if (!$RoadsDirectory) { $RoadsDirectory=Join-Path (Split-Path -Parent $repo) 'anvil-roads' }
if (!$CoreDirectory) { $CoreDirectory=Join-Path $repo 'mod/anvilweave' }
$archives=Join-Path $RoadsDirectory 'dist'
$exe=(Get-Command -Name $Runner -CommandType Application).Source
$dll=(Get-Item -LiteralPath $LuaDll).FullName
$source=(Get-Item -LiteralPath "$CoreDirectory/scripts_modinstalled").FullName
Assert-AnvilPath $source $true
$version=Read-AnvilField "$source/anvilweave.lua" "^VERSION = '([^']+)'\s*$" 'core version'
$digests=[ordered]@{
    'aw-silk-road-0.3.0'='567ab1e396ae4f8a4027949bdfbb9e4bfe7ceaa13d88c2fe9ca40bf57ed513e8'
    'aw-silk-road-0.3.0-source'='774ef10fa6d70a5b4c4a248a24b2009de6e4d137007b878d14b5d7e2e82928ba'
    'anvil-roads-0.1.0'='5fe32742b0a86d0e6a5fc8b89976aeaca34e4946291e898982d5c5f421ecc4ac'
}
$suites='commands','routes','panel','online-panel','upgrade','freight'
$name='sr030-'+[guid]::NewGuid().ToString('N')
$stage=Join-Path ([IO.Path]::GetTempPath()) $name
$client=Join-Path $stage 'client'
$before=$env:AW_TEST_DFHACK_VERSION
$null=New-Item -ItemType Directory -Path $stage
try {
    $core=Join-Path $stage 'anvilweave/mod/anvilweave/scripts_modinstalled'
    foreach ($rel in Get-AnvilSourcePaths $source '') {
        if ($rel -notlike '*.lua') { continue }
        $dest=Join-Path $core $rel
        $null=[IO.Directory]::CreateDirectory((Split-Path -Parent $dest))
        [IO.File]::Copy((Join-Path $source $rel),$dest)
    }
    $tests=Join-Path $client 'tests'
    $null=[IO.Directory]::CreateDirectory($tests)
    foreach ($base in $digests.Keys) {
        $file=Join-Path $archives "$base.zip"
        Assert-AnvilPath $file $false
        $stream=[IO.File]::OpenRead($file)
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne $digests[$base]) { throw "Unrecognized $base.zip" }
            Write-Output "Verified $base.zip $($digests[$base])"
            if ($base -like '*-source') {
                # Pull only the existing, offline Lua test scripts from the
                # source ZIP. All actual client files come from the mod ZIP.
                $stream.Position=0
                $zip=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Read,$true)
                try {
                    foreach ($suite in @('host')+$suites) {
                        $entry=$zip.GetEntry("anvil-roads/tests/$suite.lua")
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$tests/$suite.lua")
                    }
                } finally { $zip.Dispose() }
            } else {
                $target=if ($base -eq 'aw-silk-road-0.3.0') {'mod'} else {'legacy'}
                [IO.Compression.ZipFile]::ExtractToDirectory($file,"$client/$target")
            }
        } finally { $stream.Dispose() }
    }
    $env:AW_TEST_DFHACK_VERSION=$DFHackVersion
    Push-Location -LiteralPath $client
    try {
        foreach ($suite in $suites) {
            $lines=@(& $exe $dll "tests/$suite.lua")
            # Earlier hosts also return PASS when they decline AWX1. Require
            # the complete debit, claim, credit, verification and freeze test.
            $marker=if ($suite -eq 'freight') {'^PASS AWX1 dispatch,'} else {'^PASS '}
            if ($LASTEXITCODE -ne 0 -or !($lines -match $marker)) {
                throw "$suite failed ($LASTEXITCODE). $($lines -join ' ')"
            }
            $lines -match $marker
        }
        Write-Output "PASS AW $version / $DFHackVersion / SR 0.3.0 / six offline Lua suites"
    } finally { Pop-Location }
} finally {
    $env:AW_TEST_DFHACK_VERSION=$before
    $dir=Get-Item -LiteralPath $stage -Force
    if ($dir.FullName -cne [IO.Path]::GetFullPath($stage) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $stage" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
