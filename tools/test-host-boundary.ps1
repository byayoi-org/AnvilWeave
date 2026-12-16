# Guard the host calls already migrated. This is a source lint, not a Lua parser.
[CmdletBinding()]
param([string]$Scripts,[switch]$ReportOnly)
$ErrorActionPreference='Stop'
if (!$Scripts) { $Scripts=Join-Path (Split-Path -Parent $PSScriptRoot) 'mod/anvilweave/scripts_modinstalled' }
$dir=(Get-Item -LiteralPath $Scripts).FullName
$rules=[ordered]@{
    'host-discovery'='\bdfhack\.internal\.getScriptPaths\b|\b(?:get_active_mods|get_mod_paths|get_mod_info_metadata)\b|require\([''"]script-manager[''"]\)'
    'host-audio'='\bdf\.global\.init\.media\b'
    'host-time'='\bdfhack\.(?:timeout(?:_active)?|getTickCount)\b|\.(?:cur_year(?:_tick)?|frame_counter)\b'
    'host-site'='\bdfhack\.(?:persistent|isSiteLoaded|world\.getCurrentSite)\b|\.plotinfo\.site_id\b'
    'host-events'='\bdfhack\.onStateChange\b|\bplugins\.eventful\b|\bSC_(?:MAP_LOADED|MAP_UNLOADED|WORLD_UNLOADED|PAUSED|UNPAUSED)\b'
    'host-ui'='\bdfhack\.(?:screen|textures|hotkey|gui\.(?:getCurFocus|showZoomAnnouncement|showAnnouncement|revealInDwarfmodeMap))\b|\bdf\.global\.enabler\.mouse_lbut_down\b|require\([''"](?:gui(?:\.[a-z]+)?|plugins\.overlay)[''"]\)'
    'host-items'='\bdfhack\.(?:items|matinfo|gui\.getSelectedItem)\b|\bdf\.(?:item[.:]|global\.world\.items\b)|:(?:getStackSize|getQuality|getActualMaterial|getActualMaterialIndex|getWear)\b|\.flags\.(?:removed|garbage_collect)\b'
    'host-buildings'='\bdfhack\.(?:buildings|gui\.getSelectedBuilding)\b|\bdf\.(?:building(?:_actual)?[.:]|global\.world\.buildings\b)|:(?:getBuildStage|getMaxBuildStage|getCustomType|getSubtype)\b'
    'host-jobs'='\bdfhack\.job\b|\bdf\.(?:job[.:]|global\.world\.jobs\b)'
    'host-units'='\bdfhack\.gui\.getSelectedUnit\b|\bdf\.(?:unit:|historical_figure\.find\b)|\.(?:current_soul|current_job|hist_figure_id|birth_year|birth_time|physical_attrs|mental_attrs)\b(?!\s*\()'
    'hosts'='\bdfhack\.(?:units|maps|isMapLoaded|world\.isFortressMode|getDFVersion|getDFHackVersion|getOSType|run_command_silent)\b|\bdf\.(?:unit\.find|sizeof)\b'
}
$owners=@{}
$totals=[ordered]@{}
$errors=@()
foreach ($key in $rules.Keys) {
    $totals[$key]=[pscustomobject]@{Adapter=$key;Files=0;Hits=0}
    $owners[$key]=[IO.Path]::GetFullPath((Join-Path $dir "internal/anvilweave/$key.lua"))
    if (!(Test-Path -LiteralPath $owners[$key] -PathType Leaf)) { $errors+="Missing adapter $key.lua" }
}
foreach ($file in Get-ChildItem -LiteralPath $dir -File -Filter '*.lua' -Recurse) {
    $text=[IO.File]::ReadAllText($file.FullName)
    $text=[regex]::Replace($text,'(?m)^\s*--[^\r\n]*','')
    $text=[regex]::Replace($text,'[ \t]*\.[ \t]*','.')
    if ($file.FullName -cne $owners['host-audio'] -and
        $file.FullName -cne [IO.Path]::GetFullPath((Join-Path $dir 'internal/anvilweave/host-relay.lua')) -and
        $text -match '\bpackage\.loadlib\b') { $errors+="$($file.Name) uses native loading outside a host adapter." }
    foreach ($key in $rules.Keys) {
        if ($file.FullName -ceq $owners[$key]) { continue }
        $sample=$text
        if ($key -eq 'host-buildings' -and $file.FullName -ceq $owners['host-items']) {
            $sample=$sample.Replace(':getSubtype()', '')
        }
        $hits=[regex]::Matches($sample,$rules[$key])
        if ($hits.Count) {
            $totals[$key].Files++
            $totals[$key].Hits+=$hits.Count
            $errors+="$($file.Name) uses $($hits[0].Value) directly. Use $key.lua."
        }
    }
}
if ($ReportOnly) { return $totals.Values }
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
Write-Output 'Host boundary check passed for time, sites, events, host services, items, buildings, jobs, units, UI, discovery and audio.'
