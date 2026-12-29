# Build the library, demo and independent language pack. -VerifyOnly checks dist.
# Fixed order and timestamps make builds reproducible on the same .NET compression runtime.
[CmdletBinding()]
param([switch]$VerifyOnly,[string]$OutputDirectory)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (!$OutputDirectory) { $OutputDirectory = Join-Path $root 'dist' }
$dist = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)

. (Join-Path $root 'sdk/Archive.ps1')

function Get-AnvilPackage([string]$Parent, [string]$Name, [string[]]$Extra) {
    $base = Join-Path $root $Parent
    $source = Join-Path $base $Name
    Assert-AnvilPath $base $true
    Assert-AnvilPath $source $true
    $main = "scripts_modinstalled/$Name.lua"
    [string[]]$paths = @('info.txt', 'README.md', 'LICENSE', $main) + $Extra
    [Array]::Sort($paths, [StringComparer]::Ordinal)
    $difference = Compare-Object $paths @(Get-AnvilSourcePaths $source '') -CaseSensitive
    if ($difference) { throw "Missing or unexpected files in $Name ($($difference.InputObject -join ', '))" }

    $info = Join-Path $source 'info.txt'
    $id = Read-AnvilField $info '^\[ID:([^\]]+)\]\s*$' 'ID'
    if ($id -cne $Name.Replace('-', '_')) { throw "Incorrect mod ID in $info" }
    $version = Read-AnvilField $info '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'displayed version'
    $numeric = Read-AnvilField $info '^\[NUMERIC_VERSION:([^\]]+)\]\s*$' 'numeric version'
    if ($version -notmatch '^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$' -or $numeric -notmatch '^[1-9][0-9]*$') {
        throw "Invalid package version in $info"
    }
    return @{
        Name=$Name; Source=$source; Paths=$paths; Main=(Join-Path $source $main)
        Version=$version; Numeric=$numeric; File="$Name-$version.zip"
    }
}

$modules = @('audit','journal','debugview','native','plugins','records','storage','synchronous','notifications','hotkeys','localization','glyphs','controls','panelview','behavior','buildings','bus','catalog','claims','data','diagnostics','discovery','discovery-check','host-discovery','conflict-center','conflict-advice','conflict-export','host-conflict-export','host-conflict-history','conflict-history','conflict-compare','review','host-review','editor','effects','features','manager','center-index','center-home','center-art','center-detail','launcher','launcher-art','launcher-menu','military','host-military','host-ammunition','panels','production','profiler',
             'dispatch','remote','remote-ledger','cargo','cargo-ledger','cargo-effects','wire','host-relay','host-mailbox','messages','interop','delivery','delivery-ledger','host-ledger','host-delivery','interactions','memory','needs','performance','personality','queries','registry','impact','impact-view','compat-watch','watch-model','watch-review','watch-view','repair','repair-ranges','repair-view','repair-plans','plans-view','relationships','runtime','sampling','scheduler','settings','skills','social','spatial','stats','stock','triggers','versions','world','inventory','workshops','jobs','terrain','agriculture','compat','lifecycle','hosts','host-ui','viewport','render','input','hud','windows','assets','animation','audio','host-audio','media-files','packs','pack-policy','pack-preview','pack-view','png','png-inflate','host-items','host-buildings','host-jobs','host-units','object-refs','host-time','host-site','host-events','host-policies','components','sha256')
$modules += @('host-simulation','host-people','host-industry','sim-access','sim-people','sim-industry','sim-logistics','sim-control','sim-assignment','sim-directive','sim-inventory','sim-map','sim-snapshot','simulation')
$modules += @('sim-order','order-ledger','host-order-log','host-work-order')
$mode = 'scripts_modinstalled/internal/anvilweave/component-mode.txt'
if ([IO.File]::ReadAllText((Join-Path $root "mod/anvilweave/$mode")) -cnotmatch '\Astandard(\r?\n)?\z') {
    throw 'The standard package must disable optional native components'
}
$extras = @($mode,'preview.png','scripts_modinstalled/gui/anvilweave.lua','scripts_modinstalled/anvilweave-text.lua','scripts_modinstalled/anvilweave-render.lua',
            'FONT-LICENSE.txt','scripts_modinstalled/internal/anvilweave/unifont-16.0.04.hex')
