# Compare frozen 1.54.1 with a 53.18-capable standard core on simulated Windows hosts.
# The only client inputs are the pinned examples and local variants made below.
[CmdletBinding()]
param(
    [string]$SdkDirectory=(Join-Path $PSScriptRoot '../../sdk'),
    [Parameter(Mandatory)][string]$BaselineCoreDirectory,
    [Parameter(Mandatory)][string]$CandidateCoreDirectory,
    [string]$Lua='lua',
    [switch]$Trusted
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
if (!$Trusted) { throw 'Review the SDK, cores, Lua and fixtures first. Use -Trusted to run.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$tool=Join-Path $SdkDirectory 'diagnose-update.ps1'
$locker=Join-Path $SdkDirectory 'test-portability.ps1'
$orchard=Join-Path $repo 'tests/fixtures/clients/orchard-2.0.0.zip'
$board=Join-Path $repo 'tests/fixtures/clients/stock-board-1.0.0.zip'
if ((Get-FileHash -LiteralPath $orchard).Hash -ne '71f165125cfadb5371d55f8a1c56f9c4acb61eb4a93e9a05680a437eca93388b' -or
    (Get-FileHash -LiteralPath $board).Hash -ne 'f8c6433aa55edfed751b95964e403cab7b44117905108f7aac8aec536aff5a1a') {
    throw 'Expected the original Orchard and Stock Board packages'
}
$work=Join-Path $repo ('dist/aw-diagnosis/tests/'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$options=@{
    BaselineCoreDirectory=$BaselineCoreDirectory; CandidateCoreDirectory=$CandidateCoreDirectory
    BaselineVersion='53.17-r2'; CandidateVersion='53.18-r1'; Lua=$Lua
}

function New-ClientFixture($Name,$From,$To,[switch]$BoardClient) {
    $path=Join-Path $work "$Name.zip"
    if ($BoardClient) { $source=$board; $entry='stock-board/scripts_modinstalled/stock-board.lua' }
    else { $source=$orchard; $entry='orchard/scripts_modinstalled/orchard.lua' }
    Copy-Item -LiteralPath $source -Destination $path
    $zip=[IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $file=$zip.GetEntry($entry)
        $reader=[IO.StreamReader]::new($file.Open())
        try { $text=$reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($BoardClient) { $text=$text.Replace("optional={orchard='^2.0.0'},",'') }
        if (!$text.Contains($From)) { throw "Missing fixture marker in $entry" }
        $file.Delete()
        $writer=[IO.StreamWriter]::new($zip.CreateEntry($entry).Open())
        try { $writer.Write($text.Replace($From,$To)) } finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
    $path
}

function Assert-Diagnosis([string]$Name,[string[]]$Packages,[string]$Verdict,
                          [string]$Target='53.18-r1',[string]$Probe,[switch]$CarrySaves,
                          [string]$Candidate=$CandidateCoreDirectory) {
    $inputs=@{Package=$Packages;LockFile="$work/$Name.lock.json"}
    if ($Probe) { $inputs.Probe=$Probe }
    & $locker @inputs -CreateLock -Origin local | Out-Null
    $report="$work/$Name.json"
    $run=$options.Clone()
    $run.CandidateVersion=$Target
    $run.CandidateCoreDirectory=$Candidate
    if ($CarrySaves) { $run.CarrySaves=$true }
    $failure=$null
    try { & $tool @inputs @run -Trusted -Report $report | Out-Null }
    catch { $failure=$_.Exception.Message }
    $pass=$Verdict -in 'keep','update_aw'
    if (!(Test-Path -LiteralPath $report) -or $pass -eq [bool]$failure) {
        throw "Unexpected driver completion for $Name ($Verdict) $failure"
    }
    $r=Get-Content -LiteralPath $report -Encoding UTF8 -Raw | ConvertFrom-Json
    $d=$r.diagnosis
    if ($r.allPassed -isnot [bool] -or $r.allPassed -ne $pass -or $d.verdict -cne $Verdict -or !$d.reason) {
        throw "$Name expected $Verdict, got $($d.verdict) ($($d.reason))"
    }
    if ($r.realGameVerified -ne $false -or $r.independentAuthorVerified -ne $false) {
        throw "The simulated local test overstated verification for $Name"
    }
    if ($d.mods.Count -ne $Packages.Count -or @($d.mods | Where-Object { !$_.id -or !$_.reason -or !$_.verdict }).Count) {
        throw "Incomplete diagnosis for $Name"
    }
    $orchardRow=$d.mods | Where-Object id -eq 'orchard'
    if (!$orchardRow -or $orchardRow.verdict -cne $Verdict) {
        throw "Wrong diagnosis for Orchard in $Name"
    }
    if ($Verdict -eq 'dependency') {
        $targetId=if ($Name -eq 'version') { 'stock_board' } else { 'uninstalled' }
        if ($orchardRow.target -cne $targetId) { throw "Wrong dependency target for $Name" }
    }
    $review=@($d.mods | Where-Object verdict -eq 'author_review')
    if ($Verdict -eq 'author_review') {
        if ($review.Count -ne 1 -or $review[0].id -cne 'orchard' -or !$review[0].reason) {
            throw "$Name must identify only the direct constraint owner"
        }
    } elseif ($review.Count) { throw "Unexpected author attribution for $Name" }
    if ($CarrySaves -and (!$r.carrySaves -or $r.transfers.Count -ne 2)) { throw "Missing save evidence for $Name" }
    if ($Name -eq 'probe' -and ($r.candidate.passedOrders -join ',') -cne 'forward') {
        throw 'Expected the probe to fail only on reversed target registration'
    }
    if ($Name -eq 'regression' -and ($r.control.status -cne 'passed' -or $r.candidate.status -ceq 'passed')) {
        throw 'Expected the candidate alone to fail'
    }
    if ($Name -in 'profile_change','older_core') {
        if ($r.baseline.status -cne 'passed' -or $r.control.status -cne 'unsupported' -or $r.candidate.status -cne 'passed') {
            throw "The $Name fixture must isolate a false update recommendation"
        }
        if ($Name -eq 'profile_change' -and
            $r.control.declarations.forward.mods[0].profile -ceq $r.candidate.declarations.forward.mods[0].profile) {
            throw 'The same ZIP should change its declared profile between cores'
        }
        if ($Name -eq 'older_core' -and $r.candidate.coreVersion -cne '1.54.0') {
            throw 'The synthetic downgrade did not reach the client runner'
        }
    }
    if ($Name -in 'feature_change','dependency_change','profile_change' -and $d.reason -cne 'declaration_changed') {
        throw "Expected declaration change for $Name"
    }
    if ($Name -eq 'optional_loss' -and ($d.reason -cne 'capability_review' -or
        $r.candidate.declarations.forward.mods[0].codes -cnotcontains 'fallback')) {
        throw 'Expected a review of the optional dependency warning'
    }
    if ($Name -eq 'direct' -and $d.reason -cne 'host_access') { throw 'Expected direct host review' }
    if ($Name -eq 'order_change' -and $d.reason -cne 'order_mismatch') { throw 'Expected registration order mismatch' }
    if ($pass) {
        if ($r.baseline.status -cne 'passed' -or $r.candidate.status -cne 'passed' -or
            $r.baseline.scriptsSha256 -cne $r.control.scriptsSha256 -or !$r.control.scriptsSha256 -or
            $r.candidate.scriptsSha256 -ceq $r.control.scriptsSha256 -or
            $r.control.simulatedDFHack -cne $Target -or $r.candidate.simulatedDFHack -cne $Target -or
            $r.control.luaSha256 -cne $r.candidate.luaSha256 -or !$r.control.luaSha256) {
            throw "Environment comparison is not controlled for $Name"
        }
        if (($r.control.status -ceq 'passed') -ne ($Verdict -eq 'keep')) {
            throw "Inconsistent old-core result for $Name"
        }
    }
    "PASS diagnosis $Name $($d.verdict) ($($d.reason))"
}

function Assert-RejectedInput($Name,$Inputs,[switch]$Trusted) {
    $report="$work/$Name.json"
    $failed=$false
    try { & $tool @Inputs @options -Trusted:$Trusted -Report $report | Out-Null }
    catch { $failed=$true }
    if (!$failed -or (Test-Path -LiteralPath $report)) { throw "Expected refusal without a diagnosis for $Name" }
    "PASS refused $Name"
}

$candidateMain = [IO.File]::ReadAllText((Join-Path $CandidateCoreDirectory 'scripts_modinstalled/anvilweave.lua'))
if ($candidateMain -cnotmatch "(?m)^VERSION = '(\d+\.\d+\.\d+)'") { throw 'Expected AW candidate version' }
$release=$Matches[1]
$requires="requires={anvilweave='^1.42.0'},"
$profile=New-ClientFixture profile $requires "$requires compatibility={profile='fortress-lua'},"
$profileChange=New-ClientFixture profile_change $requires "$requires compatibility=aw.VERSION~='$release' and {profile='fortress-lua'} or nil,"
$featureChange=New-ClientFixture feature_change $requires "$requires compatibility={profile='fortress-lua',features=aw.VERSION~='$release' and {legacy={dfhack='53.17-r2'}} or nil},"
$depChange=New-ClientFixture dependency_change $requires "$requires compatibility={profile='fortress-lua'}, optional=aw.VERSION~='$release' and {legacy='^1.0.0'} or nil,"
$optionalLoss=New-ClientFixture optional_loss $requires "$requires compatibility={profile='fortress-lua'}, optional={anvilweave='1.54.1'},"
$direct=New-ClientFixture direct 'start=function(m)' "start=function(m) local host=dfhack.getDFHackVersion()"
$orderChange=New-ClientFixture order_change $requires "$requires compatibility=aw.check('stock_board') and {df='53.17'} or nil,"
$strict=New-ClientFixture strict $requires "$requires compatibility={df='53.17'},"
$combined=New-ClientFixture combined $requires "$requires compatibility={profile='fortress-lua',dfhack='53.17-r2'},"
# Register the consumer first. Its own error is indirect; the hard limit belongs to Orchard.
$consumer=New-ClientFixture consumer "requires={anvilweave='^1.30.0'}," "requires={anvilweave='^1.30.0',orchard='^2.0.0'}," -BoardClient
$absent=New-ClientFixture absent $requires "requires={anvilweave='^1.42.0',uninstalled='*'},"
$wrongVersion=New-ClientFixture wrong_version $requires "requires={anvilweave='^1.42.0',stock_board='^9.0.0'},"
$priorLimit=New-ClientFixture prior_limit $requires "$requires compatibility={df='53.16'},"
$fault=New-ClientFixture fault 'start=function(m)' "start=function(m) if dfhack.getDFHackVersion()=='53.18-r1' then error('test start failure') end"
$plain=New-ClientFixture plain 'lifecycle=aw.LIFECYCLE_API==1' 'lifecycle=false'
$upgrade=Join-Path $SdkDirectory 'upgrade-probe.lua'
# This is a failing probe with realistic diagnostic text. It is not a declared DFHack limit.
$spoof="$work/probe.lua"
[IO.File]::WriteAllText($spoof,@'
local aw, ctx = ...
if ctx.order=='reverse' and ctx.phase=='loaded' and dfhack.getDFHackVersion()=='53.18-r1' then
    error('orchard registration/dependency: orchard  DFHack requires 53.17-r2, found 53.18-r1')
end
return true
'@)
$regression="$work/regression.lua"
[IO.File]::WriteAllText($regression,"local aw=...; assert(aw.VERSION~='$release','candidate regression')")
$broken="$work/baseline.lua"
[IO.File]::WriteAllText($broken,"assert(dfhack.getDFHackVersion()~='53.17-r2','baseline failure')")

$previousTemp,$previousTmp=$env:TEMP,$env:TMP
try {
    $env:TEMP=$env:TMP=$work
    Assert-Diagnosis portable @($profile) update_aw
    Assert-Diagnosis carry @($profile,$board) update_aw -Probe $upgrade -CarrySaves
    Assert-Diagnosis original @($orchard,$board) keep -Target '53.17-r1'
    Assert-Diagnosis explicit @($board,$strict) author_review
    Assert-Diagnosis combined @($consumer,$combined) author_review
    Assert-Diagnosis missing @($absent) dependency
    Assert-Diagnosis version @($wrongVersion,$board) dependency
    Assert-Diagnosis prior @($priorLimit) unverified
    Assert-Diagnosis unsupported @($profile) unverified -Target '53.99-r1'
    Assert-Diagnosis unknown @($orchard) unverified
    Assert-Diagnosis unmanaged @($plain) unverified -Target '53.17-r1'
    Assert-Diagnosis startup @($fault) unverified
    Assert-Diagnosis probe @($orchard,$board) unverified -Probe $spoof
    Assert-Diagnosis regression @($orchard) unverified -Target '53.17-r1' -Probe $regression
    Assert-Diagnosis baseline @($profile) unverified -Probe $broken

    $locked=@{Package=@($orchard,$board);LockFile="$work/original.lock.json"}
    Assert-RejectedInput permission $locked
    $locked.Package=@($board,$orchard)
    Assert-RejectedInput reordered $locked -Trusted
    $changed=Join-Path $work 'orchard-2.0.0.zip'
    Copy-Item -LiteralPath $orchard -Destination $changed
    $bytes=[IO.File]::ReadAllBytes($changed)
    $bytes[50]=$bytes[50] -bxor 1
    [IO.File]::WriteAllBytes($changed,$bytes)
    $locked.Package=@($changed,$board)
    Assert-RejectedInput changed $locked -Trusted
    $locked.Package=@($orchard,$board)
    $locked.Probe=$spoof
    Assert-RejectedInput added_probe $locked -Trusted

    # Same ZIP and passing candidate, but the client removed its own requirement.
    Assert-Diagnosis profile_change @($profileChange) unverified
    Assert-Diagnosis feature_change @($featureChange) unverified
    Assert-Diagnosis dependency_change @($depChange) unverified
    Assert-Diagnosis optional_loss @($optionalLoss) unverified
    Assert-Diagnosis direct @($direct) unverified -Target '53.17-r1'
    Assert-Diagnosis order_change @($orderChange,$board) unverified -Target '53.17-r1'

    # Only change the version in a throwaway copy. This is not a real historical core.
    $older=Join-Path $work 'synthetic-older'
    [void][IO.Directory]::CreateDirectory($older)
    Copy-Item -LiteralPath (Join-Path $CandidateCoreDirectory 'scripts_modinstalled') -Destination $older -Recurse
    $entry=Join-Path $older 'scripts_modinstalled/anvilweave.lua'
    $source=[IO.File]::ReadAllText($entry)
    [IO.File]::WriteAllText($entry,$source.Replace("VERSION = '$release'","VERSION = '1.54.0'"))
    Assert-Diagnosis older_core @($profile) unverified -Candidate $older
    "PASS diagnosis evidence in $work"
} finally {
    $env:TEMP,$env:TMP=$previousTemp,$previousTmp
}
