# Test local candidate installs. Add -BaselineDirectory for 1.29.0 upgrades,
# or select a later frozen set with -BaselineVersion.
# -UpgradeOnly accepts a standard build and does not require native inputs.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [string]$Mods,
    [switch]$UpgradeOnly,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [ValidateNotNullOrEmpty()][string]$BaselineDirectory,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll,
    [ValidateSet('1.29.0','1.41.0','1.42.0','1.43.0','1.44.0','1.45.0','1.46.0','1.47.0','1.48.0','1.48.1','1.49.0')][string]$BaselineVersion='1.29.0'
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'sdk/Archive.ps1')
if ($PSBoundParameters.ContainsKey('BaselineVersion') -and !$BaselineDirectory) {
    throw 'Provide -BaselineDirectory for -BaselineVersion'
}
if ($UpgradeOnly) {
    if (!$BaselineDirectory) { throw 'Provide -BaselineDirectory for -UpgradeOnly' }
} else {
    if (!$Mods) { throw 'Provide -Mods for a complete candidate test, or specify -UpgradeOnly' }
    & "$PSScriptRoot/build-candidate.ps1" -Mods $Mods -OutputDirectory $OutputDirectory -VerifyOnly
}
$dir=(Get-Item -LiteralPath $OutputDirectory).FullName
Assert-AnvilPath $dir $true
$version=Read-AnvilField (Join-Path $root 'mod/anvilweave/info.txt') '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'version'
$standard=Join-Path $dir "anvilweave-$version.zip"
$windows=Join-Path $dir "anvilweave-$version-windows-x64.zip"
$parent=[IO.Path]::GetTempPath()
$stage=Join-Path $parent ('aw-install-'+[guid]::NewGuid().ToString('N'))
$oldRoot=$env:AW_TEST_COMPONENT_ROOT
$oldState=$env:AW_TEST_COMPONENT_STATE
$oldAudio=$env:AW_TEST_AUDIO_STATE
# Compare shipped packages in clean module environments, before testing
# component overlays. Never substitute the current SDK for an old client.
function Test-AnvilUpgrade {
    $base=(Get-Item -LiteralPath $BaselineDirectory).FullName
    Assert-AnvilPath $base $true
    if ([version]$BaselineVersion -ge [version]$version) {
        throw "Expected a candidate newer than $BaselineVersion, found $version"
    }
    $frozen=@{
        '1.29.0'=[ordered]@{
            'anvilweave'='f1cead709843de87f3f27e26bc7793d7fb542e89d8fb71ef6afa9b7ca9e64986'
            'anvilweave-demo'='c778253fadf2728ece2c529cb28c9dc3d810efe67360c102ab9eb00823981c86'
            'anvilweave-demo-fr'='cbcc6d702a7ac72b9b513b8320935b97a7ef6bda0a501f64413897423fa446bd'
        }
        '1.41.0'=[ordered]@{
            'anvilweave'='e8fcb50f13c98b15718a0e4d5e5a40f9ab4021e14c39b2e85a99ce29c2da0176'
            'anvilweave-demo'='ec44400ebcb72fe67ab485f1201ae8924deb71c49b64bc9b7b5dea43cafc5229'
            'anvilweave-demo-fr'='c8bcea1363b0141674b3873caef5beea499dd8adb371fe8500ee0abd5d3bce53'
        }
        '1.42.0'=[ordered]@{
            'anvilweave'='b23da08eb4144fb8ee69ecd61a1c85c0631a904f6074ece84430fd55f344ea31'
            'anvilweave-demo'='5e020634d519f333108b4aa1295dbb7874eefbe24b9e0fc628276e91e70011ab'
            'anvilweave-demo-fr'='be16f75c4eb47bb00a50b9d5e822ed559b756f3ef62fa357384914aa07193eab'
        }
        '1.43.0'=[ordered]@{
            'anvilweave'='e55b968e9acee418267b6755d204a9d039a88cfe8065f3f65deb684dc4e6aa15'
            'anvilweave-demo'='c515805714d035994f26aa59e42ba2a09511472125e635915e18607fccfe2223'
            'anvilweave-demo-fr'='5e719673caa1b15fadbc99d139cd7dc9e35e6e9c1aa697af3baf2157d1ee0cdc'
        }
        '1.44.0'=[ordered]@{
            'anvilweave'='1db73d9b44c5dd1297664d59bfdc681af739547f34a5b6e6e90a22eb8d78e3d2'
            'anvilweave-demo'='d5d26de64e875fc066677de0075f579c95729f1bef3068565d4391aa46217322'
            'anvilweave-demo-fr'='342af544266f41b12adbec9eb408684d554a0dc4fd3576f85840e51291c77f59'
        }
        '1.45.0'=[ordered]@{
            'anvilweave'='1e327446e23ec4170454dbf47b6857ebaf8224c26b4bd81ed3dea67c28555690'
            'anvilweave-demo'='ec7c7a739d9a7a64092cb2333adb8bc60fd552fa4d35a23da16bac94a6ae2e8a'
            'anvilweave-demo-fr'='c79030720199c11bea432f569a8dd9c4ad9c6dd2d33485caf6d7d7b951dfcf59'
        }
        '1.46.0'=[ordered]@{
            'anvilweave'='0e5cd3da9b83b76c70c56dddb15a8c07ef3f68d084ad0c8141cc2f5a6f78b95d'
            'anvilweave-demo'='2fc8e06643a063f4ec40eb2c6af9fe2609587336ce13e7ffe26087dbd66b3d8f'
            'anvilweave-demo-fr'='1b24ea5b5760591df94be2032311cf71e3caf83b05d858cc47e84cd39eaae724'
        }
        '1.47.0'=[ordered]@{
            'anvilweave'='d546763bd53d670a6fdde2872044e0233dc5743944839f224f0835178a493945'
            'anvilweave-demo'='3113aabc8adb260fc688862a650d26bd68f44f8662ccbedfb419c33e839044a9'
            'anvilweave-demo-fr'='78876afba229c32099b95aa7bad53aba3f6865829dd1cd9c5e1dc6e8488b46eb'
        }
        '1.48.0'=[ordered]@{
            'anvilweave'='dd8f3de150643e7296f994778cdb6e2d3bbb98a21ab3ad11e3e078f80e3f85c7'
            'anvilweave-demo'='874b1cf46f208b443df184c9e3c7da3d7afd12774382784582570a89b85123d3'
            'anvilweave-demo-fr'='52c048c12dd5bbc5c360d3f30b0ff202abe785c140737be6ac69d6e82d8acb69'
        }
    }[$BaselineVersion]
    if ($BaselineVersion -in '1.48.1','1.49.0') {
        $pins=Get-Content -LiteralPath "$root/tests/fixtures/releases/$BaselineVersion.json" -Raw | ConvertFrom-Json
        if ($pins.version -cne $BaselineVersion) { throw 'Incorrect frozen release version' }
        $frozen=[ordered]@{}
        foreach ($name in 'anvilweave','anvilweave-demo','anvilweave-demo-fr') {
            $frozen[$name]=$pins.candidate."$name-$BaselineVersion.zip"
        }
    }
    $upgrade=Join-Path $stage 'upgrade'
    [void][IO.Directory]::CreateDirectory($upgrade)
    foreach ($name in $frozen.Keys) {
        $file="$name-$BaselineVersion.zip"
        Assert-AnvilPath "$base/$file" $false
        [IO.File]::Copy("$base/$file","$upgrade/$file")
        if ((Get-FileHash -LiteralPath "$upgrade/$file" -Algorithm SHA256).Hash -ne $frozen[$name]) {
            throw "Baseline $BaselineVersion SHA-256 mismatch for $file"
        }
        Assert-AnvilPath "$dir/$name-$version.zip" $false
        [IO.File]::Copy("$dir/$name-$version.zip","$upgrade/$name-$version.zip")
    }
    $manifest="SHA256SUMS-$version.txt"
    Assert-AnvilPath "$dir/$manifest" $false
    [IO.File]::Copy("$dir/$manifest","$upgrade/$manifest")
    & "$PSScriptRoot/build.ps1" -OutputDirectory $upgrade -VerifyOnly | Out-Null
    foreach ($name in $frozen.Keys) {
        [IO.Compression.ZipFile]::ExtractToDirectory("$upgrade/$name-$BaselineVersion.zip","$upgrade/old")
        [IO.Compression.ZipFile]::ExtractToDirectory("$upgrade/$name-$version.zip","$upgrade/new")
    }
    $oldBase=$env:AW_BASELINE_DIR
    $oldTarget=$env:AW_TARGET_DIR
    try {
        $env:AW_BASELINE_DIR=(Join-Path $upgrade 'old/anvilweave').Replace('\','/')
        $env:AW_TARGET_DIR=(Join-Path $upgrade 'new/anvilweave').Replace('\','/')
        Write-Output "Verified $BaselineVersion and $version archives (core, demo and French pack)."
        $testFile=Join-Path $root 'tests/upgrade/run.lua'
        if ($Runner) { & $Runner $LuaDll $testFile } else { & $Lua $testFile }
        if ($LASTEXITCODE) { throw "Upgrade tests failed with exit code $LASTEXITCODE" }
    } finally {
        $env:AW_BASELINE_DIR=$oldBase
        $env:AW_TARGET_DIR=$oldTarget
    }
}

function Test-AnvilComponentInstall([string]$Expected,[string]$Audio=$Expected) {
    $env:AW_TEST_AUDIO_STATE=$Audio
    $env:AW_TEST_COMPONENT_STATE=$Expected
    $testFile=Join-Path $root 'tests/packages/install.lua'
    if ($Runner) { & $Runner $LuaDll $testFile } else { & $Lua $testFile }
    if ($LASTEXITCODE) { throw "Installation test failed for $Expected" }
}
$null=New-Item -ItemType Directory -Path $stage
try {
    if ($BaselineDirectory) { Test-AnvilUpgrade }
    if ($UpgradeOnly) { return }
    # A stale final member must not cause a partial replacement of earlier files.
    $scratch=Join-Path $stage 'collision'
    $null=New-Item -ItemType Directory -Path $scratch
    $conflict=Join-Path $scratch "anvilweave-demo-fr-$version.zip"
    [IO.File]::WriteAllText($conflict,'existing build')
    $rejected=$false
    try { & "$PSScriptRoot/build.ps1" -OutputDirectory $scratch | Out-Null }
    catch {
        if (!$_.Exception.Message.Contains('Different build already exists')) { throw }
        $rejected=$true
    }
    if (!$rejected -or @(Get-ChildItem -LiteralPath $scratch -Force).Count -ne 1 -or
            [IO.File]::ReadAllText($conflict) -cne 'existing build') { throw 'Archive collision changed the output' }
    Write-Output 'Same-version collision rejected without changing the destination'
    $env:AW_TEST_COMPONENT_ROOT=Join-Path $stage 'anvilweave/scripts_modinstalled'
    $library=Join-Path $env:AW_TEST_COMPONENT_ROOT 'internal/anvilweave'
    foreach ($step in @(@($standard,'absent'),@($windows,'verified'),@($standard,'disabled'),@($windows,'verified'))) {
        $zip=[IO.Compression.ZipFile]::OpenRead($step[0])
        try {
            foreach ($entry in $zip.Entries) {
                $path=[IO.Path]::GetFullPath((Join-Path $stage $entry.FullName))
                if (!$path.StartsWith($stage+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)) {
                    throw 'Unexpected archive path'
                }
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$true)
            }
        } finally { $zip.Dispose() }
        Test-AnvilComponentInstall $step[1]
    }
    $marker=Join-Path $library 'component-mode.txt'
    $dll=Join-Path $library 'unit-renderer-v1/dwarf-step-native.dll'
    [IO.File]::Move($marker,$marker+'.saved')
    Test-AnvilComponentInstall 'disabled'
    [IO.File]::Move($marker+'.saved',$marker)
    $audioDll=Join-Path $library 'audio-v1/aw-audio.dll'
    [IO.File]::WriteAllText($marker,'unit-renderer-v1')
    Test-AnvilComponentInstall 'verified' 'disabled'
    [IO.File]::WriteAllText($marker,'windows-v1')
    [IO.File]::Move($audioDll,$audioDll+'.saved')
    Test-AnvilComponentInstall 'verified' 'incomplete'
    [IO.File]::WriteAllText($audioDll,'bad audio component')
    Test-AnvilComponentInstall 'verified' 'invalid'
    [IO.File]::Copy($audioDll+'.saved',$audioDll,$true)
    [IO.File]::Move($dll,$dll+'.saved')
    Test-AnvilComponentInstall 'incomplete' 'verified'
    [IO.File]::WriteAllText($dll,'invalid')
    Test-AnvilComponentInstall 'invalid' 'verified'
} finally {
    $env:AW_TEST_AUDIO_STATE=$oldAudio
    $env:AW_TEST_COMPONENT_ROOT=$oldRoot
    $env:AW_TEST_COMPONENT_STATE=$oldState
    Assert-AnvilPath $stage $true
    $path=(Get-Item -LiteralPath $stage).FullName
    if ([IO.Path]::GetDirectoryName($path) -ne (Get-Item -LiteralPath $parent).FullName.TrimEnd('\','/') -or
            [IO.Path]::GetFileName($path) -cnotmatch '^aw-install-[0-9a-f]{32}$') { throw 'Unexpected test path' }
    Remove-Item -LiteralPath $path -Recurse -Force
}
