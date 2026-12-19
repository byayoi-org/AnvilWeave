# Authored fixture, no user packages. Check old state through both aliases and back.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Core,
    [string]$OldCore=$Core,
    [string]$OldSdk=$Sdk,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll,
    [string]$DFHackVersion='53.18-r1'
)
$ErrorActionPreference='Stop'
$runtime=if ($Runner) { @{Runner=$Runner;LuaDll=$LuaDll} } else { @{Lua=$Lua} }
$runtime.Trusted=$true
$runtime.Probe=Join-Path $PSScriptRoot 'alias-state.lua'
$runtime.DFHackVersion=$DFHackVersion
$root=[IO.Directory]::CreateTempSubdirectory('AW-alias-state-').FullName
try {
    $v1=[IO.Directory]::CreateDirectory("$root/old").FullName
    $v2=[IO.Directory]::CreateDirectory("$root/new").FullName
    & "$OldSdk/aw.ps1" new river_cellar -NoEditor -Root $v1 | Out-Null
    & "$OldSdk/aw.ps1" pack river_cellar -Root $v1 | Out-Null
    & "$Sdk/aw.ps1" new river_cellar -Version 0.2.0 -Build 1001 -Aliases rc,cellar-quick -NoEditor -Root $v2 | Out-Null
    $script="$v2/river-cellar/scripts_modinstalled/river-cellar.lua"
    $extra=@'
    if action=='increment' then
        m:set('counter',m:get('counter')+1)
        return m:get('counter')
    elseif action=='read' then return m:get('counter')
    else return nil,'invalid_action','Unknown action' end
'@
    $source=[IO.File]::ReadAllText($script)
    $at=$source.IndexOf('    -- Your mod starts here',[StringComparison]::Ordinal)
    [IO.File]::WriteAllText($script,$source.Insert($at,$extra+"`n"))
    & "$Sdk/aw.ps1" pack river_cellar -Root $v2 | Out-Null
    $old=@{CoreDirectory=$OldCore;Package="$v1/river-cellar-0.1.0.zip"}
    $new=@{CoreDirectory=$Core;Package="$v2/river-cellar-0.2.0.zip"}
    $clients=Join-Path $Sdk 'test-clients.ps1'
    $initial=@{}
    $updated=@{}
    & $clients @runtime @old -Stage baseline -SiteTransfer $initial | Out-Null
    & $clients @runtime @new -Stage candidate -SiteTransfer $initial -CandidateTransfer $updated | Out-Null
    & $clients @runtime @new -Stage restart -SiteTransfer $updated | Out-Null
    & $clients @runtime @old -Stage downgrade -SiteTransfer $updated | Out-Null
    "PASS aliases preserve old owner, A-B-A state, restart and downgrade, reject shadowed target ($DFHackVersion simulation)"
} finally {
    $item=Get-Item -LiteralPath $root -Force
    if ($item.Parent.FullName -ne [IO.DirectoryInfo]::new([IO.Path]::GetTempPath()).FullName.TrimEnd('\','/') -or
        $item.Name -notlike 'AW-alias-state-*' -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Unexpected alias test directory'
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}
