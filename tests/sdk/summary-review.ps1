# Isolated source fixtures. They are inputs to the reviewer, never imported.
[CmdletBinding()]
param([string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'))
$ErrorActionPreference='Stop'
$review=Join-Path $SdkRoot 'PackageReview.ps1'
$work=Join-Path $PSScriptRoot ('../../dist/conflict-next/summary/'+[guid]::NewGuid().ToString('N'))
$paths=@()
foreach ($id in 'river_mill','orchard_press') {
    $pkg=Join-Path $work $id
    $paths+=$pkg
    [void][IO.Directory]::CreateDirectory("$pkg/objects")
    [void][IO.Directory]::CreateDirectory("$pkg/scripts_modinstalled")
    [IO.File]::WriteAllLines("$pkg/info.txt",@("[ID:$id]",'[NUMERIC_VERSION:1]'))
    [IO.File]::WriteAllLines("$pkg/objects/recipe.txt",@('recipe','[OBJECT:REACTION]','[REACTION:GRIND_FRUIT]',"[NAME:$id]"))
    [IO.File]::WriteAllLines("$pkg/scripts_modinstalled/$id.lua",@(
        "error('do not run this source')",
        "dfhack.onStateChange.fruit=function(code) end",
        "dfhack.hotkey.addKeybind('Ctrl-K@dwarfmode/Default','$id --sensitive-argument')"
    ))
}
$r=& $review -Path $paths
$s=& $review -Path $paths -Summary
$j=& $review -Path $paths -Json
if ($r.partial -or $r.findings.Count -ne 3 -or $r.compatibility -ne 'unknown' -or
    ($j | ConvertFrom-Json).findings.Count -ne 3 -or $j.Contains('sensitive') -or $s.Contains('sensitive')) {
    throw 'Unexpected cross-module finding count or argument disclosure'
}
if ($s -isnot [string] -or $s.Contains($work) -or @($r.findings | Where-Object level -eq 'review').Count -ne 3) {
    throw 'Summary scope or evidence level'
}
foreach ($needle in 'GRIND_FRUIT','fruit','Ctrl-K','river_mill','orchard_press','第 2 行','第 3 行','改绑','需核对') {
    if (!$s.Contains($needle)) { throw "Missing summary $needle" }
}
[IO.File]::WriteAllLines("$($paths[1])/objects/recipe.txt",@('recipe','[OBJECT:ENTITY]','[ENTITY:FRUIT]','[REACTION:GRIND_FRUIT]'))
[IO.File]::WriteAllLines("$($paths[1])/scripts_modinstalled/orchard_press.lua",@(
    'dfhack.onStateChange.orchard_press = function(code) end',
    "dfhack.hotkey.addKeybind('Ctrl-K@title','orchard_press')"
))
$r=& $review -Path $paths
if ($r.findings.Count -or $r.partial -or !(& $review -Path $paths -Summary).Contains('没有发现')) {
    throw 'Reference, distinct callback or disjoint context treated as a conflict'
}
'PASS combined raw, callback, hotkey review and neutral rescan after removing overlap'