foreach ($module in $modules) { $extras += "scripts_modinstalled/internal/anvilweave/$module.lua" }
$core = Get-AnvilPackage 'mod' 'anvilweave' $extras
& (Join-Path $PSScriptRoot 'test-host-boundary.ps1') | Out-Null
$demo = Get-AnvilPackage 'examples' 'anvilweave-demo' @('scripts_modinstalled/art/03.png','scripts_modinstalled/sounds/chime.wav')
$pack = Get-AnvilPackage 'examples' 'anvilweave-demo-fr' @()
$version = $core.Version
$apiVersion = Read-AnvilField $core.Main "^\s*VERSION\s*=\s*'([^']+)'\s*$" 'core version'
$demoVersion = Read-AnvilField $demo.Main "^\s*version\s*=\s*'([^']+)'\s*,\s*$" 'demo version'
$dependency = Read-AnvilField $demo.Main "^\s*requires\s*=\s*\{\s*anvilweave\s*=\s*'([^']+)'\s*\}\s*,\s*$" 'core dependency'
if ($version -ne $demo.Version -or $core.Numeric -ne $demo.Numeric -or
    $version -ne $apiVersion -or $version -ne $demoVersion) {
    throw 'Core and demo versions must agree in both info.txt files and Lua entry points'
}
if ($dependency -ne "^$version") { throw "Demo must require anvilweave ^$version" }

$packVersion = Read-AnvilField $pack.Main "^\s*version\s*=\s*'([^']+)'\s*,\s*$" 'language pack version'
if ($pack.Version -ne $version -or $pack.Numeric -ne $core.Numeric -or $packVersion -ne $version) {
    throw 'Language pack version mismatch'
}
foreach ($id in @('anvilweave','anvilweave_demo')) {
    $range = Read-AnvilField $pack.Main "\b$id\s*=\s*'([^']+)'" "language pack dependency $id"
    if ($range -ne "^$version") { throw "Language pack must require $id ^$version" }
}
$font = Join-Path $core.Source 'scripts_modinstalled/internal/anvilweave/unifont-16.0.04.hex'
if ((Get-FileHash -LiteralPath $font -Algorithm SHA256).Hash -ne '27256eb99d29545aa461e3b318d9fa9eec4b74f2ca8ede53d35e12bf5809fad7') {
    throw 'Unexpected GNU Unifont file'
}
# Validate all archives before replacing any release. Keep older versions.
$sums = "SHA256SUMS-$version.txt"
if (!$VerifyOnly) { [IO.Directory]::CreateDirectory($dist) | Out-Null }
Assert-AnvilPath $dist $true
$stage = [ordered]@{}
try {
    foreach ($file in @($core.File, $demo.File, $pack.File, $sums)) {
        $target = Join-Path $dist $file
        if ($VerifyOnly -or (Test-Path -LiteralPath $target)) { Assert-AnvilPath $target $false }
        if ($VerifyOnly) { $stage[$file] = $target }
        else { $stage[$file] = Join-Path $dist ([guid]::NewGuid().ToString() + '.tmp') }
    }
    $lines = foreach ($package in @($core, $demo, $pack)) {
        $path = $stage[$package.File]
        if (!$VerifyOnly) { New-AnvilArchive $package $path }
        Assert-AnvilArchive $package $path
        $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        '{0}  {1}' -f $hash.ToLowerInvariant(), $package.File
    }
    $manifest = ($lines -join [char]10) + [char]10
    if ($VerifyOnly) {
        if ([IO.File]::ReadAllText($stage[$sums]) -cne $manifest) { throw "Checksum mismatch in $sums" }
    } else {
        [IO.File]::WriteAllText($stage[$sums], $manifest, [Text.Encoding]::ASCII)
        # Reject a changed build before publishing any member of this set.
        foreach ($file in $stage.Keys) {
            $target = Join-Path $dist $file
            if ((Test-Path -LiteralPath $target) -and
                (Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $stage[$file]).Hash) {
                throw "Different build already exists at $target. Increase the version or choose a clean output directory."
            }
        }
        foreach ($file in $stage.Keys) {
            $target = Join-Path $dist $file
            if (!(Test-Path -LiteralPath $target)) { [IO.File]::Move($stage[$file], $target) }
        }
    }
} finally {
    if (!$VerifyOnly) {
        foreach ($path in $stage.Values) {
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        }
    }
}
foreach ($file in @($core.File,$demo.File,$pack.File)) {
    Get-FileHash -LiteralPath (Join-Path $dist $file) -Algorithm SHA256
}
