[CmdletBinding(DefaultParameterSetName='synthetic')]
param(
    [string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'),
    [Parameter(ParameterSetName='synthetic')][string]$FixtureDirectory,
    [Parameter(Mandatory,ParameterSetName='replay')][string]$Before,
    [Parameter(Mandatory,ParameterSetName='replay')][string]$After
)
$ErrorActionPreference='Stop'
$tool=(Get-Item -LiteralPath (Join-Path $SdkRoot 'Compare-Conflicts.ps1')).FullName

# A supplied pair is read in place. Check conservation of every row in both
# directions, then return the forward comparison for the caller's assertions.
function Test-ConflictPair($First,$Second) {
    $r=& $tool -Before $First -After $Second
    $back=& $tool -Before $Second -After $First -Json | ConvertFrom-Json
    $c=$r.counts
    if ($r.format -cne 'aw-conflict-compare/1' -or $c.added -ne $back.counts.disappeared -or
        $c.disappeared -ne $back.counts.added -or $c.persistent -ne $back.counts.persistent -or
        $c.changed -ne $back.counts.changed -or $c.uncertain -ne $back.counts.uncertain -or
        $r.items.Count -ne $c.added+$c.disappeared+$c.persistent+$c.changed+$c.uncertain -or
        $r.before.findings -ne @($r.items | Where-Object before).Count -or
        $r.after.findings -ne @($r.items | Where-Object after).Count) {
        throw 'Comparison lost observations or depended on argument chronology'
    }
    $r
}
if ($PSCmdlet.ParameterSetName -eq 'replay') {
    Test-ConflictPair $Before $After
    return
}

$base=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../dist/conflict-guidance/sdk-work'))
$work=Join-Path $base ([guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $work) { throw 'Fixture directory exists' }
[void][IO.Directory]::CreateDirectory($work)
$first=Join-Path $work 'before.tsv'
$second=Join-Path $work 'after.tsv'
$other=Join-Path $work 'variant.tsv'
$packages=@("P`tAlpha`t0`t1`t0","P`talpha`t2`t0`t?","P`tB`t2147483647`t1`t2")
$shared="F`taw`tversion`tblocked`tcheck`tAlpha`towner`tprovider`t>=1.0.0`t?"
$shadow="F`tlive`tentry_shadowed`tobserved`tinspect`tAlpha,B`t?`tdemo`tactive > installed`t?"
$key="F`tlive`thotkey_overlap`tpotential`tcheck`talpha,B`t?`tCtrl-X`tfoo | bar`t*"
function New-ConflictSample([string[]]$P,[string[]]$F) {
    $head="AWCS1`t20241231T235958Z`t1.58.1`t53.13`t53.13-r1`tworld`t0`tobserved`t$($P.Count)`t$($F.Count)"
    (@($head)+$P+$F -join "`n")+"`n"
}
function Test-Variant([string]$Text,[switch]$Invalid) {
    [IO.File]::WriteAllText($other,$Text)
    try { $r=& $tool -Before $first -After $other }
    catch {
        if (!$Invalid -or $_.Exception.Message -cnotmatch 'AWCS1') { throw }
        return
    }
    if ($Invalid) { throw 'Accepted malformed snapshot' }
    $r
}
$variant=$shared.Replace('blocked','potential')
$baseline=New-ConflictSample $packages @($shared,$shared,$variant,$shadow)
$candidate=(New-ConflictSample $packages[2,0,1] @(
    $variant.Replace('check','recheck'),$shared,$shadow.Replace('Alpha,B','B,Alpha'),$shared,$key
)).Replace('20241231','20240229').Replace('1.58.1','1.60.0').Replace('53.13','53.14').Replace("`n","`r`n")
[IO.File]::WriteAllText($first,$baseline)
[IO.File]::WriteAllText($second,$candidate)
$hash=(Get-FileHash -LiteralPath $first,$second).Hash
$r=Test-ConflictPair $first $second
$c=$r.counts
if ($r.partial -or $r.packageChanges.Count -or $c.added -ne 2 -or $c.disappeared -ne 1 -or
    $c.changed -ne 1 -or $c.persistent -ne 2 -or $c.uncertain -or
    ($r.items | Where-Object status -eq changed).after.action -cne 'recheck') { throw 'Bad multiset comparison' }
$summary=& $tool -Before $first -After $second -Summary
if ($summary -notmatch '消失不代表' -or $summary -notmatch 'Alpha,B' -or
    (Compare-Object $hash (Get-FileHash -LiteralPath $first,$second).Hash)) { throw 'Summary or read-only guarantee failed' }
foreach ($o in $candidate.Replace('world','title'),$candidate.Replace("world`t0","world`t1"),$candidate.Replace('1.60.0','?')) {
    $r=Test-Variant $o
    if (!$r.partial -or $r.counts.uncertain -ne 6) { throw 'Incompatible scope or truncated data' }
}
$r=Test-Variant $candidate.Replace('foo | bar','$(throw "interpreted")')
if (($r.items | Where-Object code -eq hotkey_overlap).detail -cne '$(throw "interpreted")') {
    throw 'Snapshot contents must remain literal data'
}
foreach ($status in 'partial','unavailable') {
    $r=Test-Variant $candidate.Replace("observed`t3","$status`t3")
    if (!$r.partial -or $r.counts.uncertain -ne 1 -or $r.counts.added -ne 1 -or
        ($r.items | Where-Object status -eq uncertain).code -cne 'hotkey_overlap') {
        throw 'Shortcut coverage changed unrelated verdicts'
    }
}
foreach ($damaged in @(
    $candidate.Replace("Alpha`t0`t1`t0","Alpha`t?`t1`t0")
    $candidate.Replace("Alpha`t0`t1`t0","Alpha`t0`t1`t?")
    $candidate.Replace("Alpha`t0`t1`t0","Alpha`t1`t1`t0")
    $candidate.Replace("Alpha`t0`t1`t0","Alpha`t0`t1`t1")
    $candidate.Replace("Alpha`t0`t1`t0","Alpha`t0`t0`t?")
    (New-ConflictSample ($packages+@($packages[0])) @($key))
    (New-ConflictSample $packages[1,2] @($key))
)) {
    $r=Test-Variant $damaged
    if (!$r.partial -or $r.counts.added -ne 1 -or $r.counts.disappeared -or
        @($r.items | Where-Object { 'Alpha' -cin $_.packages -and $_.status -ne 'uncertain' }).Count) {
        throw 'Changed, missing, duplicate or unknown builds must only affect the related packages'
    }
}
$r=Test-Variant (New-ConflictSample $packages @($key.Replace('potential','unknown'),$shared.Replace("Alpha`towner","?`towner")))
if ($r.counts.uncertain -ne 2 -or $r.counts.added) { throw 'Unknown classification or unbound finding' }

# An unknown winner changes both the package list and the peer scope. Retain
# the two observations without reporting either as added or disappeared.
$otherLoser=$shadow.Replace('Alpha,B','alpha,B')
$otherScope=$shadow.Replace('active > installed','installed > installed')
$otherEntry=$shadow.Replace('demo','press')
$unresolved="F`tlive`tentry_shadowed`tunknown`tcheck_source`tAlpha`t?`tdemo`tactive`t?"
[IO.File]::WriteAllText($first,(New-ConflictSample $packages @($shadow,$otherLoser,$otherScope,$otherEntry)))
foreach ($code in 'entry_shadowed','entry_unresolved','resolution_changed') {
    $snapshot=New-ConflictSample $packages @($unresolved.Replace('entry_shadowed',$code),$otherLoser)
    [IO.File]::WriteAllText($other,$snapshot)
    $r=Test-ConflictPair $first $other
    $old=@($r.items | Where-Object { $_.before -and $_.status -eq 'uncertain' })
    if ($r.counts.uncertain -ne 2 -or $r.counts.disappeared -ne 2 -or $r.counts.persistent -ne 1 -or
        $r.counts.added -or $old.Count -ne 1 -or 'entry_unresolved' -notin $old[0].reasons -or
        $old[0].detail -cne 'active > installed' -or $old[0].subject -cne 'demo') {
        throw 'Unknown entry attribution affected the wrong package, command or scope'
    }
}
$r=Test-Variant (New-ConflictSample $packages @($shadow,$unresolved))
if ($r.counts.persistent -ne 1 -or $r.counts.uncertain -ne 1 -or $r.counts.disappeared -ne 3) {
    throw 'Matched observations or independent same-name entries were downgraded'
}
[IO.File]::WriteAllText($first,(New-ConflictSample $packages @($key)))
foreach ($different in $key.Replace('foo | bar','foo / action'),$key.Replace('*','dwarfmode')) {
    $r=Test-Variant (New-ConflictSample $packages @($different))
    if ($r.counts.added -ne 1 -or $r.counts.disappeared -ne 1) {
        throw 'The commands and the focus must be part of shortcut identity'
    }
}
[IO.File]::WriteAllText($first,(New-ConflictSample $packages @()))
$r=Test-Variant (New-ConflictSample @($packages[0],$packages[1].Replace("2`t0","3`t0"),"P`tC`t1`t0`t?") @())
if ($r.items.Count -or $r.packageChanges.Count -ne 3 -or
    ($r.packageChanges | Where-Object status -eq added).id -cne 'C' -or
    ($r.packageChanges | Where-Object status -eq removed).id -cne 'B' -or
    ($r.packageChanges | Where-Object status -eq changed).id -cne 'alpha') { throw 'Package-only changes were lost' }
$empty=New-ConflictSample @() @()
[IO.File]::WriteAllText($first,$empty)
$r=Test-Variant $empty
if ($r.items.Count -or $r.packageChanges.Count -or $r.partial) { throw 'Empty observations do not round trip' }
$max=New-ConflictSample @(foreach ($n in 1..1024) { "P`tp$n`t1`t0`t?" }) (@($key.Replace('alpha,B','p1,p2'))*384)
$r=Test-Variant $max
if ($r.items.Count -ne 384 -or $r.counts.uncertain -ne 384) { throw 'Valid maximum counts failed' }

foreach ($bad in @(
    ''
    ('X'*(512KB+1))
    ([string][char]0xfeff+$baseline)
    $baseline.Replace('Alpha','café')
    $baseline.Replace('AWCS1','AWCS2')
    $baseline.Replace('20241231','20250229')
    $baseline.Replace('235958','240000')
    $baseline.Replace('53.13','53/13')
    $baseline.Replace('world','other')
    $baseline.Replace('observed','invalid')
    $baseline.Replace("world`t0","world`t9")
    $baseline.Replace("observed`t3","observed`t1025")
    $baseline.Replace("3`t4`n","3`t385`n")
    $baseline.Replace("3`t4`n","3`t3`n")
    $baseline.Replace('2147483647','2147483648')
    $baseline.Replace("0`t?`n","0`t3`n")
    $baseline.Replace('Alpha,B','Alpha,Alpha')
    $baseline.Replace('Alpha,B','Alpha,missing')
    $baseline.Replace('owner',((1..65) -join ','))
    $baseline.Replace('owner','')
    $baseline.Replace('owner',"owner`tother")
    $baseline.Replace('live','offline')
    $baseline.Replace('version','v-1')
    $baseline.Replace('blocked','invalid')
    $baseline.Replace('check','invalid action')
    $baseline.Replace('provider','x'*256)
    $baseline.Replace('provider','')
    $baseline.Replace('provider',"provider`r")
    $baseline.TrimEnd()
    ($baseline+"`n")
)) {
    Test-Variant $bad -Invalid
}

if ($FixtureDirectory) {
    $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FixtureDirectory)
    $one=Join-Path $dest 'before.tsv'
    $two=Join-Path $dest 'after.tsv'
    if ((Test-Path -LiteralPath $one) -or (Test-Path -LiteralPath $two)) { throw 'Fixture output exists' }
    [void][IO.Directory]::CreateDirectory($dest)
    [IO.File]::WriteAllText($one,$baseline)
    [IO.File]::WriteAllText($two,$candidate)
}
'PASS AWCS1 comparison, scope, package drift, duplicate rows, read-only replay and malformed inputs'
