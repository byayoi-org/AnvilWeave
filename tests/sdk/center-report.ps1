# Test only synthetic packages in an isolated directory, never a live DF install.
[CmdletBinding()]
param([string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'),[ref]$Sample)
$ErrorActionPreference='Stop'
$review=(Get-Item -LiteralPath (Join-Path $SdkRoot 'PackageReview.ps1')).FullName
. (Join-Path $SdkRoot 'CenterReport.ps1')
$base=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../dist/conflict-center/export'))
$work=Join-Path $base ([guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $work) { throw 'Fixture path already exists' }
function New-CenterPackage($Folder,$Id,$Root,$Version,$Key) {
    $dir=Join-Path $work $Folder
    [void][IO.Directory]::CreateDirectory("$dir/objects")
    [void][IO.Directory]::CreateDirectory("$dir/$Root")
    [IO.File]::WriteAllText("$dir/info.txt","[ID:$Id]`n$Version`n[DISPLAYED_VERSION:private_version]")
    [IO.File]::WriteAllText("$dir/objects/sample.txt","sample`n[OBJECT:ITEM]`n[ITEM_TOOL:HAMMER][NAME:$Id]")
    [IO.File]::WriteAllText("$dir/$Root/demo.lua",@"
error('do not run')
dfhack.onStateChange.shared = callback
dfhack.run_command('keybinding add $Key private_target')
"@)
    $dir
}
function Get-CenterFixtureState {
    foreach ($file in (Get-ChildItem -LiteralPath $work -File -Recurse | Sort-Object FullName)) {
        "$($file.FullName) $($file.LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $file.FullName).Hash)"
    }
}
function Assert-CenterText($Text,$Partial,$Packages,$Findings) {
    if ($Text -isnot [string] -or $Text -cmatch '[^\t\n\x20-\x7e]' -or $Text.Length -gt 131072 -or
        !$Text.EndsWith("`n") -or $Text.Split("`n").Count -ne 2+$Packages+$Findings -or
        $Text -cnotmatch "\AAWCR1\t[0-9]{8}T[0-9]{6}Z\t$Partial\t$Packages\t$Findings\n") {
        throw 'AWCR1 type, header, ASCII, byte budget, row counts or line endings are incorrect'
    }
}

$a=New-CenterPackage one alpha scripts_modinstalled '[NUMERIC_VERSION:0]' 'Ctrl-X'
$b=New-CenterPackage two bravo scripts_modactive '' 'Ctrl-X@dwarfmode/Default'
$c=New-CenterPackage three 'bad id' scripts_modactive '[NUMERIC_VERSION:3]' 'Alt-H'
$before=Get-CenterFixtureState
$tsv=& $review -Path $a,$b -GameReport
Assert-CenterText $tsv 0 2 3
if ($null -ne $Sample) { $Sample.Value=$tsv }
$rows=$tsv.Split("`n")
if ($rows[1] -cne "P`t1`talpha`t0" -or $rows[2] -cne "P`t2`tbravo`t?" -or
    "F`traw_duplicate`tITEM:ITEM_TOOL:HAMMER`tdifferent`t1,2`t1:objects/sample.txt:3,2:objects/sample.txt:3" -cnotin $rows -or
    "F`tstate_callback_collision`tshared`t-`t1,2`t1:scripts_modinstalled/demo.lua:2,2:scripts_modactive/demo.lua:2" -cnotin $rows -or
    "F`tkeybinding_overlap`tCtrl-X`tdwarfmode/Default`t1,2`t1:scripts_modinstalled/demo.lua:3,2:scripts_modactive/demo.lua:3" -cnotin $rows) {
    throw 'Unexpected package, evidence, location or command leakage'
}
$skipped=& $review -Path $a,$c,$b -GameReport
Assert-CenterText $skipped 1 2 1
if (!$skipped.Contains("P`t3`tbravo`t?") -or !$skipped.Contains("`t1,3`t") -or $skipped.Contains('bad id')) {
    throw 'Skipped package changed the attribution of a finding'
}
Assert-CenterText (& $review -Path $c -GameReport) 1 0 0
Assert-CenterText (& $review -Path $a -GameReport) 0 1 0
if (Compare-Object $before (Get-CenterFixtureState)) { throw 'Export changed the fixtures' }
$dest=Join-Path $work 'anvilweave-review.tsv'
$tsv | Set-Content -LiteralPath $dest -Encoding ascii -NoNewline
if ([IO.File]::ReadAllBytes($dest).Length -ne $tsv.Length -or [IO.File]::ReadAllText($dest) -cne $tsv) {
    throw 'Documented save command changed the report'
}

# Simulate unavailable or malformed evidence, including reference injection.
$r=& $review -Path $a,$b
$raw=$r.findings | Where-Object code -eq raw_duplicate
$binding=$r.findings | Where-Object code -eq keybinding_overlap
$r.findings=@($raw,$binding)
$r.packages[1].numericVersion=2147483647
$raw.packages=@(2,1,2)
$raw.evidence.content='unknown'
$binding.evidence.focus='*'
$binding.evidence.sites[0].file='scripts_modactive/sub/../test.lua'
$binding.evidence.sites[1].file="scripts_modactive/test.lua`n"
$raw.evidence.definitions[0].line=1048577
$raw.evidence.definitions[1].line=1048576
$bad=ConvertTo-CenterReport $r
Assert-CenterText $bad 1 2 2
if (!$bad.Contains("`tunknown`t1,2`t2:objects/sample.txt:1048576`n") -or !$bad.Contains("`t*`t1,2`t-`n") -or
    !$bad.Contains("P`t2`tbravo`t2147483647`n")) { throw 'Unexpected missing or unsafe locations' }
$binding.evidence.focus="focus`tdata"
$raw.evidence.id='x'*200
Assert-CenterText (ConvertTo-CenterReport $r) 1 2 0
$r.packages[1].numericVersion=2147483648
$r.packages[0].id='..'
$r.findings=@()
$bad=ConvertTo-CenterReport $r
Assert-CenterText $bad 1 1 0
if (!$bad.Contains("P`t2`tbravo`t?`n")) { throw 'Unrepresentable version handling' }

# Exercise each independent cap, including an oversized report with <128 rows.
$sites=@(foreach ($n in 1..9) { @{package=1;path="objects/$('x'*188).txt";line=$n} })
$large=@{code='raw_duplicate';packages=@(1);evidence=@{object='ITEM';token='ITEM_TOOL';id='HAMMER';content='same';definitions=$sites}}
$stress=@{partial=$false;packages=@(@{ref=1;id='tools';numericVersion=4});findings=@($large)}
$tsv=ConvertTo-CenterReport $stress
Assert-CenterText $tsv 1 1 1
if ([regex]::Matches($tsv,'1:objects/').Count -ne 8) { throw 'Location sampling failed' }
$large.evidence.definitions=$sites[0..7]
Assert-CenterText (ConvertTo-CenterReport $stress) 0 1 1
$stress.findings=@($large)*100
Assert-CenterText (ConvertTo-CenterReport $stress) 1 1 100
$large.evidence.definitions=@($sites[0])
$stress.findings=@($large)*129
Assert-CenterText (ConvertTo-CenterReport $stress) 1 1 128
'PASS AWCR1 export, privacy, partial reviews, stable attribution, limits and ASCII save'
