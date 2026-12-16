#Requires -Version 7.3
# Run separately from the uninstrumented suites. Never hook a running game.
[CmdletBinding()]
param(
    [string]$Lua='lua',
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference='Stop'
$exe=(Get-Command -Name $Lua -CommandType Application | Select-Object -First 1).Source
$out=(New-Item -ItemType Directory -Path $OutputDirectory).FullName
Push-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
try {
    $trace='tests/upgrade/trace.lua'
    $entries=@(& $exe $trace)
    if ($LASTEXITCODE -or !$entries.Count) { throw 'Cannot read public API' }
    $observed=[ordered]@{}
    foreach ($name in $entries) { $observed.Add($name,@()) }
    $tests=@(Get-ChildItem -LiteralPath tests -File -Filter '*.lua' |
        Where-Object Name -NotLike 'fortress*' | Sort-Object Name)
    foreach ($test in $tests) {
        $lines=& $exe $trace "tests/$($test.Name)"
        if ($LASTEXITCODE) { throw "Instrumented test failed in $($test.Name)" }
        foreach ($line in $lines) {
            if ($line -cmatch '^AW_ENTRY (.+)$') {
                $key=$Matches[1]
                if (!$observed.Contains($key)) { throw "Unknown API $key" }
                $observed[$key]+=$test.Name
            }
        }
    }
    $observed | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$out/api-calls.json" -Encoding utf8NoBOM
    $missing=@($entries | Where-Object { !$observed[$_].Count })
    "Observed $($entries.Count-$missing.Count)/$($entries.Count) public functions in $($tests.Count) offline suites."
    if ($missing.Count) { throw "No observed calls to $($missing -join ', ')" }
} finally {
    Pop-Location
}
