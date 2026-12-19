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

function Assert-UpgradeEvidence($Result) {
    $transfers = $Result.transfers
    if ($transfers -isnot [array] -or $transfers.Count -ne 2 -or
        (($transfers.order | Sort-Object) -join ',') -cne 'forward,reverse' -or
        $transfers[0].sha256 -eq $transfers[1].sha256) { throw 'Expected distinct forward and reverse saves' }
    foreach ($transfer in $transfers) {
        if ($transfer.sha256 -notmatch '\A[0-9a-f]{64}\z' -or $transfer.bytes -le 0) {
            throw "Invalid save metadata for $($transfer.order)"
        }
    }
    foreach ($side in 'baseline','candidate') {
        $rows = $Result.$side.lifecycle
        if ($rows -isnot [array] -or $rows.Count -ne 4) { throw "Missing lifecycle records for $side" }
        foreach ($order in 'forward','reverse') {
            foreach ($id in 'orchard','stock_board') {
                $match = @($rows | Where-Object { $_.id -ceq $id -and $_.order -ceq $order })
                if ($match.Count -ne 1 -or $match[0].managed -ne $true -or
                    $match[0].loads -ne 3 -or $match[0].unloads -ne 3) {
                    throw "Invalid lifecycle evidence for $side $order $id"
                }
            }
        }
    }
}

