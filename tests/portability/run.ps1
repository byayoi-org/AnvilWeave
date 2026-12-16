# Only the two reviewed SDK examples and locally generated variants are executed.
[CmdletBinding(DefaultParameterSetName='DLL')]
param(
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$CandidateLuaDll,
    [string]$BaselineCoreDirectory,
    [string]$CandidateCoreDirectory,
    [Parameter(Mandatory,ParameterSetName='Standalone')][string]$Lua,
    [switch]$Trusted
)
$ErrorActionPreference = 'Stop'
if (!$Trusted) { throw 'Review both runtimes, the runner, AW and the test fixtures first. Pass -Trusted to execute.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$tool = Join-Path $repo 'tools/test-portability.ps1'
$orchard = Join-Path $repo 'tests/fixtures/clients/orchard-2.0.0.zip'
$board = Join-Path $repo 'tests/fixtures/clients/stock-board-1.0.0.zip'
if ((Get-FileHash -LiteralPath $orchard).Hash -ne '71f165125cfadb5371d55f8a1c56f9c4acb61eb4a93e9a05680a437eca93388b' -or
    (Get-FileHash -LiteralPath $board).Hash -ne 'f8c6433aa55edfed751b95964e403cab7b44117905108f7aac8aec536aff5a1a') {
    throw 'Expected the frozen Orchard 2.0.0 and Stock Board 1.0.0 archives.'
}
$work = Join-Path $repo ('dist/stability-1481/portability/' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$options = @{
    BaselineVersion='53.17-r1'; CandidateVersion='53.17-r2'
    BaselineCoreDirectory=$BaselineCoreDirectory; CandidateCoreDirectory=$CandidateCoreDirectory
}

if ($Lua) {
    $exe=(Get-Command -Name $Lua -CommandType Application | Select-Object -First 1).Source
    $options.BaselineLua=$options.CandidateLua=$exe
    $beforeFile=$afterFile=$exe
} else {
    $options.Runner=$Runner
    $beforeFile=$options.BaselineLuaDll=$BaselineLuaDll
    $afterFile=$options.CandidateLuaDll=$CandidateLuaDll
}

function Assert-Refusal([string]$Pattern, [scriptblock]$Action) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        "PASS rejected $Pattern"
        return
    }
    throw "Expected refusal: $Pattern"
}

