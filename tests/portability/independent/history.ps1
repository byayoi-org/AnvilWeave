# Run a frozen client and a generated setting probe against multiple unpacked cores.
# Every comparison starts with a separate pair of sites on the baseline core.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$SdkDirectory,
    [Parameter(Mandatory)][string[]]$BaselineCoreDirectory,
    [Parameter(Mandatory)][string]$CandidateCoreDirectory,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$BaselineVersion='53.17-r2',
    [string]$CandidateVersion='53.18-r1',
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$CandidateLuaDll,
    [switch]$Trusted
)
$ErrorActionPreference='Stop'
if (!$Trusted) { throw 'Review the cores, SDK and client first. Pass -Trusted to run.' }
$package=Join-Path $PSScriptRoot 'pantry-runway-1.0.0.zip'
if ((Get-FileHash -LiteralPath $package).Hash -cne '165163F6136D4FA31477F08130EB53D93990B94A8B53402D306B8FE67F542C7D') {
    throw 'Expected the original Pantry Runway archive'
}
$tool=Join-Path $SdkDirectory 'test-portability.ps1'
$dir=(New-Item -ItemType Directory -Path $OutputDirectory).FullName
$inputs=@{Package=$package;Probe="$dir/rounds.lua";LockFile="$dir/rounds.lock.json"}
& (Join-Path $SdkDirectory 'new-upgrade-probe.ps1') -ModId pantry_runway -Setting rounds -Default 4 -SiteA 6 -SiteB 3 -Updated 9 -Output $inputs.Probe
& $tool @inputs -CreateLock -Origin local
$lock=(Get-FileHash -LiteralPath $inputs.LockFile).Hash
$settings=@{BaselineVersion=$BaselineVersion;CandidateVersion=$CandidateVersion;CandidateCoreDirectory=$CandidateCoreDirectory}
if ($PSCmdlet.ParameterSetName -eq 'DLL') {
    $settings.Runner=$Runner
    $settings.BaselineLuaDll=$BaselineLuaDll
    $settings.CandidateLuaDll=$CandidateLuaDll
} else { $settings.BaselineLua=$settings.CandidateLua=$Lua }
$summary=@()
$target=$null
foreach ($core in $BaselineCoreDirectory) {
    $file="case-$($summary.Count+1).json"
    try {
        & $tool @inputs @settings -Trusted -BaselineCoreDirectory $core -CheckDowngrade -Report "$dir/$file"
    } catch {
        if (!(Test-Path -LiteralPath "$dir/$file") -or $_.Exception.Message -notmatch '^baseline=') { throw }
    }
    $r=Get-Content -LiteralPath "$dir/$file" -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($r.lockSha256 -cne $lock -or $r.realGameVerified -ne $false -or $r.independentAuthorVerified -ne $false) {
        throw "Invalid input evidence in $file"
    }
    if ($r.candidate.scriptsSha256) {
        $identity=$r.candidate.scriptsSha256 + '/' + $r.candidate.luaSha256
        if ($target -and $target -cne $identity) { throw 'Candidate changed during comparison' }
        $target=$identity
    }
    $summary+=[pscustomobject]@{file=$file;from=$r.baseline.coreVersion;to=$r.candidate.coreVersion
        baseline=$r.baseline.status;candidate=$r.candidate.status;restart=$r.restart.status
        downgrade=$r.downgrade.status;allPassed=$r.allPassed}
}
$summary | Export-Csv -LiteralPath "$dir/results.csv" -NoTypeInformation -Encoding UTF8 -NoClobber
if (!$summary.Count -or @($summary | Where-Object allPassed -ne $true).Count) {
    throw 'Incomplete upgrade history. Review results.csv and the corresponding JSON.'
}
"PASS $($summary.Count) separate upgrades with frozen settings and two independent readbacks"
