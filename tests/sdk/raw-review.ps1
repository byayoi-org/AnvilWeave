# Exercise the installed entry point with disposable, synthetic RAW fixtures.
[CmdletBinding()]
param([string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'))
$ErrorActionPreference='Stop'
$review=(Get-Item -LiteralPath (Join-Path $SdkRoot 'PackageReview.ps1')).FullName
$base=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../dist/conflict-next/raw'))
$work=Join-Path $base ([guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $work) { throw 'Fixture directory exists' }
function Write-RawSample($Package,$Name,$Text) {
    $root=Join-Path $work $Package
    $dest=Join-Path "$root/objects" $Name
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    [IO.File]::WriteAllText("$root/info.txt","[ID:$Package]")
    [IO.File]::WriteAllText($dest,$Text)
}
function Get-RawState {
    foreach ($file in (Get-ChildItem -LiteralPath $work -File -Recurse | Sort-Object FullName)) {
        "$($file.FullName) $($file.LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $file.FullName).Hash)"
    }
}
function Get-RawClashes($Report) {
    $Report.findings | Where-Object code -eq 'raw_duplicate' | ForEach-Object evidence
}
$first=@'
forest

[OBJECT:CREATURE]
[CREATURE:BEAR]
 [NAME:bear:bears:bear]
[CREATURE:ANY]
 [COPY_TAGS_FROM:BEAR]
[CREATURE:CLONE]
 [NAME:one:ones:one]
[SELECT_CREATURE:BEAR]
 [GO_TO_END]
 [NAME:patched]
'@
Write-RawSample left forest.txt ($first.Replace("`r`n","`n").Replace("`n","`r`n"))
Write-RawSample right lake.txt @'
lake
[OBJECT:CREATURE]
[CREATURE:BEAR]
 [NAME:bear:bears:bear]
[CREATURE:CLONE]
 [NAME:two:twos:two]
[CREATURE:bear]
 [NAME:case:cases:case]
'@
Write-RawSample left patches.txt @'
patches
[OBJECT:CREATURE]
[SELECT_CREATURE:BEAR]
[PLUS_CREATURE:CLONE]
[CUT_CREATURE:ANY]
[GO_TO_TAG:CREATURE:BEAR]
[COPY_TAGS_FROM:BEAR]
[APPLY_CREATURE_VARIATION:BEAR]
example text [CREATURE:BEAR]
'@
Write-RawSample left entity.txt "[OBJECT:ENTITY]`n[ENTITY:BEAR]`n[CREATURE:BEAR]`n[TRANSLATION:BEAR]"
Write-RawSample right tools.txt "[OBJECT:ITEM][ITEM_TOOL:BEAR][NAME:a][ITEM_WEAPON:BEAR][NAME:b]"
Write-RawSample left items.txt "[OBJECT:ITEM]`n[ITEM_TOOL:BEAR]`n[TOOL_USE:ANY]"
Write-RawSample left lang.txt "[OBJECT:LANGUAGE]`n[SYMBOL:BEAR][WORD:BEAR][TRANSLATION:BEAR]"
Write-RawSample right colors.txt "[OBJECT:DESCRIPTOR_COLOR]`n[COLOR:BEAR]`n[WORD:BEAR]"
Write-RawSample left body.txt "[OBJECT:BODY]`n[BODY:BEAR]`n[BODYGLOSS:BEAR:foot:paw:feet:paws]"
Write-RawSample left nested/ignore.txt "[OBJECT:CREATURE]`n[CREATURE:BEAR]"
Write-RawSample right ignored.lua "error('do not execute')"
$before=Get-RawState
$left="$work/left"
$right="$work/right"
$r=& $review -Path $left,$right
$clashes=@(Get-RawClashes $r)
if ($r.partial -or $r.compatibility -cne 'unknown' -or $clashes.Count -ne 3 -or
    ($r.packages.rawFiles -join ',') -cne '6,3' -or ($r.packages.rawDefinitions -join ',') -cne '10,6') {
    throw 'Definition counts, reference exclusion or scope are wrong'
}
$bear=$clashes | Where-Object { $_.token -ceq 'CREATURE' -and $_.id -ceq 'BEAR' }
if ($bear.object -cne 'CREATURE' -or $bear.content -cne 'same' -or $bear.definitions.Count -ne 2 -or
    ($bear.definitions.line | Sort-Object) -join ',' -ne '3,4' -or
    'objects/forest.txt' -notin $bear.definitions.path -or 'objects/lake.txt' -notin $bear.definitions.path -or
    $bear.definitions[0].sha256 -cnotmatch '^[a-f0-9]{64}$' -or
    $bear.definitions[0].sha256 -cne $bear.definitions[1].sha256) {
    throw 'Incorrect identical block evidence or line numbers'
}
if (($clashes | Where-Object id -ceq 'CLONE').content -cne 'different' -or
    ($clashes | Where-Object token -ceq 'ITEM_TOOL').content -cne 'different') { throw 'Expected two differences' }
$json=& $review -Path $right,$left -Json
if ($json.Contains($work) -or $json.Contains('NAME:bear')) { throw 'Do not disclose full paths or raw source' }
$again=@(Get-RawClashes ($json | ConvertFrom-Json))
if ($again.Count -ne 3 -or @($again | Where-Object content -eq 'same').Count -ne 1) { throw 'Order dependent' }
if (Compare-Object $before (Get-RawState)) { throw 'Input modified' }

# Mixed-case names, spaces and apostrophes appear in shipped raws. Also
# check duplicates within a single package and separate OBJECT scopes.
Write-RawSample single gems.txt "[OBJECT:INORGANIC]`n[INORGANIC:CAT'S EYE]`n[INORGANIC:CAT'S EYE]"
Write-RawSample single other.txt "[OBJECT:PLANT]`n[PLANT:CAT'S EYE]"
Write-RawSample single body.txt "[OBJECT:BODY]`n[BODYGLOSS:PAW:a:b:c:d]`n[BODYGLOSS:PAW:a:e:c:f]"
$one=& $review -Path "$work/single"
$rows=@(Get-RawClashes $one)
if ($one.partial -or $rows.Count -ne 2 -or ($rows | Where-Object token -eq 'BODYGLOSS').content -ne 'different' -or
    ($rows | Where-Object token -eq 'INORGANIC').id -cne "CAT'S EYE") { throw 'Local definitions were lost' }

Write-RawSample odd wrong.txt "[OBJECT:NOT_HANDLED]`n[CREATURE:BEAR]"
Write-RawSample odd missing.txt '[CREATURE:BEAR]'
Write-RawSample odd bad.txt "[OBJECT:CREATURE]`n[CREATURE:BEAR:EXTRA]"
Write-RawSample odd huge.txt ("[OBJECT:CREATURE]`n[CREATURE:BEAR]"+(' '*1MB))
Write-RawSample odd old.txt "[OBJECT:CREATURE]`n[CREATURE:BEAR]`n[NAME:"
$stream=[IO.File]::OpenWrite("$work/odd/objects/old.txt")
try { [void]$stream.Seek(0,[IO.SeekOrigin]::End);$stream.WriteByte(0xff);$stream.WriteByte(93) }
finally { $stream.Dispose() }
$out=& $review -Path $right,"$work/odd"
$items=@(Get-RawClashes $out)
if (!$out.partial -or !$out.packages[1].partial -or $out.packages[1].rawDefinitions -ne 1 -or
    @($out.findings | Where-Object code -eq 'raw_unknown').Count -ne 3 -or
    'raw_encoding' -notin $out.findings.code -or 'raw_limit' -notin $out.findings.code -or
    $items.Count -ne 1 -or $items[0].content -ne 'unknown' -or $items[0].definitions.Count -ne 2) {
    throw 'Unsupported, lossy, malformed, or oversized inputs require conservative reporting'
}
$lots=@('[OBJECT:ITEM]')+(@('[ITEM_TOOL:ALPHA]')*65)
foreach ($i in 1..513) { $lots+="[ITEM_TOOL:Z$i][ITEM_TOOL:Z$i]" }
Write-RawSample excess copies.txt ($lots -join [char]10)
$excess=& $review -Path "$work/excess"
$samples=@(Get-RawClashes $excess)
$alpha=$samples | Where-Object id -ceq 'ALPHA'
if (!$excess.partial -or $samples.Count -ne 512 -or 'raw_limit' -notin $excess.findings.code -or
    $alpha.count -ne 65 -or $alpha.definitions.Count -ne 64) { throw 'Unbounded or silent truncation' }
'PASS offline RAW definitions, namespaces, references, patch scopes, content, input limits and missing evidence'