function Assert-Case([string]$Name,[string[]]$Clients,[string]$Before,[string]$After,[string]$Reason,[string]$Probe,
                     [switch]$CarrySaves,[string]$CandidateCore) {
    $inputs = @{LockFile="$work/$Name.lock.json"; Package=$Clients; Probe=$Probe}
    $report = "$work/$Name.json"
    $origin = if ($Name -in 'original','optional','upgrade') { 'example' } else { 'local' }
    & $tool @inputs -CreateLock -Origin $origin
    $run = $options.Clone()
    if ($CarrySaves) { $run.CarrySaves = $true }
    if ($CandidateCore) { $run.CandidateCoreDirectory = $CandidateCore }
    $expectPass = $Before -eq 'passed' -and $After -eq 'passed'
    if ($expectPass) {
        & $tool @inputs @run -Trusted -Report $report | Out-Null
    } else {
        Assert-Refusal "baseline=$Before candidate=$After" { & $tool @inputs @run -Trusted -Report $report }
    }
    $result = Get-Content -LiteralPath $report -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($result.standalone -ne [bool]$Lua -or $result.baseline.status -ne $Before -or $result.candidate.status -ne $After -or
        $result.bothPassed -ne $expectPass -or ($CarrySaves -and $result.carrySaves -ne $true) -or
        $result.candidate.reason -ne $Reason -or $result.inputs.origin -ne $origin -or
        $result.realGameVerified -ne $false -or $result.independentAuthorVerified -ne $false -or
        $result.lockSha256 -ne (Get-FileHash -LiteralPath $inputs.LockFile).Hash) { throw "Bad evidence for $Name" }
    if ($Name -in 'original','upgrade' -and (($result.baseline.passedOrders -join ',') -ne 'forward,reverse' -or
        ($result.candidate.passedOrders -join ',') -ne 'forward,reverse' -or
        $result.baseline.luaSha256 -ne (Get-FileHash -LiteralPath $beforeFile).Hash -or
        $result.candidate.luaSha256 -ne (Get-FileHash -LiteralPath $afterFile).Hash)) { throw 'Missing order or runtime evidence' }
    if ($Name -eq 'upgrade') { Assert-UpgradeEvidence $result }
    if ($Name -eq 'empty' -and $result.baseline.reason -ne 'empty_sites') { throw 'Empty baseline was not rejected' }
    if ($Name -eq 'inconclusive' -and $result.baseline.reason -ne 'probe_inconclusive') {
        throw 'Expected an inconclusive baseline probe'
    }
    if ($Name -eq 'readback' -and ($result.candidate.evidence -join "`n") -notmatch 'expected default, got 31') {
        throw 'Expected the candidate to read the target set by the baseline'
    }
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
assert(ctx.stage=='fresh')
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
    $withoutProbe = @{LockFile="$work/optional.lock.json"; Package=@($board)}
    Assert-Refusal 'requires -Probe' { & $tool @withoutProbe @options -Trusted -CarrySaves -Report "$work/blocked.json" }
    $upgrade = Join-Path $repo 'sdk/upgrade-probe.lua'
    Assert-Case upgrade @($orchard,$board) passed passed simulated_save_upgrade $upgrade -CarrySaves
    Assert-Case isolated @($orchard,$board) passed passed simulated_save_upgrade (Join-Path $PSScriptRoot 'isolated-orders.lua') -CarrySaves
    $withProbe = @{LockFile="$work/upgrade.lock.json"; Package=@($orchard,$board); Probe=$upgrade}
    Assert-Refusal '-Trusted' { & $tool @withProbe @options -CarrySaves -Report "$work/blocked.json" }
    try {
        & $tool -Package $orchard,$board -Probe $upgrade -LockFile "$work/blocked.json" -CreateLock -Origin example -CarrySaves
        throw 'Expected -CreateLock to reject -CarrySaves'
    } catch [System.Management.Automation.ParameterBindingException] {
        'PASS rejected -CarrySaves with -CreateLock'
    }
    if (Test-Path -LiteralPath "$work/blocked.json") { throw 'Unexpected output after upgrade refusal' }

    $inconclusive = "$work/inconclusive.lua"
    [IO.File]::WriteAllText($inconclusive,@'
local aw, ctx = ...
assert(ctx.stage=='baseline')
if ctx.phase~='loaded' then return end
if ctx.index<=2 then aw.mod('orchard'):configure{target=30+ctx.index} end
-- Withhold confirmation only on the last visit of the second order.
if ctx.order=='reverse' and ctx.index==3 then return end
return true
'@)
    Assert-Case inconclusive @($orchard,$board) unverified unverified baseline_failed $inconclusive -CarrySaves

    $readback = "$work/readback.lua"
    [IO.File]::WriteAllText($readback,@'
local aw, ctx = ...
if ctx.phase~='loaded' then return end
local orchard=aw.mod('orchard')
if ctx.stage=='baseline' then
    if ctx.index<=2 then orchard:configure{target=30+ctx.index} end
else
    assert(ctx.stage=='candidate')
    local target=orchard:config('target')
    assert(target==20, 'expected default, got '..tostring(target))
end
return true
'@)
    Assert-Case readback @($orchard,$board) passed intervention client_test_failed $readback -CarrySaves

    # Exercise replay failures after an otherwise successful upgrade. The
    # candidate's output is reopened separately by each version.
    function Assert-ReplayFailure($name,$body,$phase,$status,$reason) {
        $probePath="$work/$name.lua"
        $report="$work/$name.json"
        $case=@{Package=@($orchard);Probe=$probePath;LockFile="$work/$name.lock.json"}
        [IO.File]::WriteAllText($probePath,$body)
        & $tool @case -CreateLock -Origin example
        Assert-Refusal 'baseline=passed' { & $tool @case @options -Trusted -CheckDowngrade -Report $report }
        $r=Get-Content -LiteralPath $report -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($r.allPassed -ne $false -or $r.$phase.status -cne $status -or $r.$phase.reason -cne $reason) {
            throw "Incorrect replay verdict for $name"
        }
        if ($phase -eq 'candidate') {
            if ($r.restart.reason -ne 'candidate_failed' -or $r.downgrade.reason -ne 'candidate_failed') {
                throw 'Reopened a missing candidate save'
            }
        } elseif (!$r.bothPassed -or ($phase -eq 'restart' -and $r.downgrade.status -ne 'passed') -or
                ($phase -eq 'downgrade' -and $r.restart.status -ne 'passed')) {
            throw 'Restart and downgrade results must be independent'
        }
        "PASS $name $phase / $status ($reason)"
    }
    $template=[IO.File]::ReadAllText($upgrade)
    $ack='return true,ctx.stage'
    Assert-ReplayFailure nochange $template.Replace('if ctx.index==1 then','if false then').Replace('a,b,a+1','a,b,a') candidate unverified missing_save_change
    Assert-ReplayFailure noack $template.Replace($ack,"if ctx.stage=='restart' and ctx.index==3 then return true end; $ack") restart unverified probe_inconclusive
    Assert-ReplayFailure attempted $template.Replace($ack,"if ctx.stage=='downgrade' then pcall(dfhack.persistent.deleteSiteData,'probe') end; $ack") downgrade intervention replay_write
    Assert-ReplayFailure lostvalue $template.Replace($ack,"if ctx.stage=='downgrade' and ctx.site=='B' then expect(999) end; $ack") downgrade intervention client_test_failed

    $futureCore = Join-Path $work 'future-core'
    [void][IO.Directory]::CreateDirectory($futureCore)
    Copy-Item -LiteralPath (Join-Path $repo 'mod/anvilweave/scripts_modinstalled') -Destination $futureCore -Recurse
    $entry = Join-Path $futureCore 'scripts_modinstalled/anvilweave.lua'
    $source = [IO.File]::ReadAllText($entry)
    if (!$source.Contains('LIFECYCLE_API = 1')) { throw 'Missing lifecycle API marker' }
    [IO.File]::WriteAllText($entry,$source.Replace('LIFECYCLE_API = 1','LIFECYCLE_API = 2'))
    Assert-Case lifecycle @($orchard,$board) passed unverified lifecycle_api -CandidateCore $futureCore
    # Even with a known API, losing the lifecycle row must not count as a pass.
    $body = 'return runtime.lifecycle_report(id)'
    if (!$source.Contains($body)) { throw 'Missing lifecycle report marker' }
    [IO.File]::WriteAllText($entry,$source.Replace($body,"if id=='orchard' then return {mods={}} end; $body"))
    Assert-Case lostrow @($orchard,$board) passed intervention lifecycle_changed -CandidateCore $futureCore
    [IO.File]::WriteAllText($entry,$source)
    # A lost first notification and a detached hook both used to go unnoticed.
    $events = Join-Path $futureCore 'scripts_modinstalled/internal/anvilweave/host-events.lua'
    $normal = [IO.File]::ReadAllText($events)
    $load = "then callback('map_loaded')"
    $unload = "then callback('map_unloaded')"
    if (!$normal.Contains($load) -or !$normal.Contains($unload)) { throw 'Missing event fixture markers' }
    [IO.File]::WriteAllText($events,$normal.Replace($load,"then skipped=not skipped; if not skipped then callback('map_loaded') end"))
    Assert-Case delayed @($orchard,$board) passed intervention client_test_failed -CandidateCore $futureCore
    [IO.File]::WriteAllText($events,$normal.Replace($unload,"$unload; dfhack.onStateChange[tag]=nil"))
    Assert-Case detached @($orchard,$board) passed intervention client_test_failed -CandidateCore $futureCore
    $emptyProbe = "$work/empty.lua"
    [IO.File]::WriteAllText($emptyProbe,'return true')
    Assert-Case empty @($board) unverified unverified baseline_failed $emptyProbe -CarrySaves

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
