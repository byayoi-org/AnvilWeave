# No Lua execution. All generated fixtures stay under the dedicated local test root.
[CmdletBinding()]
param([string]$SdkRoot=(Join-Path $PSScriptRoot '../../sdk'))
$ErrorActionPreference='Stop'
$tool=(Get-Item -LiteralPath (Join-Path $SdkRoot PackageReview.ps1)).FullName
$temp=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../dist/conflict-next/bindings'))
$dir=Join-Path $temp ([guid]::NewGuid().ToString('N'))
function New-BindingFixture([string]$Name,[string]$Source,[string]$Root='scripts_modinstalled') {
    $path=Join-Path $dir $Name
    [void][IO.Directory]::CreateDirectory("$path/$Root")
    [IO.File]::WriteAllText("$path/info.txt","[ID:$Name]`n[NUMERIC_VERSION:1]`n[DISPLAYED_VERSION:1.0.0]`n")
    [IO.File]::WriteAllText("$path/$Root/$Name.lua",$Source)
    $path
}
$a=New-BindingFixture 'alpha' @'
error('source must never run')
--[==[ dfhack.onStateChange.fake=function(e) end ]==]
dfhack.onStateChange.shared = function(sc) end
dfhack.onStateChange['case'] = function(sc) end
dfhack.onStateChange.x = nil
dfhack.onStateChange.deleted = nil
if dfhack.onStateChange.read == callback then return end
local words = 'dfhack.onStateChange.fake = callback'
local help = [==[dfhack.onStateChange.fake = callback
dfhack.run_command('keybinding add Ctrl-F y')]===] ]==]
other.dfhack.onStateChange.fake = callback
dfhack.run_command(
   'keybinding', -- physical line number is the start of the statement
   'add','Ctrl-Shift-X@dwarfmode/Default|dungeonmode','private_command')
dfhack.run_command_silent('keybinding set Alt-H gui/jquery')
dfhack.run_command('keybinding','add','Ctrl-T@dwarfmode/ViewSheets/UNIT','gui/a')
dfhack.run_command('keybinding','add','Ctrl-O@dwarfmode/Default','gui/a')
dfhack.run_command('keybinding','clear','Ctrl-F')
dfhack.hotkey.addKeybind('Mouse4@dwarfmode/ViewSheets', 'gui/alpha')
dfhack.onStateChange.nested = handle_state_change
'@
$b=New-BindingFixture 'bravo' @'
-- ignore the text keybinding add Ctrl-H gui/ignored
dfhack.onStateChange [ "shared" ] = callback
function dfhack.onStateChange.nested(sc) end
dfhack.onStateChange.fake = receive
dfhack.onStateChange.read = receive
dfhack.onStateChange.deleted = callback
dfhack.onStateChange.Case = receive
dfhack.run_command('keybinding', 'set', 'shift-ctrl-x@DWARFMODE','gui/b')
dfhack.run_command{'keybinding','add','Alt-H@title','gui/h'}
dfhack.run_command('keybinding', {'add', 'Ctrl-T@dwarfmode/ViewSheets/ITEM','gui/t'})
dfhack.run_command('keybinding add Ctrl-O@dwarfmode/Defaults gui/o')
dfhack.run_command('keybinding add Ctrl-F gui/ignored')
dfhack.run_command('keybinding add MOUSE4@dwarfmode/ViewSheets/ITEM gui/inspect')
'@ 'scripts_modactive'
$c=New-BindingFixture 'charlie' @'
dfhack.run_command('keybinding add Alt-H@dwarfmode/Default gui/c')
dfhack.onStateChange.only_local = foo
dfhack.onStateChange.only_local = bar
'@
$raw=& $tool -Path @($a,$b,$c) -Json
if ($raw.Contains('private_command') -or $raw.Contains($dir.Replace('\','/'))) { throw 'Output leaks source' }
$r=$raw | ConvertFrom-Json
$events=@($r.findings|Where-Object code -eq 'state_callback_collision')
$hotkeys=@($r.findings|Where-Object code -eq 'keybinding_overlap')
if ($r.partial -or $events.Count -ne 2 -or $hotkeys.Count -ne 4) { throw "Unexpected review $raw" }
if ($r.packages[0].bindings -ne 8 -or $r.packages[1].bindings -ne 12 -or $r.packages[2].bindings -ne 3) { throw 'Unexpected static declaration counts' }
$shared=@($events|Where-Object { $_.evidence.key -ceq 'shared' })
if ($shared.Count -ne 1 -or ($shared[0].evidence.sites.line -join ',') -ne '3,2' -or
   ($shared[0].packages -join ',') -ne '1,2' -or $shared[0].evidence.sites[1].file -cne 'scripts_modactive/bravo.lua') { throw 'Missing action sites' }
$x=@($hotkeys|Where-Object { $_.evidence.key -ceq 'Ctrl-Shift-X' })
if ($x.Count -ne 1 -or $x[0].evidence.focus -cne 'dwarfmode/Default' -or
   ($x[0].evidence.sites.line -join ',') -ne '12,8' -or ($x[0].evidence.sites.action -join ',') -ne 'add,set') { throw 'Wrong overlap' }
if (@($hotkeys|Where-Object { $_.evidence.key -ceq 'Alt-H' }).Count -ne 2 -or
    @($hotkeys|Where-Object { $_.evidence.key -ceq 'MOUSE4' }).Count -ne 1) { throw 'Expected exactly the overlapping contexts' }
$d=New-BindingFixture 'dynamic' @'
dfhack.onStateChange[prefix..'shared'] = cb
dfhack.onStateChange['nested'] = make_handler()
dfhack.run_command('keybinding add Alt-H '..target)
dfhack.run_command('keybinding','add','Ctrl-Shift-X'..focus,'gui/q')
dfhack.run_command('keybinding','add',key,'gui/q')
dfhack.run_command('keybinding', 'list', 'Alt-H')
dfhack.run_command{'keybinding add Alt-H gui/example'}
dfhack.hotkey.addKeybind({'Alt-H','gui/example'})
dfhack.onStateChange.deleted = nil
local t = dfhack.onStateChange.shared
local q = "dfhack.run_command('keybinding add Alt-H gui/no')"
-- dfhack.onStateChange.shared = callback
'@
$r=& $tool -Path @($a,$d)
if (!$r.partial -or @($r.findings|Where-Object code -eq 'binding_unknown').Count -ne 1 -or
    @($r.findings|Where-Object code -in 'state_callback_collision','keybinding_overlap').Count -or $r.packages[1].bindings) {
    throw 'Dynamic declarations must not be attributed to a literal owner'
}
$e=New-BindingFixture 'limit' ("dfhack.onStateChange.only_local = callback`n"*33)
$r=& $tool -Path @($e)
if (!$r.partial -or $r.packages[0].bindings -ne 32 -or @($r.findings | Where-Object code -eq 'binding_limit').Count -ne 1) { throw 'Unbounded scan' }
$f=New-BindingFixture 'malformed' "dfhack.onStateChange.shared = callback`n--[==[ incomplete"
$r=& $tool -Path @($a,$f)
if (!$r.partial -or $r.packages[1].bindings -or @($r.findings|Where-Object code -eq 'state_callback_collision').Count) { throw 'Unclosed comment' }
'PASS offline Lua callback and shortcut review, directional focus, lexer, dynamic and scan limits'
