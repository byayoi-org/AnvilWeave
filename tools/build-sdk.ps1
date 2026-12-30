# The SDK is a separate download. Its tools never go into the game packages.
[CmdletBinding()]
param([string]$OutputDirectory)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (!$OutputDirectory) { $OutputDirectory = Join-Path $root 'dist' }
$sdk = Join-Path $root 'sdk'
. (Join-Path $sdk 'Archive.ps1')
$version = '0.6.39'
$playerVersion = '0.3.0'
if ((Get-Content -LiteralPath "$sdk/README.md" -TotalCount 1) -cne "# AnvilWeave SDK $version") {
    throw 'SDK README version must match the SDK archive'
}
$samples = @(& (Join-Path $sdk 'aw.ps1') templates)
[string[]]$paths = @('aw.ps1','Archive.ps1','HostReview.ps1','PackageReview.ps1','PACKAGE-REVIEW.md','CenterReport.ps1','CENTER-REPORT.md','CONFLICTS.md','Compare-Conflicts.ps1','COMPARE-CONFLICTS.md',
    'RawReview.ps1','RAW-REVIEW.md','BindingReview.ps1','BINDING-REVIEW.md','COMPATIBILITY.md',
    'DISCOVERY.md','SCRIPT-INFO.md','CARGO.md','REMOTE.md','MESSAGING.md','CLIENT-TEST.md','UPGRADE.md','client-state.lua','upgrade-probe.lua','new-upgrade-probe.ps1','test-portability.ps1','diagnose-update.ps1','UpdateDiagnosis.ps1','update-evidence.lua','UPDATE.md','IMPACT.md','WATCH.md','REPAIR.md','PLANS.md','Compare-Updates.ps1','test-clients.lua','test-clients.ps1','README.md','LICENSE',
    'Pack-AnvilPlugin.ps1','PluginPackage.ps1','AnvilPlugins.ps1','NATIVE.md','PLUGINS.md',
    'templates/info.txt.in','templates/main.lua.in','templates/command.lua.in','templates/alias.lua.in','ALIASES.md','templates/README.md.in',
    'templates/translations.lua.in','templates/compat.lua.in','templates/lifecycle.lua.in','templates/portable.lua.in',
    'editor/.luarc.json','editor/api.lua','SIMULATION.md','SIM-PEOPLE.md','SIM-INDUSTRY.md','SIM-ACCESS.md',
    'simulation-example.lua','local-observer.lua','LOCAL-OBSERVER.md','SIM-LOGISTICS.md','SIM-WINDOW.md','SIM-CONTROL.md',
    'SIM-INVENTORY.md','SIM-DIRECTIVE.md',
    'MILITARY.md','military/read-only.lua','military/fixtures.lua','military/example.lua',
    'military/observe.lua','military/batch.lua','military/batch-example.lua')
