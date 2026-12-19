# Compare two explicit local AWCS1 observations. Nothing in a snapshot is
# interpreted as a command, a secondary filename or a module to load.
[CmdletBinding(DefaultParameterSetName='object')]
param(
    [Parameter(Mandatory,Position=0)][string]$Before,
    [Parameter(Mandatory,Position=1)][string]$After,
    [Parameter(ParameterSetName='summary')][switch]$Summary,
    [Parameter(ParameterSetName='json')][switch]$Json
)
$ErrorActionPreference='Stop'
$ordinal=[StringComparer]::Ordinal
$idPattern='\A[A-Za-z0-9_.-]{1,128}\z'
$labelPattern='\A[a-z][a-z0-9_]{0,47}\z'

function Read-ConflictFile([string]$Path) {
    if ($Path -match '^[\\/]{2}|::|[\x00-\x1f]') { throw 'Expected a local snapshot file.' }
    $provider=$drive=$null
    $resolved=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path,[ref]$provider,[ref]$drive)
    if ($provider.Name -ne 'FileSystem' -or $resolved -match '^[\\/]{2}' -or $drive.DisplayRoot -match '^[\\/]{2}' -or
        ($IsWindows -and $resolved.Substring(2).Contains(':'))) { throw 'Expected a local snapshot file.' }
    $file=[IO.FileInfo]::new($resolved)
    if (!$file.Exists -or $file.Length -lt 1 -or $file.Length -gt 512KB) { throw 'Missing, empty or oversized AWCS1 file.' }
    $item=$file
    while ($item) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkTarget) {
            throw 'Use ordinary local files without links.'
        }
        $item=if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
    }
    $bytes=[byte[]]::new($file.Length)
    $stream=$file.Open([IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $pos=0
        while ($pos -lt $bytes.Length) {
            $n=$stream.Read($bytes,$pos,$bytes.Length-$pos)
            if (!$n) { throw 'Snapshot changed during comparison.' }
            $pos+=$n
        }
        if ($stream.Length -ne $bytes.Length) { throw 'Snapshot changed during comparison.' }
    } finally { $stream.Dispose() }
    # Byte-preserving decode first. ASCII.GetString would turn bad bytes into
    # the protocol's '?' placeholder before validation.
    $text=[Text.Encoding]::Latin1.GetString($bytes)
    if ($text.Contains("`r")) {
        if ($text -cmatch '(?<!\r)\n') { throw 'Mixed AWCS1 line endings.' }
        $text=$text.Replace("`r`n","`n")
    }
    if (!$text.EndsWith("`n") -or $text -cmatch '[^\x20-\x7e\t\n]') {
        throw 'Expected printable ASCII AWCS1 with a final newline and no BOM.'
    }
    $text.Substring(0,$text.Length-1)
}

function Read-ConflictNumber([string]$Text,[int]$Limit) {
    if ($Text -cnotmatch '\A[0-9]{1,10}\z' -or [long]$Text -gt $Limit) { throw 'Invalid AWCS1 number.' }
    [int]$Text
}

