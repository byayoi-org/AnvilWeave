# Run trusted, frozen AI trial inputs with either an extracted SDK or the repository.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$SdkDirectory,
    [Parameter(Mandatory)][string]$BaselineCoreDirectory,
    [Parameter(Mandatory)][string]$CandidateCoreDirectory,
    [Parameter(Mandatory)][string]$Orchard,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$CandidateLuaDll,
    [switch]$OldHostControl,
    [switch]$Trusted
)
$ErrorActionPreference='Stop'
if (!$Trusted) { throw 'Inspect all inputs first. Pass -Trusted to execute Lua.' }
$tool = Join-Path $SdkDirectory 'test-portability.ps1'
$a = Join-Path $PSScriptRoot 'hearth-quota-0.1.0.zip'
$b = Join-Path $PSScriptRoot 'tap-ledger-0.1.0.zip'
$first = Join-Path $PSScriptRoot 'a.lua'
$second = Join-Path $PSScriptRoot 'b.lua'
$replay = Join-Path $PSScriptRoot 'replay.lua'
$pantry = Join-Path $PSScriptRoot 'pantry-runway-1.0.0.zip'
$forecast = Join-Path $PSScriptRoot 'pantry-probe.lua'
$pins = @{
    $pantry='165163F6136D4FA31477F08130EB53D93990B94A8B53402D306B8FE67F542C7D'
    $forecast='08BBC9A6456219E8D4F0A5141C635D4FC30302EA9C332F2323994CE7A0585272'
    $a='0B4CDEC11FD955D9462D08367EE6A80C019C811D4D055C8E757ACB01816C6CF0'
    $b='994C954987DBA15DFA5FF661AB92C5AB6EE04A50B0071C297F684F5F36F825A8'
    $first='AFEC8A6D0B29927219ED586C0D884DCFF55D0B81C9C2370E7F483EACDCC0C446'
    $second='784D22B8FF9AC42AF5880544DB1F656F092EA3CDB24D9CC7CF5218783DC5813F'
    $Orchard='71F165125CFADB5371D55F8A1C56F9C4ACB61EB4A93E9A05680A437ECA93388B'
}
foreach ($file in $pins.Keys) {
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $pins[$file]) {
        throw "Trial input changed: $file"
    }
}
$folder = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
$options = @{
    BaselineCoreDirectory=$BaselineCoreDirectory; CandidateCoreDirectory=$CandidateCoreDirectory
    BaselineVersion='53.17-r2'; CandidateVersion='53.18-r1'
}
if ($PSCmdlet.ParameterSetName -eq 'DLL') {
    $options.Runner=$Runner
    $options.BaselineLuaDll=$BaselineLuaDll
    $options.CandidateLuaDll=$CandidateLuaDll
} else { $options.BaselineLua=$options.CandidateLua=$Lua }
function Test-Trial([string]$Name,[string[]]$Clients,[string]$Probe,[switch]$Carry,[switch]$Reopen) {
    $inputs=@{Package=$Clients;Probe=$Probe;LockFile="$folder/$Name.lock.json"}
    & $tool @inputs -CreateLock -Origin local
    if ($OldHostControl) {
        # Same host change, but leave AW at the older version first. Reuse this exact lock.
        $before=$options.Clone()
        $before.CandidateCoreDirectory=$BaselineCoreDirectory
        $control="$folder/$Name-control.json"
        try {
            & $tool @inputs @before -Trusted -CarrySaves:$Carry -Report $control
            throw 'Expected the old core to reject the simulated target host'
        } catch { if ($_.Exception.Message -notmatch 'baseline=passed candidate=unsupported') { throw } }
        $blocked=Get-Content -LiteralPath $control -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($blocked.candidate.reason -ne 'declared_host_requirement') { throw 'Unexpected failure reason' }
    }
    $report="$folder/$Name.json"
    & $tool @inputs @options -Trusted -CarrySaves:$Carry -CheckDowngrade:$Reopen -Report $report
    $result=Get-Content -LiteralPath $report -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$result.bothPassed -or !$result.allPassed -or $result.realGameVerified -or $result.independentAuthorVerified -or
        $result.carrySaves -ne [bool]$Carry) { throw "Incomplete $Name" }
    $orders=if ($Clients.Count -eq 1) { 1 } else { 2 }
    $sides=@($result.baseline,$result.candidate)
    if ($Reopen) {
        $sides += $result.restart,$result.downgrade
        if ($result.candidateTransfers.Count -ne $orders -or
            $result.restart.scriptsSha256 -cne $result.candidate.scriptsSha256 -or
            $result.downgrade.scriptsSha256 -cne $result.baseline.scriptsSha256) { throw "Reopened wrong environment for $Name" }
    }
    foreach ($side in $sides) {
        if ($Probe -eq $forecast -and @($side.evidence | Where-Object { $_ -match 'FOOD=0 DRINK=0 .*forecast verified' }).Count -ne 3*$orders) {
            throw 'Expected known empty FOOD and DRINK with a verified forecast on every load'
        }
        if ($side.passedOrders.Count -ne $orders -or $side.lifecycle.Count -ne $orders*$Clients.Count) {
            throw "Incomplete order evidence for $Name"
        }
        foreach ($row in $side.lifecycle) {
            if (!$row.managed -or $row.loads -ne 3 -or $row.unloads -ne 3) { throw "Incomplete lifecycle for $($row.id)" }
        }
    }
    if ($Carry -and ($result.transfers.Count -ne $orders -or
        ($orders -gt 1 -and $result.transfers[0].sha256 -eq $result.transfers[1].sha256))) { throw "Bad save evidence for $Name" }
    if ($OldHostControl) {
        if ($blocked.lockSha256 -ne $result.lockSha256 -or $blocked.candidate.luaSha256 -ne $result.candidate.luaSha256 -or
            $blocked.candidate.scriptsSha256 -eq $result.candidate.scriptsSha256 -or
            ($blocked.transfers.sha256 -join ',') -ne ($result.transfers.sha256 -join ',')) {
            throw "Control does not isolate the core change for $Name"
        }
    }
}
Test-Trial census @($a) $first
Test-Trial drinks @($b) $second
Test-Trial provider @($b,$Orchard) $second
Test-Trial upgrade @($a,$b,$Orchard) $replay -Carry -Reopen
Test-Trial fallback @($a,$b) $replay -Carry -Reopen
Test-Trial pantry @($pantry) $forecast -Carry
Test-Trial coexist @($pantry,$Orchard) $forecast -Carry
$generated = "$folder/rounds.lua"
& (Join-Path $SdkDirectory 'new-upgrade-probe.ps1') -ModId pantry_runway -Setting rounds -Default 4 -SiteA 6 -SiteB 3 -Updated 9 -Output $generated
Test-Trial rounds @($pantry) $generated -Carry -Reopen
'PASS independent AI trial regression'
