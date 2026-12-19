# Offline fixtures only. Run against either the source SDK or its extracted copy.
[CmdletBinding()]
param([string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'))
$ErrorActionPreference='Stop'
$review=(Get-Item -LiteralPath (Join-Path $SdkRoot 'PackageReview.ps1')).FullName
$base=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../dist/unregistered-check/static'))
$work=Join-Path $base ([guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $work) { throw 'Unexpected fixture directory' }
function Write-ReviewFixture($Name,$Content) {
    $file=Join-Path $work $Name
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    [IO.File]::WriteAllText($file,$Content)
}
function Assert-ReviewRefused([string[]]$Inputs,[string]$Pattern) {
    $sent=[Collections.Generic.List[object]]::new()
    try { & $review -Path $Inputs -Json | ForEach-Object { $sent.Add($_) } }
    catch {
        if ($sent.Count -or $_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Expected refusal for $Pattern"
}
function Get-ReviewState {
    foreach ($f in (Get-ChildItem -LiteralPath $work -Recurse -File -Force | Sort-Object FullName)) {
        "$($f.FullName) $($f.LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $f.FullName).Hash)"
    }
}
Write-ReviewFixture 'first [one]/info.txt' "[ID:Keys]`n[NUMERIC_VERSION:1]`n[DISPLAYED_VERSION:1.0.0]`n"
Write-ReviewFixture 'second/info.txt' "[ID:Keys]`n[NUMERIC_VERSION:2]`n[DISPLAYED_VERSION:1.1.0]`n"
Write-ReviewFixture 'third/info.txt' "[ID:keys]`n[NUMERIC_VERSION:1]"
Write-ReviewFixture 'first [one]/scripts_modinstalled/keys.lua' @'
-- dfhack.getDFHackVersion() == '53.00-r1'
local quoted = "dfhack.getDFHackVersion() == '53.00-r1'"
local doc = [=[ if dfhack.getDFVersion() ~= "53.00" then end ]=]
--[==[ dfhack.getDFVersion() == '53.17' ]==]
if dfhack.getDFHackVersion() -- comment
   ~= '53.17-r2' then error('This code must not run') end
if '53.18' == dfhack.getDFVersion() then return end
if dfhack.getDFHackVersion() == '53.18-r1' .. extra then return end
if version .. '53.18' == dfhack.getDFVersion() then return end
if other.dfhack.getDFVersion() == '53.18' then return end
local release = '53.00-r1'
'@
Write-ReviewFixture 'first [one]/scripts_modinstalled/internal/hidden.lua' "if dfhack.getDFVersion()=='v0.53.18 win64 STEAM' then return end"
Write-ReviewFixture 'first [one]/hooks.ps1' "throw 'A package script ran'"
Write-ReviewFixture 'second/scripts_modactive/keys.lua' "error('not executed')"
Write-ReviewFixture 'second/scripts_modinstalled/lib/hidden.lua' 'return {}'
Write-ReviewFixture 'second/tests/keys.lua' "if dfhack.getDFVersion()=='53.18' then error('outside') end"
Write-ReviewFixture 'second/extras/sample.plug.dll' 'not a real dll'
Write-ReviewFixture 'third/scripts_modactive/KEYS.lua' 'return'
Write-ReviewFixture 'third/scripts_modinstalled/KEYS.lua' 'return'
$paths=@("$work/first [one]","$work/second","$work/third")
$before=Get-ReviewState
$r=& $review -Path $paths
if ($r.format -cne 'aw-package-review/1' -or $r.partial -or $r.compatibility -cne 'unknown' -or
    $r.scope -cne 'offline_static' -or $r.packages.Count -ne 3 -or $r.packages[0].scripts -ne 2 -or
    $r.packages[0].entries.Count -ne 1 -or $r.packages[1].entries.Count -ne 1) {
    throw 'Unexpected inventory'
}
$rows=$r.findings
if (@($rows | Where-Object code -eq 'duplicate_id').Count -ne 1 -or
    ($rows | Where-Object code -eq 'duplicate_id').packages -join ',' -ne '1,2' -or
    ($rows | Where-Object code -eq 'multiple_versions').evidence.values -join ',' -ne '1,2' -or
    @($rows | Where-Object code -eq 'entry_collision').Count -ne 2 -or
    @($rows | Where-Object code -eq 'entry_case_collision').Count -ne 1 -or
    ($rows | Where-Object code -eq 'native_file').evidence -cne 'extras/sample.plug.dll') {
    throw 'Missing or conflated package, entry or native evidence'
}
$checks=@($rows | Where-Object code -eq 'host_version_check' | ForEach-Object evidence | Sort-Object line)
if ($checks.Count -ne 3 -or ($checks.line -join ',') -ne '1,5,7' -or
    ($checks.literal -join ',') -cne 'v0.53.18 win64 STEAM,53.17-r2,53.18') {
    throw 'Incorrect version check or prose matched'
}
$sha=(Get-FileHash -LiteralPath "$work/first [one]/scripts_modinstalled/keys.lua").Hash.ToLowerInvariant()
if ($sha -cne $r.packages[0].entries[0].sha256) { throw 'Bad entry fingerprint' }
[Array]::Reverse($paths)
$text=& $review -Path $paths -Json
if ($text.Contains($base) -or $text.Contains('This code must not run')) { throw 'Unexpected private data' }
$rerun=$text | ConvertFrom-Json
if ($rerun.packages.Count -ne 3 -or $rerun.findings.Count -ne $rows.Count -or
    @($rerun.packages.entries | Where-Object { $null -ne $_.selected }).Count) {
    throw 'Directory order must not imply selection'
}
if (Compare-Object $before (Get-ReviewState)) { throw 'Package modified by scanner' }
Write-ReviewFixture 'ordinary/info.txt' '[ID:content]'
$plain=& $review -Path "$work/ordinary"
if ($plain.partial -or $plain.packages.Count -ne 1 -or $plain.findings.Count -ne 0 -or
    $plain.compatibility -cne 'unknown') { throw 'Empty results must not certify compatibility' }

Write-ReviewFixture 'ambiguous/info.txt' "[ID:Keys]`n[ID:content]"
Write-ReviewFixture 'ambiguous/scripts_modactive/keys.lua' ('a'*65537)
Write-ReviewFixture 'missing/scripts_modinstalled/broken.lua' "--[=[ unterminated dfhack.getDFVersion() == '53.18'"
[IO.File]::WriteAllBytes("$work/missing/scripts_modinstalled/invalid.lua",[byte[]]@(0xff,0xfe,0xff))
$partial=& $review -Path "$work/ordinary","$work/ambiguous","$work/missing","$work/second"
if (!$partial.partial -or $partial.packages[1].id -or $partial.packages[2].id -or
    $partial.packages[1].entries[0].sha256 -or 'source_limit' -notin $partial.findings.code -or
    'entry_collision' -notin $partial.findings.code -or 'duplicate_id' -in $partial.findings.code -or
    'host_version_check' -in $partial.findings.code -or
    @($partial.findings | Where-Object code -eq 'source_unknown').Count -ne 2) {
    throw 'Incomplete inventory was reported as conclusive'
}
Assert-ReviewRefused @("$work/second","$work/second/.") 'once'
Assert-ReviewRefused @("$work/second/info.txt") 'directory'
Assert-ReviewRefused @("$work/does-not-exist") 'directory'
Write-ReviewFixture ('deep/'+('nested/'*17)+'info.txt') '[ID:test]'
Assert-ReviewRefused @("$work/deep") 'depth'
# Junctions require no elevation on Windows. No links point outside this fresh fixture root.
$kind=if ([IO.Path]::DirectorySeparatorChar -eq '\') { 'Junction' } else { 'SymbolicLink' }
[void][IO.Directory]::CreateDirectory("$work/linked")
[void](New-Item -ItemType $kind -Path "$work/linked/alias" -Target "$work/second")
Assert-ReviewRefused @("$work/linked") 'linked'
Assert-ReviewRefused @("$work/linked/alias/scripts_modactive") 'linked'
'PASS static package review, no execution, no inferred winner, ambiguous metadata, limits and links'