foreach ($row in $samples) {
    $paths += @("templates/$($row.Template).lua","templates/$($row.Template).md")
}
[Array]::Sort($paths, [StringComparer]::Ordinal)
Assert-AnvilPath $sdk $true
Assert-AnvilPath (Join-Path $sdk 'templates') $true
Assert-AnvilPath (Join-Path $sdk 'editor') $true
Assert-AnvilPath (Join-Path $sdk 'military') $true
foreach ($relative in $paths) { Assert-AnvilPath (Join-Path $sdk $relative) $false }
if ((Get-FileHash -LiteralPath (Join-Path $sdk 'LICENSE')).Hash -ne
    (Get-FileHash -LiteralPath (Join-Path $root 'LICENSE')).Hash) { throw 'Check SDK license' }
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
[void][IO.Directory]::CreateDirectory($dest)
Assert-AnvilPath $dest $true
# Include ready-to-copy examples. Generate them from the shipped templates
# so an author can try them without running PowerShell or installing a generator.
$stage = Join-Path $dest ('.sdk-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $stage) { throw "Staging path already exists: $stage" }
if ([IO.Path]::GetDirectoryName($stage).TrimEnd('\','/') -cne $dest.TrimEnd('\','/')) {
    throw "Expected a staging directory under $dest"
}
try {
    $examples = Join-Path $stage 'examples'
    [void][IO.Directory]::CreateDirectory($examples)
    [void][IO.Directory]::CreateDirectory((Join-Path $stage 'templates'))
    [void][IO.Directory]::CreateDirectory((Join-Path $stage 'editor'))
    [void][IO.Directory]::CreateDirectory((Join-Path $stage 'military'))
    foreach ($file in $paths) {
        [IO.File]::Copy((Join-Path $sdk $file), (Join-Path $stage $file))
    }
    foreach ($sample in $samples) {
        $id = $sample.Sample
        & (Join-Path $stage 'aw.ps1') new $id $sample.Template -NoEditor -Root $examples | Out-Null
        & (Join-Path $stage 'aw.ps1') check $id -Root $examples | Out-Null
    }
    # Include only the public sources of each installable sample.
    $sampleRoot = Join-Path $root 'examples'
    Assert-AnvilPath $sampleRoot $true
    foreach ($name in 'aw-depot','aw-quest','orchard','stock-board','relay-parcel','relay-inbox','relay-cargo','cargo-stock') {
        $folder = Join-Path $sampleRoot $name
        $target = Join-Path $examples $name
        Assert-AnvilPath $folder $true
        Assert-AnvilPath (Join-Path $folder 'scripts_modinstalled') $true
        [void][IO.Directory]::CreateDirectory((Join-Path $target 'scripts_modinstalled'))
        foreach ($path in 'info.txt','README.md','LICENSE',"scripts_modinstalled/$name.lua") {
            $source = Join-Path $folder $path
            Assert-AnvilPath $source $false
            [IO.File]::Copy($source, (Join-Path $target $path))
        }
        & (Join-Path $stage 'aw.ps1') check ($name.Replace('-','_')) -Root $examples | Out-Null
    }
    # The SDK and its installable Workshop example ship the same reader.
    $board=Join-Path $examples 'aw-jobs-board'
    $scripts=Join-Path $board 'scripts_modinstalled'
    $internal=Join-Path $scripts 'internal/aw-jobs-board'
    [void][IO.Directory]::CreateDirectory($internal)
    foreach ($part in 'lua','txt','md') {
        Assert-AnvilPath "$sdk/templates/jobs-board.$part.in" $false
    }
    [IO.File]::Copy("$sdk/templates/jobs-board.lua.in","$scripts/aw-jobs-board.lua")
    [IO.File]::Copy("$sdk/templates/jobs-board.txt.in","$board/info.txt")
    [IO.File]::Copy("$sdk/templates/jobs-board.md.in","$board/README.md")
    [IO.File]::Copy("$stage/LICENSE","$board/LICENSE")
    [IO.File]::Copy("$stage/simulation-example.lua","$internal/simulation-example.lua")
    & (Join-Path $stage 'aw.ps1') check aw_jobs_board -Root $examples | Out-Null
    # Lab fixtures are intentionally outside the AW client collection. Two
    # unregistered DFHack scripts can be installed and tested independently.
    $lab = Join-Path $stage 'lab'
    [void][IO.Directory]::CreateDirectory($lab)
    $fixtures = Join-Path $root 'tests/fixtures/legacy'
    Assert-AnvilPath $fixtures $true
    Assert-AnvilPath "$fixtures/README.md" $false
    [IO.File]::Copy("$fixtures/README.md","$lab/README.md")
    foreach ($name in 'legacy-link','legacy-lamp','legacy-bell') {
        $folder=if ($name -eq 'legacy-link') { "$sdk/lab/$name" } else { "$fixtures/$name" }
        Assert-AnvilPath $folder $true
        Assert-AnvilPath "$folder/scripts_modinstalled" $true
        [void][IO.Directory]::CreateDirectory("$lab/$name/scripts_modinstalled")
        $files=@('info.txt','LICENSE',"scripts_modinstalled/$name.lua")
        if ($name -eq 'legacy-link') { $files+='README.md' }
        foreach ($path in $files) {
            Assert-AnvilPath "$folder/$path" $false
            [IO.File]::Copy("$folder/$path","$lab/$name/$path")
        }
    }
    & (Join-Path $stage 'aw.ps1') check legacy_link -Root $lab | Out-Null
    [string[]]$contents = @(Get-AnvilSourcePaths $stage '')
    [Array]::Sort($contents, [StringComparer]::Ordinal)
    $package = @{Name='anvilweave-sdk'; Source=$stage; Paths=$contents}
    Publish-AnvilArchive $package (Join-Path $dest "anvilweave-sdk-$version.zip")
    $player = @{Name='anvilweave-plugins'; Source=$stage
        Paths=@('AnvilPlugins.ps1','Archive.ps1','LICENSE','PLUGINS.md','PluginPackage.ps1')}
    Publish-AnvilArchive $player (Join-Path $dest "anvilweave-plugins-$playerVersion.zip")
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
