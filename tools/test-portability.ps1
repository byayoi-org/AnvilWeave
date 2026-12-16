# Compare a reviewed, unchanged SDK client set on two Lua runtimes.
[CmdletBinding(DefaultParameterSetName='Compare')]
param(
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Package,
    [Parameter(Mandatory)][string]$LockFile,
    [string]$Probe,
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
$sdk = Join-Path $repo 'sdk'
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

function Invoke-PortabilityRun([string]$Core,[string]$Version,[string]$Runtime) {
    $result = [ordered]@{
        simulatedDFHack=$Version; luaSha256=$null; scriptsSha256=$null; coreVersion=$null
        status='unverified'; reason='inputs'; passedOrders=@(); evidence=@()
    }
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
        $result.reason = 'sdk_preflight'
        & (Join-Path $sdk 'test-clients.ps1') -Trusted -Package $Package -Probe $Probe -CoreDirectory $Core `
            @arguments -DFHackVersion $Version | ForEach-Object { $log.Add([string]$_) }
        $result.status = 'passed'
        $result.reason = 'simulated_load_unload'
    } catch {
        $failure = $_.Exception.Message
        $log.Add($failure)
        if ($failure -match '^Client test failed ') {
            # Only classify explicit AW registration diagnostics. Report other failures for review.
            if ($failure -match 'registration/dependency: [^\r\n]*(?:AW profile [\w-]+|DF(?:Hack)?) requires ') {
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
    $result.evidence = @($log)
    foreach ($line in $log) {
        if (!$result.coreVersion -and $line -cmatch '(?m)(?:^|\)\. )AW (\S+) \| simulated DFHack ') {
            $result.coreVersion=$Matches[1]
        }
        if ($line -cmatch '^PASS (forward|reverse) A-B-A$') { $result.passedOrders += $Matches[1] }
    }
    $expected = if ($Package.Count -eq 1) { 'forward' } else { 'forward,reverse' }
    if ($result.status -eq 'passed' -and (!$result.coreVersion -or ($result.passedOrders -join ',') -cne $expected)) {
        $result.status = 'unverified'
        $result.reason = 'incomplete_evidence'
    }
    $result
}

if ($PSCmdlet.ParameterSetName -ne 'Lock' -and !$Trusted) {
    throw 'Review the core, packages, probe and runtimes. Pass -Trusted to run Lua. This is not a sandbox.'
}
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
    if (!$BaselineCoreDirectory) { $BaselineCoreDirectory = Join-Path $repo 'mod/anvilweave' }
    if (!$CandidateCoreDirectory) { $CandidateCoreDirectory = $BaselineCoreDirectory }
    $standalone = $PSCmdlet.ParameterSetName -eq 'Standalone'
    $runnerHash = $null
    if (!$standalone) {
        $Runner = (Get-Item -LiteralPath $Runner).FullName
        $runnerHash = (Get-PinnedFile $Runner).sha256
        $BaselineLua,$CandidateLua=$BaselineLuaDll,$CandidateLuaDll
    }
    $driver = @(foreach ($name in 'test-clients.ps1','test-clients.lua','Archive.ps1','aw.ps1') {
        Get-PinnedFile (Join-Path $sdk $name)
    })
    $baseline = Invoke-PortabilityRun $BaselineCoreDirectory $BaselineVersion $BaselineLua
    $candidate = Invoke-PortabilityRun $CandidateCoreDirectory $CandidateVersion $CandidateLua
    $ok = $baseline.status -eq 'passed' -and $candidate.status -eq 'passed'
    $record = [ordered]@{
        format='aw-portability/1'; utc=[DateTime]::UtcNow.ToString('o')
        standalone=[bool]$standalone; scope='simulated-windows-A-B-A'; realGameVerified=$false; independentAuthorVerified=$false
        lockSha256=$lockHash; inputs=$pins; runnerSha256=$runnerHash; sdkFiles=$driver
        baseline=$baseline; candidate=$candidate; bothPassed=$ok
    }
    Write-NewEvidence $Report $record
    $summary = "baseline=$($baseline.status) candidate=$($candidate.status) report=$Report"
    if (!$ok) { throw $summary }
    $summary
} finally {
    foreach ($handle in $handles) { $handle.Dispose() }
}
