# Only called on the isolated Windows package in tools/build-components.ps1.
# Staging keeps the standard archive independent of the renderer and MinHook.
param([Parameter(Mandatory)][string]$Scripts,
      [Parameter(Mandatory)][string]$BuildDirectory,
      [string]$Zig=$env:AW_ZIG)
$ErrorActionPreference='Stop'
if (!$Zig) { $Zig='zig' }
$Renderer="$PSScriptRoot/render.lua"
$MinHook="$PSScriptRoot/vendor/minhook"
$internal="$scripts/internal/anvilweave"
Copy-Item -LiteralPath $Renderer -Destination "$internal/render.lua" -Force
$bin=[IO.Directory]::CreateDirectory("$internal/ascii-v1").FullName
foreach($file in 'spatial.lua','terrain.lua','composition.lua','manifest.lua','mapping.lua','markers.lua','looks.lua','fauna.lua','rig.lua','motion.lua','encounter.lua','projectile.lua','effects.lua','weather.lua','wind.lua','river.lua','contact.lua','keep.lua','district.lua','ward.lua','purpose.lua','rebind.lua','studio.lua','shelf.lua','layers.lua','onsite.lua','mosaic.lua','paintbox.lua','seams.lua','revisions.lua','revision-ui.lua','canvas.lua','stream.lua','prefetch.lua','vault.lua','folio.lua','regional.lua','sha256.lua','easel.lua','studio-ui.lua','workbench.lua','pigment.lua','follow.lua','collection.lua','brush.lua','brush-atlas.lua','citadel.lua','decor.lua','rooms.lua','interior.lua','goods.lua','habitat.lua','wild.lua','forest.lua','arbor.lua','canopy.lua','orchard.lua','grove.lua','meadow.lua','optics.lua','wake.lua','climate.lua','smoke.lua','surface.lua','sky.lua','light.lua','signals.lua','anatomy.lua','catalog.lua','art.lua','boot.lua','art-view.lua','workshop.lua','patterns.lua','buildings.lua'){
    Copy-Item -LiteralPath "$PSScriptRoot/$file" -Destination "$bin/$file"
}
Copy-Item -LiteralPath "$PSScriptRoot/aw-art.lua" -Destination $scripts
function Add-ClassicIntegration($file,$anchor,$replacement){
    $src=[IO.File]::ReadAllText($file)
    if($src.Split([string[]]@($anchor),[StringSplitOptions]::None).Length -ne 2){throw "Expected a unique anchor in $file"}
    [IO.File]::WriteAllText($file,$src.Replace($anchor,$replacement))
}
$hook="OVERLAY_WIDGETS={layers=Layers,launcher=Button}"
Add-ClassicIntegration "$scripts/anvilweave-render.lua" $hook "reqscript('internal/anvilweave/ascii-v1/boot').start()`n$hook"
$view="reqscript('internal/anvilweave/ascii-v1/art-view')"
$line="    return rows,heading,'No resource packs found."
Add-ClassicIntegration "$internal/pack-view.lua" $line "    rows,heading=$view.extend(rows,heading,scope)`n$line"
foreach($action in 'submit','priority'){
    $anchor="function $action(w,item)"
    Add-ClassicIntegration "$internal/pack-view.lua" $anchor "$anchor`n    if item.art then return $view.$action(w,item) end"
}
$dll="$BuildDirectory/aw-ascii-map.dll"
$sha=& "$PSScriptRoot/build.ps1" -Zig $Zig -MinHook $MinHook -Out $dll
if($sha -cne '1c42e4b1f3b7d4eee2fb4bfe4816df260aa9507671e04b0751bdf672cf5584bc'){
    throw "Unreviewed Classic ASCII component ($sha)"
}
Copy-Item -LiteralPath $dll -Destination $bin
Copy-Item -LiteralPath "$MinHook/LICENSE.txt" -Destination "$bin/MinHook-LICENSE.txt"
$code=[IO.File]::ReadAllText("$PSScriptRoot/anvilweave-ascii.lua").Replace('@DLL_SHA256@',$sha)
[IO.File]::WriteAllText("$scripts/anvilweave-ascii.lua",$code)
if ((Get-FileHash -LiteralPath "$bin/aw-ascii-map.dll").Hash -ne $sha) {
    throw 'Classic ASCII component changed during staging'
}
