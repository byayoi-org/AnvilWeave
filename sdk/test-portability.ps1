# Compare a reviewed, unchanged SDK client set on two Lua runtimes.
[CmdletBinding(DefaultParameterSetName='Compare')]
param(
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Package,
    [Parameter(Mandatory)][string]$LockFile,
    [string]$Probe,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$CarrySaves,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$VerifyRestart,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$CheckDowngrade,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$DiagnoseUpdate,
    [Parameter(Mandatory,ParameterSetName='Lock')][switch]$CreateLock,
    [Parameter(Mandatory,ParameterSetName='Lock')][ValidateSet('example','author','local')][string]$Origin,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$Trusted,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Report,
    [Parameter(Mandatory,ParameterSetName='Standalone')][string]$BaselineLua,
    [Parameter(Mandatory,ParameterSetName='Standalone')][string]$CandidateLua,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$CandidateLuaDll,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$BaselineVersion,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$CandidateVersion,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][string]$BaselineCoreDirectory,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][string]$CandidateCoreDirectory
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$sdk = $PSScriptRoot
. (Join-Path $sdk 'Archive.ps1')

function Write-NewEvidence([string]$Path, $Data) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Data | ConvertTo-Json -Depth 10))
    $file = [IO.File]::Open($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path),
        [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
}

# Keep the reviewed files open for reading across both SDK invocations on Windows.
function Get-PinnedFile([string]$Path, [switch]$Archive) {
    Assert-AnvilPath $Path $false
    $item = Get-Item -LiteralPath $Path
    if ($Archive -and ($item.Extension -ne '.zip' -or $item.Length -gt 32MB)) {
        throw "Expected a ZIP up to 32 MiB at $Path"
    }
    $stream = [IO.File]::OpenRead($item.FullName)
    $handles.Add($stream)
    [ordered]@{name=$item.Name; bytes=$stream.Length; sha256=(Get-FileHash -InputStream $stream -Algorithm SHA256).Hash}
}

function Get-ScriptDigest([string]$Core) {
    $scripts = Join-Path $Core 'scripts_modinstalled'
    Assert-AnvilPath $scripts $true
    Assert-AnvilPath (Join-Path $scripts 'anvilweave.lua') $false
    $paths = [string[]]@(Get-AnvilSourcePaths $scripts '')
    [Array]::Sort($paths,[StringComparer]::Ordinal)
    $rows = foreach ($path in $paths) {
        (Get-FileHash -LiteralPath (Join-Path $scripts $path) -Algorithm SHA256).Hash + '  ' + $path
    }
    $manifest = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes(($rows -join "`n")))
    try { (Get-FileHash -InputStream $manifest -Algorithm SHA256).Hash } finally { $manifest.Dispose() }
}

function Get-Transfers([hashtable]$Sites) {
    foreach ($order in 'forward','reverse') {
        if (!$Sites.ContainsKey($order)) { continue }
        $stream = [IO.MemoryStream]::new($Sites[$order],$false)
        try {
            [ordered]@{order=$order; bytes=$stream.Length; sha256=(Get-FileHash -InputStream $stream -Algorithm SHA256).Hash}
        } finally { $stream.Dispose() }
    }
}