function Read-ConflictIds([string]$Text,$RequiredPackages) {
    if ($Text -ceq '?') { return }
    $ids=$Text.Split([char]',',65)
    if ($ids.Count -gt 64) { throw 'Too many IDs in an AWCS1 list.' }
    $seen=[Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($id in $ids) {
        if ($id -cnotmatch $idPattern -or !$seen.Add($id) -or
            ($null -ne $RequiredPackages -and !$RequiredPackages.ContainsKey($id))) {
            throw 'Invalid, repeated or unlisted AWCS1 identifier.'
        }
        $id
    }
}

function Read-ConflictSnapshot($Path) {
    $lines=(Read-ConflictFile $Path).Split([char]10,1410)
    $h=$lines[0].Split([char]9,11)
    $utc=[datetime]::MinValue
    if ($h.Count -ne 10 -or $h[0] -cne 'AWCS1' -or
        ![datetime]::TryParseExact($h[1],"yyyyMMdd'T'HHmmss'Z'",[cultureinfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None,[ref]$utc) -or
        $h[5] -cnotin 'title','world' -or $h[6] -cnotin '0','1' -or
        $h[7] -cnotin 'observed','partial','unavailable') { throw 'Invalid or unsupported AWCS1 header.' }
    foreach ($v in $h[2..4]) {
        if ($v -cnotmatch '\A(?:[A-Za-z0-9_.+-]{1,64}|\?)\z') { throw 'Invalid AWCS1 host version.' }
    }
    $np=Read-ConflictNumber $h[8] 1024
    $nf=Read-ConflictNumber $h[9] 384
    if ($lines.Count -ne 1+$np+$nf) { throw 'Incorrect AWCS1 row counts.' }
    $pkgs=[Collections.Generic.Dictionary[string,object]]::new($ordinal)
    $groups=[Collections.Generic.Dictionary[string,object]]::new($ordinal)
    $unresolved=[Collections.Generic.HashSet[string]]::new($ordinal)
    for ($i=1; $i -le $np; $i++) {
        $p=$lines[$i].Split([char]9,6)
        if ($p.Count -ne 5 -or $p[0] -cne 'P' -or $p[1] -cnotmatch $idPattern -or $p[3] -cnotin '0','1' -or
            ($p[3] -eq '0' -and $p[4] -cne '?')) { throw "Invalid AWCS1 package at line $($i+1)." }
        $disk=if ($p[2] -cne '?') { Read-ConflictNumber $p[2] 2147483647 }
        $world=if ($p[4] -cne '?') { Read-ConflictNumber $p[4] 2147483647 }
        if (!$pkgs.ContainsKey($p[1])) { $pkgs[$p[1]]=[Collections.Generic.List[object]]::new() }
        $pkgs[$p[1]].Add([pscustomobject]@{disk=$disk;active=$p[3] -eq '1';world=$world})
    }
    for ($i=$np+1; $i -lt $lines.Count; $i++) {
        $f=$lines[$i].Split([char]9,11)
        if ($f.Count -ne 10 -or $f[0] -cne 'F' -or $f[1] -cnotin 'aw','live' -or
            $f[2] -cnotmatch $labelPattern -or $f[3] -cnotin 'blocked','observed','potential','informational','unknown' -or
            $f[4] -cnotmatch $labelPattern -or '' -cin $f -or $f[7].Length -gt 255 -or
            $f[8].Length -gt 255 -or $f[9].Length -gt 255) {
            throw "Invalid AWCS1 finding at line $($i+1)."
        }
        $packages=@(Read-ConflictIds $f[5] $pkgs)
        $owners=@(Read-ConflictIds $f[6] $null)
        # Keep package order to preserve which entry was shadowed. Tabs
        # cannot occur in values, so even arbitrary punctuation is unambiguous.
        $key=$f[1,2,5,6,7,8,9] -join "`t"
        if (!$groups.ContainsKey($key)) {
            # Losing entry identity survives losing the winner and its scope.
            # Use it only to qualify one-sided evidence, never to pair rows.
            $entry=if ($f[1] -ceq 'live' -and $packages.Count -and
                $f[2] -cin 'entry_shadowed','entry_unresolved','resolution_changed','scope_override') {
                $scope=($f[8] -split ' > ',2)[0]
                $packages[0],$f[7],$scope -join "`t"
            }
            $groups[$key]=[pscustomobject]@{
                source=$f[1];code=$f[2];packages=$packages;owners=$owners
                subject=$f[7];detail=$f[8];focus=$f[9];entry=$entry
                states=[Collections.Generic.List[string]]::new()
            }
        }
        if ($groups[$key].entry -and ($f[3] -ceq 'unknown' -or $f[2] -cin 'entry_unresolved','resolution_changed')) {
            [void]$unresolved.Add($groups[$key].entry)
        }
        $groups[$key].states.Add($f[3]+"`t"+$f[4])
    }
    [pscustomobject]@{
        header=[pscustomobject]@{utc=$h[1];aw=$h[2];df=$h[3];dfhack=$h[4];scope=$h[5]
            partial=$h[6] -eq '1';shortcuts=$h[7];packages=$np;findings=$nf}
        packages=$pkgs;groups=$groups;unresolved=$unresolved
    }
}

function Get-ConflictPackageReasons($Old,$New) {
    if (!$Old.Count) { 'package_added' }
    if (!$New.Count) { 'package_removed' }
    if ($Old.Count -gt 1 -or $New.Count -gt 1) { 'duplicate_id' }
    foreach ($p in ($Old+$New)) {
        if ($null -eq $p.disk -or ($p.active -and $null -eq $p.world)) { 'build_unknown'; break }
    }
    if ($Old.Count -ne 1 -or $New.Count -ne 1) { return }
    $a,$b=$Old[0],$New[0]
    if ($null -ne $a.disk -and $null -ne $b.disk -and $a.disk -ne $b.disk) { 'disk_changed' }
    if ($a.active -ne $b.active) { 'active_changed' }
    if ($null -ne $a.world -and $null -ne $b.world -and $a.world -ne $b.world) { 'world_changed' }
}

function New-ConflictItem($Group,$Gaps,$Old,$New) {
    $a=if ($Old) {
        $kind,$action=$Old.Split([char]9)
        [pscustomobject]@{classification=$kind;action=$action}
    }
    $b=if ($New) {
        $kind,$action=$New.Split([char]9)
        [pscustomobject]@{classification=$kind;action=$action}
    }
    if (($a -and $a.classification -eq 'unknown') -or ($b -and $b.classification -eq 'unknown')) {
        $Gaps=$Gaps+'classification_unknown'
    }
    $status=if ($Gaps.Count) { 'uncertain' }
        elseif (!$Old) { 'added' }
        elseif (!$New) { 'disappeared' }
        elseif ($Old -ceq $New) { 'persistent' }
        else { 'changed' }
    [pscustomobject]@{
        status=$status;source=$Group.source;code=$Group.code;packages=$Group.packages;owners=$Group.owners
        subject=$Group.subject;detail=$Group.detail;focus=$Group.focus
        before=$a;after=$b;reasons=$Gaps
    }
}

function Compare-ConflictSnapshots($Left,$Right) {
    $a,$b=$Left.header,$Right.header
    $common=@(
        if ($a.partial -or $b.partial) { 'snapshot_partial' }
        if ($a.scope -cne $b.scope) { 'scope_changed' }
        if ('?' -cin $a.aw,$a.df,$a.dfhack,$b.aw,$b.df,$b.dfhack) { 'host_unknown' }
    )
    $keysIncomplete=$a.shortcuts -cne 'observed' -or $b.shortcuts -cne 'observed'
    $ids=[Collections.Generic.SortedSet[string]]::new($ordinal)
    $ids.UnionWith($Left.packages.get_Keys())
    $ids.UnionWith($Right.packages.get_Keys())
    $differences=[Collections.Generic.Dictionary[string,object]]::new($ordinal)
    $packageChanges=@(foreach ($id in $ids) {
        $old=@(foreach ($p in $Left.packages[$id]) { $p })
        $new=@(foreach ($p in $Right.packages[$id]) { $p })
        $why=@(Get-ConflictPackageReasons $old $new)
        if (!$why.Count) { continue }
        $differences[$id]=$why
        $status=if ($common.Count -or 'duplicate_id' -in $why -or 'build_unknown' -in $why) { 'uncertain' }
            elseif (!$old.Count) { 'added' }
            elseif (!$new.Count) { 'removed' }
            else { 'changed' }
        [pscustomobject]@{id=$id;status=$status;before=$old;after=$new;reasons=$common+$why}
    })

    $keys=[Collections.Generic.SortedSet[string]]::new($ordinal)
    $keys.UnionWith($Left.groups.get_Keys())
    $keys.UnionWith($Right.groups.get_Keys())
    $items=@(foreach ($key in $keys) {
        $prior,$later=$Left.groups[$key],$Right.groups[$key]
        $g=if ($prior) { $prior } else { $later }
        $gaps=@(
            $common
            if (!$g.packages.Count) { 'unmapped' }
            foreach ($id in $g.packages) {
                if ($differences.ContainsKey($id)) { $differences[$id] }
            }
            if ($keysIncomplete -and $g.code -ceq 'hotkey_overlap') { 'shortcuts_incomplete' }
        )
        $gaps=@($gaps | Sort-Object -Unique)
        # Treat rows as a multiset. Consume identical copies before pairing
        # remaining classification/action variants in deterministic order.
        $remaining=[Collections.Generic.List[string]]::new()
        if ($later) { $remaining.AddRange($later.states); $remaining.Sort($ordinal) }
        $oldOnly=[Collections.Generic.List[string]]::new()
        if ($prior) {
            $prior.states.Sort($ordinal)
            foreach ($state in $prior.states) {
                if ($remaining.Remove($state)) { New-ConflictItem $g $gaps $state $state }
                else { $oldOnly.Add($state) }
            }
        }
        for ($i=0; $i -lt [math]::Max($oldOnly.Count,$remaining.Count); $i++) {
            $old=if ($i -lt $oldOnly.Count) { $oldOnly[$i] }
            $new=if ($i -lt $remaining.Count) { $remaining[$i] }
            $reasons=$gaps
            if ($g.entry -and ((!$new -and $Right.unresolved.Contains($g.entry)) -or
                              (!$old -and $Left.unresolved.Contains($g.entry)))) {
                $reasons=$gaps+'entry_unresolved'
            }
            New-ConflictItem $g $reasons $old $new
        }
    })
    $counts=[pscustomobject]@{added=0;disappeared=0;changed=0;persistent=0;uncertain=0}
    foreach ($item in $items) { $counts.($item.status)++ }
    $reasons=@(
        $common
        if ($keysIncomplete) { 'shortcuts_incomplete' }
        if ($packageChanges.Count -and 'uncertain' -in $packageChanges.status) { 'package_incomplete' }
        if ($counts.uncertain) { 'finding_incomplete' }
    )
    [pscustomobject]@{
        format='aw-conflict-compare/1';before=$a;after=$b;partial=$reasons.Count -gt 0;reasons=$reasons
        packageChanges=$packageChanges;counts=$counts;items=$items
    }
}

function Format-ConflictComparison($Report) {
    $statuses=@{added='新增';disappeared='消失';changed='变化';persistent='持续';uncertain='证据不足';removed='移除'}
    $labels=@{
        snapshot_partial='原快照不完整';scope_changed='标题与世界范围不同';host_unknown='宿主或 AW 版本未知'
        shortcuts_incomplete='快捷键覆盖不全';package_incomplete='部分包记录无法核对';finding_incomplete='部分发现无法核对'
        package_added='前一份缺包';package_removed='后一份缺包';duplicate_id='包 ID 重复';build_unknown='构建号未知'
        disk_changed='磁盘构建变化';world_changed='世界构建变化';active_changed='启用状态变化'
        unmapped='尚未关联模组包';classification_unknown='分类未知';entry_unresolved='另一份快照中同一入口的来源不明'
    }
    function Format-Reasons($Reasons) {
        if ($Reasons.Count) { '  ·  '+(($Reasons | ForEach-Object { $labels[$_] }) -join '、') }
    }
    function Format-PackageRows($Rows) {
        if (!$Rows.Count) { return '未见' }
        $values=foreach ($p in $Rows) {
            $disk=if ($null -ne $p.disk) { $p.disk } else { '?' }
            $world=if (!$p.active) { '未启用' } elseif ($null -ne $p.world) { $p.world } else { '?' }
            "磁盘 $disk / 世界 $world"
        }
        $values -join '，'
    }
    function Format-State($State) {
        if (!$State) { return '未见' }
        "$($State.classification) / $($State.action)"
    }
    $c=$Report.counts
    $lines=@(
        foreach ($key in 'before','after') {
            $h=$Report.$key
            $title=if ($key -eq 'before') { '前' } else { '后' }
            $scope=if ($h.scope -eq 'world') { '世界' } else { '标题' }
            "[$title] $($h.utc)  $scope  AW $($h.aw)  DF $($h.df)  DFHack $($h.dfhack)  $($h.packages) 个包"
        }
        "新增 $($c.added)  消失 $($c.disappeared)  变化 $($c.changed)  持续 $($c.persistent)  证据不足 $($c.uncertain)"
        if ($Report.partial) { "核对范围有限$(Format-Reasons $Report.reasons)" }
        foreach ($p in $Report.packageChanges) {
            "[模组包 · $($statuses[$p.status])] $($p.id)  $(Format-PackageRows $p.before) → $(Format-PackageRows $p.after)$(Format-Reasons $p.reasons)"
        }
        foreach ($row in $Report.items) {
            $fields=@($row.packages -join ','; $row.owners -join ','; $row.subject; $row.detail; $row.focus)
            $info=($fields | Where-Object { $_ -and $_ -cne '?' }) -join ' · '
            "[$($statuses[$row.status])] $($row.source) $($row.code)  $info  $(Format-State $row.before) → $(Format-State $row.after)$(Format-Reasons $row.reasons)"
        }
        '新增或消失只描述两份记录的差别。消失不代表已经修复，快照无法确认是否由更新引起。请在同一测试存档和界面复验。'
    )
    $lines -join [Environment]::NewLine
}

$left=Read-ConflictSnapshot $Before
$right=Read-ConflictSnapshot $After
$result=Compare-ConflictSnapshots $left $right
if ($Summary) { Format-ConflictComparison $result }
elseif ($Json) { $result | ConvertTo-Json -Depth 8 -Compress }
else { $result }
