#Requires -Version 7.3
# Run locally with stock Lua 5.3 and a fresh output directory. No downloads.
# ./tools/test-ci.ps1 -Lua lua.exe -OutputDirectory dist/ci-local
[CmdletBinding()]
param(
    [string]$Lua = 'lua',
    [Parameter(Mandatory)][string]$OutputDirectory,
    [ValidateNotNullOrEmpty()][string]$BaselineDirectory,
    [ValidateNotNullOrEmpty()][string]$BaselineVersion='Auto'
)
$ErrorActionPreference = 'Stop'
# The SDK intentionally runs failing client processes and checks their errors.
$PSNativeCommandUseErrorActionPreference = $false
$exe = (Get-Command -Name $Lua -CommandType Application | Select-Object -First 1).Source
if ($BaselineDirectory) {
    $BaselineDirectory=(Get-Item -LiteralPath $BaselineDirectory).FullName
    # Resolve once, and keep the substitution checks and upgrade on the same release.
    $record=& "$PSScriptRoot/test-release-baseline.ps1" -CandidateDirectory $BaselineDirectory `
        -Published -BaselineVersion $BaselineVersion -PassThru
    $BaselineVersion=$record.version
} elseif ($PSBoundParameters.ContainsKey('BaselineVersion')) {
    throw 'Provide -BaselineDirectory for -BaselineVersion'
}
$out = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
$root = Split-Path -Parent $PSScriptRoot
$oldRoot = $env:AW_TEST_COMPONENT_ROOT
$oldState = $env:AW_TEST_COMPONENT_STATE
$oldAudio = $env:AW_TEST_AUDIO_STATE
$oldInit = $env:AW_WORLDGEN_TEST_INIT
Push-Location -LiteralPath $root
try {
    # The source test distinguishes an unset variable from an empty filename.
    $env:AW_WORLDGEN_TEST_INIT = $null
    # Parse even game-only scripts, without running them or loading native code.
    $dirs = 'mod','examples','sdk','tests','tools','experimental','native','classic'
    $scripts = @(Get-ChildItem -LiteralPath $dirs -File -Recurse -Filter '*.ps1')
    foreach ($file in $scripts) {
        $issues = $null
        [void][Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$null,[ref]$issues)
        if ($issues) { throw "$($file.FullName) failed to parse. $issues" }
    }
    Write-Output "Parsed $($scripts.Count) PowerShell scripts."
    Get-ChildItem -LiteralPath $dirs -File -Recurse -Filter '*.lua' |
        ForEach-Object { [IO.Path]::GetRelativePath($root,$_.FullName) } |
        & $exe -e 'local n=0 for path in io.lines() do assert(loadfile(path,"t")) n=n+1 end assert(n>0) print("Parsed Lua files",n)'
    if ($LASTEXITCODE) { throw 'Lua syntax check failed' }

    # Pure Lua fixtures exercise the optional renderer without loading the game.
    Push-Location ./classic
    try {
        $suites = @(Get-ChildItem -LiteralPath ./tests -File -Filter '*.lua' |
            Where-Object Name -notin 'dynamic-cases.lua','portrait-cases.lua' | Sort-Object Name)
        if ($suites.Count -lt 124) { throw 'Missing Classic ASCII regression suites' }
        foreach ($suite in $suites) {
            & $exe $suite.FullName
            if ($LASTEXITCODE) { throw "Classic ASCII regression in $($suite.Name)" }
        }
        Write-Output "Passed $($suites.Count) Classic ASCII suites."
    } finally { Pop-Location }

    # Includes host boundary lint, frozen client digests, SDK generation and client ordering.
    & ./tools/test.ps1 -Lua $exe
    & ./tests/portability/run.ps1 -Lua $exe -Trusted
    $trial = @{
        SdkDirectory='./sdk'; BaselineCoreDirectory='./mod/anvilweave'; CandidateCoreDirectory='./mod/anvilweave'
        Orchard='./tests/fixtures/clients/orchard-2.0.0.zip'
        OutputDirectory=(Join-Path $out 'trial-reports')
    }
    & ./tests/portability/independent/verify.ps1 @trial -Lua $exe -Trusted
    & ./tools/build.ps1 -OutputDirectory $out
    & ./tools/build.ps1 -OutputDirectory $out -VerifyOnly
    if ($BaselineDirectory) {
        & ./tests/upgrade/public.ps1 -Directory $BaselineDirectory -BaselineVersion $BaselineVersion
        & ./tools/test-candidate.ps1 -UpgradeOnly -Lua $exe -OutputDirectory $out `
            -BaselineVersion $BaselineVersion -BaselineDirectory $BaselineDirectory
    }
    & ./tools/build-worldgen.ps1 -OutputDirectory $out

    $install = Join-Path $out 'installed'
    foreach ($pattern in 'anvilweave-[0-9]*.zip','anvilweave-worldgen-*.zip') {
        $zip = @(Get-ChildItem -LiteralPath $out -File | Where-Object Name -like $pattern)
        if ($zip.Count -ne 1) { throw "Expected one archive matching $pattern" }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip[0].FullName,$install)
    }
    $env:AW_TEST_COMPONENT_ROOT = Join-Path $install 'anvilweave/scripts_modinstalled'
    $env:AW_TEST_COMPONENT_STATE = 'absent'
    $env:AW_TEST_AUDIO_STATE = 'absent'
    & $exe tests/packages/install.lua
    if ($LASTEXITCODE) { throw 'Unexpected native components in the standard ZIP' }
    $env:AW_WORLDGEN_TEST_INIT = Join-Path $install 'anvilweave-worldgen/scripts/init.lua'
    & $exe tests/worldgen.lua
    if ($LASTEXITCODE) { throw 'Packed worldgen test failed' }
} finally {
    Pop-Location
    $env:AW_TEST_COMPONENT_ROOT = $oldRoot
    $env:AW_TEST_COMPONENT_STATE = $oldState
    $env:AW_TEST_AUDIO_STATE = $oldAudio
    $env:AW_WORLDGEN_TEST_INIT = $oldInit
}