function New-OrchardVariant([string]$Label,[string]$Replacement) {
    $path = Join-Path $work "$Label.zip"
    Copy-Item -LiteralPath $orchard -Destination $path
    $zip = [IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $key = 'orchard/scripts_modinstalled/orchard.lua'
        $entry = $zip.GetEntry($key)
        $reader = [IO.StreamReader]::new($entry.Open())
        try { $source = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $marker = "requires={anvilweave='^1.42.0'},"
        if (!$source.Contains($marker)) { throw 'Missing Orchard requirements' }
        $entry.Delete()
        $writer = [IO.StreamWriter]::new($zip.CreateEntry($key).Open())
        try { $writer.Write($source.Replace($marker,$Replacement)) } finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
    $path
}

function Assert-Case([string]$Name,[string[]]$Clients,[string]$Before,[string]$After,[string]$Reason,[string]$Probe) {
    $inputs = @{LockFile="$work/$Name.lock.json"; Package=$Clients; Probe=$Probe}
    $report = "$work/$Name.json"
    $origin = if ($Name -in 'original','optional') { 'example' } else { 'local' }
    & $tool @inputs -CreateLock -Origin $origin
    if ($Before -eq 'passed' -and $After -eq 'passed') {
        & $tool @inputs @options -Trusted -Report $report | Out-Null
    } else {
        Assert-Refusal "baseline=$Before candidate=$After" { & $tool @inputs @options -Trusted -Report $report }
    }
    $result = Get-Content -LiteralPath $report -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($result.standalone -ne [bool]$Lua -or $result.baseline.status -ne $Before -or $result.candidate.status -ne $After -or
        $result.candidate.reason -ne $Reason -or $result.inputs.origin -ne $origin -or
        $result.realGameVerified -ne $false -or $result.independentAuthorVerified -ne $false -or
        $result.lockSha256 -ne (Get-FileHash -LiteralPath $inputs.LockFile).Hash) { throw "Bad evidence for $Name" }
    if ($Name -eq 'original' -and (!$result.bothPassed -or
        ($result.baseline.passedOrders -join ',') -ne 'forward,reverse' -or
        ($result.candidate.passedOrders -join ',') -ne 'forward,reverse' -or
        $result.baseline.luaSha256 -ne (Get-FileHash -LiteralPath $beforeFile).Hash -or
        $result.candidate.luaSha256 -ne (Get-FileHash -LiteralPath $afterFile).Hash)) { throw 'Missing order or runtime evidence' }
    if ($Name -eq 'optional' -and $result.candidate.evidence -notcontains 'stock_board optional orchard: absent') {
        throw 'Expected successful fallback without Orchard'
    }
    if ($Name -eq 'probe' -and ($result.candidate.passedOrders -join ',') -ne 'forward') { throw 'Lost forward result' }
    if ($Name -in 'missing','restricted','version' -and !$result.candidate.coreVersion) { throw 'Missing core version on failure' }
    if ($Name -eq 'unsafe' -and $result.candidate.evidence[0] -notmatch 'Unsafe or duplicate ZIP entry') {
        throw 'Expected rejection by SDK archive checks'
    }
    "PASS $Name $Before / $After ($Reason)"
}

$savedTemp = $env:TEMP
$savedTmp = $env:TMP
try {
    $env:TEMP = $work
    $env:TMP = $work
    $probe = "$work/stock.lua"
    [IO.File]::WriteAllText($probe,@'
local aw, ctx = ...
if ctx.phase~='loaded' then return end
local orchard=aw.mod('orchard')
assert(orchard:config('target')==(ctx.index==3 and 31 or 20))
if ctx.index==1 then orchard:configure{target=31} end
'@)
    Assert-Case original @($orchard,$board) passed passed simulated_load_unload $probe
    $inputs = @{LockFile="$work/original.lock.json"; Package=@($orchard,$board); Probe=$probe}
    Assert-Refusal '-Trusted' { & $tool @inputs @options -Report "$work/blocked.json" }
    Assert-Refusal 'new report' { & $tool @inputs @options -Trusted -Report "$work/original.json" }
    $copy = "$work/orchard-2.0.0.zip"
    $bytes = [IO.File]::ReadAllBytes($orchard)
    $bytes[50] = $bytes[50] -bxor 1
    [IO.File]::WriteAllBytes($copy,$bytes)
    $inputs.Package = @($copy,$board)
    Assert-Refusal 'lock mismatch' { & $tool @inputs @options -Trusted -Report "$work/blocked.json" }
    $inputs.Package = @($board,$orchard)
    Assert-Refusal 'lock mismatch' { & $tool @inputs @options -Trusted -Report "$work/blocked.json" }
    $inputs.Package = @($orchard,$board)
    $inputs.Probe = ''
    Assert-Refusal 'lock mismatch' { & $tool @inputs @options -Trusted -Report "$work/blocked.json" }
    if (Test-Path -LiteralPath "$work/blocked.json") { throw 'Unexpected report after refusal' }

    Assert-Case optional @($board) passed passed simulated_load_unload
    $missing = New-OrchardVariant missing "requires={anvilweave='^1.42.0',missing_mod='*'},"
    Assert-Case missing @($missing) unverified unverified missing_dependency
    $restricted = New-OrchardVariant restricted "requires={anvilweave='^1.42.0'}, compatibility={dfhack='53.17-r1'},"
    Assert-Case restricted @($restricted) passed unsupported declared_host_requirement
    $version = New-OrchardVariant version "requires={anvilweave='^1.42.0',stock_board='^9.0.0'},"
    Assert-Case version @($version,$board) unsupported unsupported declared_dependency_version
    $unsafe = "$work/unsafe.zip"
    Copy-Item -LiteralPath $orchard -Destination $unsafe
    $zip = [IO.Compression.ZipFile]::Open($unsafe,[IO.Compression.ZipArchiveMode]::Update)
    try { [void]$zip.CreateEntry('orchard/NUL.txt') } finally { $zip.Dispose() }
    Assert-Case unsafe @($unsafe) unverified unverified sdk_preflight
    $failure = "$work/check-failure.lua"
    [IO.File]::WriteAllText($failure,"local _,ctx=...; if dfhack.getDFHackVersion()=='53.17-r2' and ctx.order=='reverse' then error('test probe failed') end")
    Assert-Case probe @($orchard,$board) passed intervention client_test_failed $failure
    if ($Lua) { $options.CandidateLua = "$work/no-runtime.exe" }
    else { $options.CandidateLuaDll = "$work/no-runtime.dll" }
    Assert-Case runtime @($board) passed unverified inputs
    "PASS portability evidence in $work"
} finally {
    $env:TEMP = $savedTemp
    $env:TMP = $savedTmp
}
