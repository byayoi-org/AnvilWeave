# Compare two complete sets of trusted SDK archives. No player installation or site is used.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$CoreDirectory,
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Before,
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$After,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$LuaDll,
    [ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$DFHackVersion='53.18-r1',
    [switch]$Trusted,
    [switch]$Summary
)
$ErrorActionPreference='Stop'
if (!$Trusted) { throw 'Review both package sets, AW and the runtime first. -Trusted executes their Lua code. This is not a sandbox.' }
. (Join-Path $PSScriptRoot 'Archive.ps1')
$runtime=if ($Runner) { @{Runner=$Runner;LuaDll=$LuaDll} } else { @{Lua=$Lua} }
$runtime.CoreDirectory=$CoreDirectory
$runtime.DFHackVersion=$DFHackVersion
$handles=[Collections.Generic.List[IO.Stream]]::new()

function Read-ImpactSet([string[]]$Files) {
    $digests=@(foreach ($path in $Files) {
        Assert-AnvilPath $path $false
        $file=Get-Item -LiteralPath $path
        if ($file.Extension -ne '.zip' -or $file.Length -gt 32MB) { throw 'Invalid input archive' }
        $stream=[IO.File]::OpenRead($file.FullName)
        $handles.Add($stream)
        (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash.ToLowerInvariant()
    })
    $data=@{}
    & "$PSScriptRoot/test-clients.ps1" @runtime -Package $Files -Stage declarations -DeclarationEvidence $data -Trusted | Out-Null
    $f=$data.forward
    if (!$f.core -or $f.mods.Count -ne $Files.Count) { throw 'Missing declarations' }
    if ($Files.Count -gt 1) {
        $r=$data.reverse
        $forward=$f.mods | Sort-Object { $_.id } | ConvertTo-Json -Compress -Depth 8
        $reverse=$r.mods | Sort-Object { $_.id } | ConvertTo-Json -Compress -Depth 8
        if ($f.core -cne $r.core -or $f.policy -cne $r.policy -or $forward -cne $reverse) {
            throw 'Registration order changed the evidence'
        }
    }
    $index=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    for ($i=0;$i -lt $Files.Count;$i++) {
        $m=$f.mods[$i]
        $m.sha256=$digests[$i]
        $index.Add($m.id,$m)
    }
    [pscustomobject]@{core=$f.core;policy=$f.policy;index=$index}
}

function Get-OptionalTargets($Mod) {
    @($Mod.links | Where-Object { $_.kind -eq 'optional' -and $_.state -eq 'ready' } |
        Sort-Object { $_.target } | ForEach-Object { $_.target }) -join ','
}

function Compare-ImpactSets($Left,$Right) {
    if ($Left.core -cne $Right.core -or $Left.policy -cne $Right.policy) { throw 'Inconsistent AW or host' }
    $items=@{}
    $ids=@(@($Left.index.psbase.Keys)+@($Right.index.psbase.Keys) | Sort-Object -Unique)
    foreach ($id in $ids) {
        $a=$Left.index[$id]
        $b=$Right.index[$id]
        $changed=$a.sha256 -cne $b.sha256
        $contract=$a -and $b -and ($a.contract -cne $b.contract -or $a.profile -cne $b.profile -or
            $a.df -cne $b.df -or $a.dfhack -cne $b.dfhack)
        $action=if (!$b) { 'removed' }
            elseif ($b.registration -eq 'blocked') {
                if ($a.registration -eq 'blocked') { 'still_blocked' } else { 'blocked' }
            }
            elseif (!$a) { 'added' }
            elseif ($a.registration -eq 'blocked') { 'restored' }
            elseif ((Get-OptionalTargets $a) -cne (Get-OptionalTargets $b)) { 'optional' }
            elseif ($changed -or $contract) { 'review' }
            else { 'unaffected' }
        $items[$id]=[ordered]@{id=$id;action=$action;packageChanged=$changed;contractChanged=$contract
            before=$a;after=$b;chain=@($id)}
    }
    # Each owner is visited at most once. Unchanged clients with an updated
    # provider still warrant a functional test even if all ranges accept it.
    $queue=[Collections.Generic.Queue[string]]::new()
    foreach ($id in $ids) {
        if ($items[$id].action -in 'review','added','restored','optional') { $queue.Enqueue($id) }
    }
    while ($queue.Count) {
        $target=$queue.Dequeue()
        foreach ($id in $ids) {
            $row=$items[$id]
            if ($row.action -ne 'unaffected') { continue }
            foreach ($link in $row.after.links) {
                if ($link.target -ceq $target -and $link.state -eq 'ready') {
                    $row.action='compatible'
                    $row.chain=@($id)+$items[$target].chain
                    $queue.Enqueue($id)
                    break
                }
            }
        }
    }
    foreach ($id in $ids) {
        $row=$items[$id]
        if ($row.action -in 'blocked','still_blocked','restored') {
            $side=if ($row.action -eq 'restored') { 'before' } else { 'after' }
            $node=$row
            while ($node) {
                $edge=$node[$side].links | Where-Object { $_.kind -eq 'requires' -and $_.state -ne 'ready' } |
                    Sort-Object @{Expression={$_.state -eq 'blocked'}},{ $_.target } | Select-Object -First 1
                if (!$edge -or $edge.target -cin $row.chain) { break }
                $row.chain+=@($edge.target)
                if ($edge.state -ne 'blocked') { break }
                $node=$items[$edge.target]
            }
        }
        [pscustomobject]$row
    }
}

$result=[ordered]@{format='aw-package-impact/1';scope='simulated';dfhack=$DFHackVersion
    verdict='unverified';reason='inputs';mods=@();realGameVerified=$false}
try {
    $result.reason='before_incomplete'
    $left=Read-ImpactSet $Before
    $result.reason='after_incomplete'
    $right=Read-ImpactSet $After
    $result.reason='evidence_mismatch'
    $result.mods=@(Compare-ImpactSets $left $right)
    $result.core=$left.core
    if ($left.policy -ne 'supported') {
        $result.reason='host_unverified'
    } elseif (@($result.mods | Where-Object action -in 'blocked','still_blocked').Count) {
        $result.verdict='blocked'
        $result.reason='candidate_blocked'
    } elseif (@($result.mods | Where-Object action -ne 'unaffected').Count) {
        $result.verdict='review'
        $result.reason='packages_changed'
    } else {
        $result.verdict='unchanged'
        $result.reason='same_inputs'
    }
} catch {
    $collision=$_.Exception.Data['awCommandCollision']
    if ($collision) { $result.reason='command_collision';$result.collision=$collision }
    # Do not include local paths or client-provided messages in a shareable report.
    Write-Verbose $_.Exception.Message
} finally {
    foreach ($handle in $handles) { $handle.Dispose() }
}
if (!$Summary) { [pscustomobject]$result; return }
"Simulated registrations  $($result.verdict)  $($result.reason)"
if ($result.collision) { "$($result.collision.command)  $($result.collision.packages -join ', ')" }
foreach ($row in $result.mods) {
    $delta=if ($row.contractChanged) { '  declarations changed' }
        elseif ($row.packageChanged) { '  package changed' } else { '' }
    "[$($row.action)] $($row.chain -join ' -> ')$delta"
    foreach ($edge in $row.after.links) {
        if ($edge.state -ne 'ready') { "    $($edge.kind) $($edge.target) $($edge.range)  $($edge.state)" }
    }
}