function Invoke-PortabilityRun([string]$Core,[string]$Version,[string]$Runtime,[string]$Stage) {
    $result = [ordered]@{
        simulatedDFHack=$Version; luaSha256=$null; scriptsSha256=$null; coreVersion=$null
        status='unverified'; reason='inputs'; passedOrders=@(); evidence=@(); lifecycle=@()
    }
    if ($Stage -eq 'candidate' -and $baseline.status -ne 'passed') {
        $result.reason = 'baseline_failed'
        return $result
    }
    $reopen = $Stage -in 'restart','downgrade'
    if ($reopen -and $candidate.status -ne 'passed') {
        $result.reason = 'candidate_failed'
        return $result
    }
    $observations = @{}
    if ($DiagnoseUpdate) { $result.declarations=@{} }
    $log = [Collections.Generic.List[string]]::new()
    try {
        if ($standalone) {
            $Runtime = (Get-Command -Name $Runtime -CommandType Application | Select-Object -First 1).Source
            $arguments = @{Lua=$Runtime}
        } else {
            $arguments = @{Runner=$Runner; LuaDll=$Runtime}
        }
        $result.luaSha256 = (Get-PinnedFile $Runtime).sha256
        $result.scriptsSha256 = Get-ScriptDigest $Core
        if ($reopen) {
            $reference = if ($Stage -eq 'restart') { $candidate } else { $baseline }
            if ($result.luaSha256 -cne $reference.luaSha256 -or $result.scriptsSha256 -cne $reference.scriptsSha256) {
                $result.reason = 'environment_changed'
                return $result
            }
            $arguments.SiteTransfer = $updatedSites
        } else {
            $arguments.SiteTransfer = $siteData
            if ($Stage -eq 'candidate' -and $VerifyRestart) { $arguments.CandidateTransfer = $updatedSites }
        }
        if ($DiagnoseUpdate) { $arguments.DeclarationEvidence=$result.declarations }
        $result.reason = 'sdk_preflight'
        & (Join-Path $sdk 'test-clients.ps1') -Trusted -Package $Package -Probe $Probe -CoreDirectory $Core `
            @arguments -DFHackVersion $Version -Stage $Stage -Observations $observations | ForEach-Object { $log.Add([string]$_) }
        $result.status = 'passed'
        $result.reason = if ($reopen) { "simulated_${Stage}_readback" }
            elseif ($Stage -eq 'candidate') { 'simulated_save_upgrade' } else { 'simulated_load_unload' }
    } catch {
        $failure = $_.Exception.Message
        $log.Add($failure)
        if ($_.Exception.Data['awCommandCollision']) {
            $result.reason='command_collision'
            $result.collision=$_.Exception.Data['awCommandCollision']
        } elseif ($failure -match '^Client test failed ') {
            # Only classify explicit AW registration diagnostics. Report other failures for review.
            if ($failure -match 'Unverified AW lifecycle API') {
                $result.reason = 'lifecycle_api'
            } elseif ($failure -match 'Unsupported AW API|Unsupported test Lua version') {
                $result.reason = 'runtime_api'
            } elseif ($failure -match 'Read-only replay attempted a site write') {
                $result.status = 'intervention'
                $result.reason = 'replay_write'
            } elseif ($failure -match 'Upgrade probe must return true|Replay probe must acknowledge its stage') {
                $result.reason = 'probe_inconclusive'
            } elseif ($failure -match 'Upgrade needs persisted data') {
                $result.reason = 'empty_sites'
            } elseif ($failure -match 'registration/dependency: [^\r\n]*(?:AW profile [\w-]+|DF(?:Hack)?) requires ') {
                $result.status = 'unsupported'
                $result.reason = 'declared_host_requirement'
            } elseif ($failure -match 'registration/dependency: [\w-]+: missing [\w-]+ ') {
                $result.reason = 'missing_dependency'
            } elseif ($failure -match 'registration/dependency: [\w-]+: requires [\w-]+ .+, found ') {
                $result.status = 'unsupported'
                $result.reason = 'declared_dependency_version'
            } else {
                $result.status = 'intervention'
                $result.reason = 'client_test_failed'
            }
        }
    }
    if ($DiagnoseUpdate -and $result.reason -in 'declared_host_requirement','declared_dependency_version','missing_dependency') {
        # These legacy categories parse human-readable logs. Never use them to attribute an update failure.
        $result.status='intervention'
        $result.reason='client_test_failed'
    }
    $result.evidence = @($log)
    foreach ($line in $log) {
        if (!$result.coreVersion -and $line -cmatch '(?m)(?:^|\)\. )AW (\S+) \| simulated DFHack ') {
            $result.coreVersion=$Matches[1]
        }
    }
    foreach ($order in 'forward','reverse') {
        if (!$observations.ContainsKey($order)) { continue }
        $obs = $observations[$order]
        if ($result.coreVersion -cne $obs.core) { continue }
        $result.passedOrders += $order
        $result.lifecycle += $obs.lifecycle
    }
    $expected = if ($Package.Count -eq 1) { 'forward' } else { 'forward,reverse' }
    if ($result.status -eq 'passed' -and (!$result.coreVersion -or ($result.passedOrders -join ',') -cne $expected)) {
        $result.status = 'unverified'
        $result.reason = 'incomplete_evidence'
    }
    if ($reopen -and $result.status -eq 'passed' -and $result.coreVersion -cne $reference.coreVersion) {
        $result.status = 'unverified'
        $result.reason = 'environment_changed'
    }
    if ($baseline -and $baseline.status -eq 'passed' -and $result.status -eq 'passed' -and
        ($baseline.lifecycle | ConvertTo-Json -Compress) -cne ($result.lifecycle | ConvertTo-Json -Compress)) {
        $result.status='intervention'
        $result.reason='lifecycle_changed'
    }
    if ($DiagnoseUpdate -and $result.declarations.forward) {
        $codes=@($result.declarations.forward.mods | ForEach-Object { $_.codes })
        if ($codes -contains 'missing') {
            $result.status='unverified'
            $result.reason='missing_dependency'
        } elseif ($codes -contains 'version') {
            $result.status='unsupported'
            $result.reason='declared_dependency_version'
        } elseif ($codes -contains 'profile' -or $codes -contains 'dfhack' -or $codes -contains 'df') {
            $result.status='unsupported'
            $result.reason='declared_host_requirement'
        }
    }
    $result
}

if ($PSCmdlet.ParameterSetName -ne 'Lock' -and !$Trusted) {
    throw 'Review the core, packages, probe and runtimes. Pass -Trusted to run Lua. This is not a sandbox.'
}
if ($DiagnoseUpdate -and ($VerifyRestart -or $CheckDowngrade)) {
    throw 'Use diagnose-update.ps1 for host diagnosis. Run restart and downgrade checks separately.'
}
if ($CheckDowngrade) { $VerifyRestart = $true }
if ($VerifyRestart) { $CarrySaves = $true }
if ($CarrySaves -and !$Probe) { throw '-CarrySaves requires -Probe to check saved values before writing.' }
$handles = [Collections.Generic.List[IO.Stream]]::new()
try {
    $files = @(foreach ($path in $Package) { Get-PinnedFile $path -Archive })
    $check = if ($Probe) { Get-PinnedFile $Probe }
    $pins = [ordered]@{format='aw-client-lock/1'; origin=$Origin; packages=$files; probe=$check}
    if ($PSCmdlet.ParameterSetName -eq 'Lock') {
        if (!$CreateLock) { throw 'Use -CreateLock to record inputs without executing Lua.' }
        $pins.origin = $Origin.ToLowerInvariant()
        Write-NewEvidence $LockFile $pins
        return
    }

    $lockHash = (Get-PinnedFile $LockFile).sha256
    $saved = Get-Content -LiteralPath $LockFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $pins.origin = $saved.origin
    if ($saved.origin -isnot [string] -or $saved.origin -cnotin @('example','author','local') -or
        ($saved | ConvertTo-Json -Depth 6 -Compress) -cne ($pins | ConvertTo-Json -Depth 6 -Compress)) {
        throw 'Input lock mismatch. Verify archive order, names, SHA-256 and optional probe before running.'
    }
    if (Test-Path -LiteralPath $Report) { throw 'Use a new report path to preserve prior evidence.' }
    if (!$BaselineCoreDirectory) {
        $BaselineCoreDirectory = Join-Path $repo 'mod/anvilweave'
        if (!(Test-Path -LiteralPath $BaselineCoreDirectory)) {
            throw 'Pass -BaselineCoreDirectory with the path to the extracted anvilweave directory.'
        }
    }
    if (!$CandidateCoreDirectory) { $CandidateCoreDirectory = $BaselineCoreDirectory }
    $standalone = $PSCmdlet.ParameterSetName -eq 'Standalone'
    $runnerHash = $null
    if (!$standalone) {
        $Runner = (Get-Item -LiteralPath $Runner).FullName
        $runnerHash = (Get-PinnedFile $Runner).sha256
        $BaselineLua,$CandidateLua=$BaselineLuaDll,$CandidateLuaDll
    }
    $filesToPin = @('test-portability.ps1','test-clients.ps1','test-clients.lua','client-state.lua','Archive.ps1','aw.ps1','HostReview.ps1','templates/alias.lua.in')
    if ($DiagnoseUpdate) { $filesToPin += 'update-evidence.lua','diagnose-update.ps1','UpdateDiagnosis.ps1' }
    $driver = @(foreach ($name in $filesToPin) {
        Get-PinnedFile (Join-Path $sdk $name)
    })
    $siteData = @{}
    $updatedSites = @{}
    $baseline = $null
    $before = if ($CarrySaves) { 'baseline' } else { 'fresh' }
    $after = if ($CarrySaves) { 'candidate' } else { 'fresh' }
    $baseline = Invoke-PortabilityRun $BaselineCoreDirectory $BaselineVersion $BaselineLua $before
    $transfers = @(Get-Transfers $siteData)
    if ($DiagnoseUpdate) {
        # Use exactly the same baseline bytes for control and candidate. A process
        # receives only a temporary copy per registration order.
        $control = Invoke-PortabilityRun $BaselineCoreDirectory $CandidateVersion $CandidateLua $after
    }
    $candidate = Invoke-PortabilityRun $CandidateCoreDirectory $CandidateVersion $CandidateLua $after
    if ($VerifyRestart) {
        $changed = @(Get-Transfers $updatedSites)
        if ($candidate.status -eq 'passed') {
            foreach ($i in 0..($transfers.Count-1)) {
                if ($changed.Count -ne $transfers.Count -or $changed[$i].order -cne $transfers[$i].order -or
                    $changed[$i].sha256 -ceq $transfers[$i].sha256) {
                    $candidate.status='unverified'
                    $candidate.reason='missing_save_change'
                    break
                }
            }
        }
    }
    $ok = $baseline.status -eq 'passed' -and $candidate.status -eq 'passed'
    $record = [ordered]@{
        format='aw-portability/1'; utc=[DateTime]::UtcNow.ToString('o')
        standalone=[bool]$standalone; scope='simulated-windows-A-B-A'; realGameVerified=$false; independentAuthorVerified=$false
        lockSha256=$lockHash; inputs=$pins; runnerSha256=$runnerHash; sdkFiles=$driver
        carrySaves=[bool]$CarrySaves; transfers=$transfers
        baseline=$baseline; candidate=$candidate; bothPassed=$ok
    }
    $summary = "baseline=$($baseline.status) candidate=$($candidate.status)"
    if ($VerifyRestart) {
        $record.candidateTransfers = $changed
        $record.restart = Invoke-PortabilityRun $CandidateCoreDirectory $CandidateVersion $CandidateLua 'restart'
        $ok = $ok -and $record.restart.status -eq 'passed'
        $summary += " restart=$($record.restart.status)"
        if ($CheckDowngrade) {
            # Reopen an independent copy of the candidate's exact output, never the restart process's data.
            $record.downgrade = Invoke-PortabilityRun $BaselineCoreDirectory $BaselineVersion $BaselineLua 'downgrade'
            $ok = $ok -and $record.downgrade.status -eq 'passed'
            $summary += " downgrade=$($record.downgrade.status)"
        }
    }
    if ($DiagnoseUpdate) {
        . (Join-Path $sdk 'UpdateDiagnosis.ps1')
        $record.control = $control
        $record.diagnosis = Get-AnvilUpdateDiagnosis $record
        $ok = $record.diagnosis.verdict -in 'keep','update_aw'
        $summary += " control=$($control.status) verdict=$($record.diagnosis.verdict) reason=$($record.diagnosis.reason)"
        foreach ($mod in $record.diagnosis.mods) {
            Write-Output "[$($mod.verdict)] $($mod.id)  $($mod.reason)"
        }
        Write-Output $record.diagnosis.advice
    }
    $record.allPassed = $ok
    Write-NewEvidence $Report $record
    $summary += " report=$Report"
    if (!$ok) { throw $summary }
    $summary
} finally {
    foreach ($handle in $handles) { $handle.Dispose() }
}
