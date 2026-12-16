# Run offline suites only. Each suite gets a new Lua process.
#   ./tools/test.ps1 -Lua lua5.3
#   ./tools/test.ps1 -Runner <lua-test-runner.exe> -LuaDll <DFHack/hack/lua53.dll> -DFHackVersion 53.17-r2
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(ParameterSetName='Lua')][string]$Lua = 'lua',
    [Parameter(ParameterSetName='DFHack')][string]$Runner,
    [Parameter(ParameterSetName='DFHack')][string]$LuaDll,
    [Parameter(ParameterSetName='DFHack')][string]$DFHackVersion
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$prefix = @()
if ($PSCmdlet.ParameterSetName -eq 'DFHack') {
    if (!$LuaDll) { throw 'Specify -LuaDll with the path to DFHack/hack/lua53.dll' }
    if (!$Runner) { throw 'Specify -Runner with your Lua test executable' }
    $exe = (Get-Command -Name $Runner -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $prefix = @((Resolve-Path -LiteralPath $LuaDll).Path)
} else {
    $exe = (Get-Command -Name $Lua -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $version = & $exe -e 'print(_VERSION)'
    if ($LASTEXITCODE -ne 0 -or $version -ne 'Lua 5.3') { throw "Expected Lua 5.3 from $exe" }
}

Push-Location -LiteralPath $root
try {
    & (Join-Path $PSScriptRoot 'test-host-boundary.ps1')
    # Keep the original portable consumer across SDK releases.
    $fixture = Get-FileHash -LiteralPath 'tests/fixtures/fortress-pulse-1.30.0.lua'
    if ($fixture.Hash -ne '300843FA64744C494D79C37E94E3A37332191691AA2D38657F26E6AF56F0DBBA') {
        throw 'Changed AW 1.30.0 consumer fixture. Keep existing compatibility tests byte-identical.'
    }
    $suites = @(Get-ChildItem -LiteralPath 'tests' -Filter '*.lua' -File |
        Where-Object { $_.Name -notlike 'fortress*' } | Sort-Object Name)
    if (!$suites.Count) { throw 'No offline suites found in tests' }
    foreach ($suite in $suites) {
        & $exe @prefix ('tests/' + $suite.Name)
        if ($LASTEXITCODE -ne 0) { throw "$($suite.Name) failed with exit code $LASTEXITCODE" }
    }
    Write-Output "Passed $($suites.Count) offline suites."
} finally { Pop-Location }

& (Join-Path $PSScriptRoot 'test-sdk.ps1') @PSBoundParameters
& (Join-Path $PSScriptRoot 'test-client-kit.ps1') @PSBoundParameters
