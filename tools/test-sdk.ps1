# Exercise the distributed SDK with an isolated copy of the current or a released core.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(ParameterSetName='Lua')][string]$Lua = 'lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll,
    [Parameter(ParameterSetName='DFHack')][string]$DFHackVersion = '53.17-r2',
    [string]$CoreDirectory
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$base = Split-Path -Parent $PSScriptRoot
if (!$CoreDirectory) { $CoreDirectory = Join-Path $base 'mod/anvilweave' }
$prefix = @()
if ($PSCmdlet.ParameterSetName -eq 'DFHack') {
    $exe = (Get-Command -Name $Runner -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $prefix = @((Resolve-Path -LiteralPath $LuaDll).Path)
} else {
    $exe = (Get-Command -Name $Lua -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
}
function Assert-StarterRejected([string]$Pattern, [scriptblock]$Action) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Expected failure matching $Pattern"
}
$parent = [IO.DirectoryInfo]::new([IO.Path]::GetTempPath())
$name = 'AnvilWeave SDK ' + [guid]::NewGuid().ToString('N')
$work = Join-Path $parent.FullName $name
if (Test-Path -LiteralPath $work) { throw "Unexpected directory $work" }
[void][IO.Directory]::CreateDirectory($work)
try {
    & (Join-Path $PSScriptRoot 'build-sdk.ps1') -OutputDirectory $work | Out-Null
    $archive = Get-ChildItem -LiteralPath $work -File -Filter 'anvilweave-sdk-*.zip'
    [IO.Compression.ZipFile]::ExtractToDirectory($archive.FullName,$work)
    & (Join-Path $base 'tests/sdk/package-review.ps1') -SdkRoot "$work/anvilweave-sdk"
    & (Join-Path $base 'tests/sdk/raw-review.ps1') -SdkRoot "$work/anvilweave-sdk"
    & (Join-Path $base 'tests/sdk/binding-review.ps1') -SdkRoot "$work/anvilweave-sdk"
    & (Join-Path $base 'tests/sdk/summary-review.ps1') -SdkRoot "$work/anvilweave-sdk"
    & (Join-Path $base 'tests/sdk/compare-conflicts.ps1') -SdkRoot "$work/anvilweave-sdk"
    $aliasOptions=@{Sdk="$work/anvilweave-sdk";Core=$CoreDirectory}
    if ($prefix.Count) { $aliasOptions.Runner=$exe; $aliasOptions.LuaDll=$prefix[0] }
    else { $aliasOptions.Lua=$exe }
    & (Join-Path $base 'tests/sdk/aliases.ps1') @aliasOptions
    & (Join-Path $base 'tests/sdk/alias-state.ps1') @aliasOptions
    & (Join-Path $base 'tests/sdk/impact-packages.ps1') @aliasOptions
    $reviewText=$null
    & (Join-Path $base 'tests/sdk/center-report.ps1') -SdkRoot "$work/anvilweave-sdk" -Sample ([ref]$reviewText)
    [void][IO.Directory]::CreateDirectory("$work/dfhack-config")
    $reviewText | Set-Content -LiteralPath "$work/dfhack-config/anvilweave-review.tsv" -Encoding ascii -NoNewline
    foreach ($example in 'example','batch-example') {
        & $exe @prefix "$work/anvilweave-sdk/military/$example.lua"
        if ($LASTEXITCODE -ne 0) { throw "Failed military SDK example $example" }
    }
    $player = Get-ChildItem -LiteralPath $work -File -Filter 'anvilweave-plugins-*.zip'
    [IO.Compression.ZipFile]::ExtractToDirectory($player.FullName,$work)
    $viewer = Join-Path $work 'anvilweave-plugins/AnvilPlugins.ps1'
    Assert-StarterRejected 'three AW plugin ZIP entries' { & $viewer $archive.FullName }
    # Run from the extracted SDK. No repository-relative helpers are available here.
    $compare = Join-Path $work 'anvilweave-sdk/test-portability.ps1'
    $trialInputs = @{
        Package=@("$base/tests/fixtures/clients/orchard-2.0.0.zip","$base/tests/fixtures/clients/stock-board-1.0.0.zip")
        LockFile="$work/sdk.lock.json"; Probe="$work/anvilweave-sdk/upgrade-probe.lua"
    }
    & $compare @trialInputs -CreateLock -Origin example
    $runtime = if ($prefix.Count) {
        @{Runner=$exe;BaselineLuaDll=$prefix[0];CandidateLuaDll=$prefix[0]}
    } else { @{BaselineLua=$exe;CandidateLua=$exe} }
    & $compare @trialInputs @runtime -Trusted -CheckDowngrade -BaselineCoreDirectory $CoreDirectory -BaselineVersion 53.17-r2 -CandidateVersion 53.18-r1 -Report "$work/replay.json" | Out-Null
    $result = Get-Content -LiteralPath "$work/replay.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$result.bothPassed -or !$result.carrySaves -or $result.transfers.Count -ne 2) { throw 'SDK replay failed' }
    if (!$result.allPassed -or $result.candidateTransfers.Count -ne 2 -or
        $result.restart.status -ne 'passed' -or $result.downgrade.status -ne 'passed') {
        throw 'Incomplete restart or downgrade evidence'
    }
    $generator = Join-Path $base 'tests/portability/probe-generator.ps1'
    $sdkRoot = Join-Path $work 'anvilweave-sdk'
    $diagRuntime = if ($prefix.Count) { $runtime } else { @{Lua=$exe} }
    & "$sdkRoot/diagnose-update.ps1" @trialInputs @diagRuntime -Trusted -CarrySaves -BaselineCoreDirectory $CoreDirectory `
        -CandidateCoreDirectory $CoreDirectory -BaselineVersion 53.17-r2 -CandidateVersion 53.18-r1 -Report "$work/diagnosis.json" | Out-Null
    $diag = Get-Content -LiteralPath "$work/diagnosis.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$diag.allPassed -or $diag.control.status -ne 'passed' -or $diag.diagnosis.verdict -ne 'keep' -or
        $diag.diagnosis.mods.Count -ne 2 -or $diag.realGameVerified -or $diag.independentAuthorVerified) {
        throw 'Incomplete SDK update diagnosis'
    }
    'PASS extracted SDK update diagnosis'
    if ($prefix.Count) { & $generator -SdkDirectory $sdkRoot -Runner $exe -LuaDll $prefix[0] }
    else { & $generator -SdkDirectory $sdkRoot -Lua $exe }
    'PASS extracted SDK upgrade probe'
    $tool = Join-Path $work 'anvilweave-sdk/aw.ps1'
    $mods = Join-Path $work 'mods'
    [void][IO.Directory]::CreateDirectory($mods)
    Copy-Item -LiteralPath $CoreDirectory -Destination (Join-Path $mods 'anvilweave') -Recurse
    # Use the two real archives, not a module loaded from the source tree.
    & $tool pack aw_jobs_board -Root "$sdkRoot/examples" | Out-Null
    [IO.Compression.ZipFile]::ExtractToDirectory("$sdkRoot/examples/aw-jobs-board-1.0.0.zip",$mods)
    $reader="$mods/aw-jobs-board/scripts_modinstalled/internal/aw-jobs-board/simulation-example.lua"
    if ((Get-FileHash -LiteralPath $reader).Hash -ne (Get-FileHash -LiteralPath "$sdkRoot/simulation-example.lua").Hash) {
        throw 'The installed simulation reader differs from the SDK'
    }
    [IO.File]::Copy("$base/tests/upgrade/run.lua","$work/host.lua")
    foreach ($id in @('../outside','a/b','anvilweave','anvilweave-demo','anvilweave_demo_fr','CON','a..b','a__b',"a'b",'9id','')) {
        Assert-StarterRejected 'unique lowercase ID' { & $tool new $id -Root $work }
    }
    $catalog = @(& $tool templates)
    if (($catalog.Template -join ',') -cne 'stock,census,production,notices,panel,debug,compat,portable,lifecycle') { throw 'Missing starter' }
    $projects = [ordered]@{'lake-cellar'='stock'; sand_forge='production'}
    foreach ($sample in $catalog) { $projects[$sample.Sample] = $sample.Template }
    Assert-StarterRejected 'Unknown template' { & $tool new example '../wrong' -Root $work }
    Assert-StarterRejected 'Only new' { & $tool pack example -NoEditor -Root $work }
    & $tool new new_version -Version 2.3.4 -Build 3012 -Root $work -NoEditor | Out-Null
    & $tool pack new_version -Root $work | Out-Null
    $legacy = Join-Path $work 'new-version'
    if (!(Test-Path -LiteralPath "$work/new-version-2.3.4.zip") -or
        !([IO.File]::ReadAllText("$legacy/info.txt").Contains('[NUMERIC_VERSION:3012]')) -or
        (Test-Path -LiteralPath "$legacy/.anvilweave")) { throw 'Custom project generation failed' }
    [IO.File]::WriteAllText("$legacy/.luarc.json",'{"custom":true}')
    & $tool editor new_version -Root $work -WarningAction SilentlyContinue | Out-Null
    $stub = "$legacy/.anvilweave/api.lua"
    if (!(Test-Path -LiteralPath $stub)) { throw 'Missing retrofitted editor support' }
    [IO.File]::WriteAllText($stub,'-- local annotations')
    & $tool editor new_version -Root $work -WarningAction SilentlyContinue | Out-Null
    if ([IO.File]::ReadAllText($stub) -cne '-- local annotations' -or
        [IO.File]::ReadAllText("$legacy/.luarc.json") -cne '{"custom":true}') { throw 'Changed editor files' }
    & $tool pack new_version -Root $work | Out-Null
    [IO.File]::WriteAllText("$legacy/.anvilweave/local.lua",'-- private')
    Assert-StarterRejected 'Unexpected file' { & $tool pack new_version -Root $work }
    foreach ($id in $projects.Keys) {
        & $tool new $id $projects[$id] -Root "$work/" | Out-Null
        & $tool check $id -Root $work | Out-Null
        & $tool pack $id -Root $work | Out-Null
        $command = $id.Replace('_','-')
        if ((Get-FileHash -LiteralPath "$work/$command/.anvilweave/api.lua").Hash -ne
            (Get-FileHash -LiteralPath "$work/anvilweave-sdk/editor/api.lua").Hash) { throw 'Editor hints differ' }
        $cfg = [IO.File]::ReadAllText("$work/$command/.luarc.json") | ConvertFrom-Json
        if ($cfg.'runtime.version' -cne 'Lua 5.3' -or $cfg.'workspace.library'[0] -cne '.anvilweave') {
            throw 'Bad LuaLS configuration'
        }
        $zip = Join-Path $work "$command-0.1.0.zip"
        [IO.Compression.ZipFile]::ExtractToDirectory($zip,$mods)
        $files = @(Get-ChildItem -LiteralPath (Join-Path $mods $command) -File -Recurse)
        if ($files.Count -ne 4) { throw "Unexpected package contents: $command" }
        foreach ($file in $files) {
            $text = [IO.File]::ReadAllText($file.FullName)
            if ($text -match '@@[A-Z]+@@') { throw "Unexpanded template in $file" }
            if ($id -in $catalog.Sample) {
                $example = Join-Path $work ('anvilweave-sdk/examples/' + $file.FullName.Substring($mods.Length+1))
                if ((Get-FileHash -LiteralPath $example).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
                    throw "Bundled example differs from generated project: $example"
                }
            }
        }
    }
    $portable = & $tool audit 'fortress-pulse' -Root $mods
    if ($portable.Scripts -ne 1 -or $portable.Findings.Count -ne 0) { throw 'Portable starter leaked host calls' }
    $reviewDir = Join-Path $work 'host-review'
    [void][IO.Directory]::CreateDirectory($reviewDir)
    $sample = @(
        '-- dfhack.fake()',
        '--[=[ df.global.world ]=]',
        'local text=[==[require("plugins.fake")]==]',
        'local s="dfhack.foo() and df.world"',
        'local n=dfhack.units.getCitizens(true)',
        'local b=dfhack . units.getCitizens()',
        'local w=df.global.world',
        'require("plugins.eventful")',
        'reqscript("internal/anvilweave/hosts")',
        'local version="53.17-r1"',
        'package.loadlib("never.dll","test")',
        'pcall(require, "plugins.eventful")',
        'pcall( reqscript, -- comment before module name',
        '  [=[internal/anvilweave/hosts]=] )',
        'xpcall(require, debug.traceback, "gui.widgets")',
        'pcall(--[[ optional ]] require, "ffi" --[[ native ]])',
        'pcall(reqscript, "anvilweave")',
        'pcall(other, "plugins.unrelated")',
        'pcall(require, "plugins." .. suffix)',
        'pcall(loadSomething, require, "plugins.wrong_position")',
        'xpcall(other, require, "plugins.not_loader")',
        'obj:pcall(require, "plugins.method")',
        '-- pcall(require, "plugins.comment")',
        'local example=[=[xpcall(reqscript, handle, "internal/anvilweave/example")]=]',
        'error("review must not execute the file")'
    ) -join "`n"
    [IO.File]::WriteAllText("$reviewDir/sample.lua",$sample)
    [IO.File]::WriteAllText("$reviewDir/test.dll",'fixture')
    $review = & $tool audit $reviewDir
    $calls = @($review.Findings | Where-Object Kind -eq DFHack)
    $imports = @($review.Findings | Where-Object { $_.Kind -in 'Internal','Module' -or $_.Symbol -eq 'ffi' } |
        ForEach-Object { '{0}/{1}/{2}/{3}' -f $_.Kind,$_.Symbol,$_.Line,$_.Count })
    if (($imports -join ',') -cne 'Module/plugins.eventful/8/2,Internal/internal/anvilweave/hosts/9/2,Module/gui.widgets/15/1,Native/ffi/16/1') {
        throw "Incorrect SDK literal imports: $imports"
    }
    if ($review.Scripts -ne 1 -or $review.Findings.Count -ne 9 -or $calls.Count -ne 1 -or
        $calls[0].Count -ne 2 -or $calls[0].Line -ne 5 -or $calls[0].Symbol -cne 'dfhack.units.getCitizens' -or
        $review.Findings.Kind -notcontains 'Internal' -or $review.Findings.Kind -notcontains 'Release' -or
        [IO.File]::ReadAllText("$reviewDir/sample.lua") -cne $sample) { throw 'Incorrect SDK host review' }
    Write-Output 'SDK portability review passed on generated and legacy Lua.'
    $project = Join-Path $work 'river-cellar'
    $zip = Join-Path $work 'river-cellar-0.1.0.zip'
    $hash = (Get-FileHash -LiteralPath $zip).Hash
    Assert-StarterRejected 'already exists' { & $tool new river-cellar census -Root $work }
    & $tool pack river_cellar -Root $work | Out-Null
    $info = Join-Path $project 'info.txt'
    $text = [IO.File]::ReadAllText($info)
    [IO.File]::WriteAllText($info, $text.Replace('river_cellar','wrong_id'))
    Assert-StarterRejected 'Expected ID' { & $tool check river_cellar -Root $work }
    [IO.File]::WriteAllText($info, $text.Replace('0.1.0','0.2.0'))
    Assert-StarterRejected 'version numbers' { & $tool pack river_cellar -Root $work }
    [IO.File]::WriteAllText($info,$text)
    $entry = Join-Path $project 'scripts_modinstalled/river-cellar.lua'
    $text = [IO.File]::ReadAllText($entry)
    [IO.File]::WriteAllText($entry, $text.Replace('^1.2.0','^0.9.0'))
    Assert-StarterRejected 'dependency' { & $tool check river_cellar -Root $work }
    [IO.File]::WriteAllText($entry, $text + "-- Local change")
    Assert-StarterRejected 'Different archive' { & $tool pack river_cellar -Root $work }
    [IO.File]::WriteAllText((Join-Path $project 'local.ini'),'local')
    Assert-StarterRejected 'Unexpected file' { & $tool pack river_cellar -Root $work }
    if ($hash -ne (Get-FileHash -LiteralPath $zip).Hash) { throw 'Existing ZIP changed' }
    $extra = Join-Path $work 'lake-cellar/scripts_modinstalled/internal/lake-cellar'
    [void][IO.Directory]::CreateDirectory($extra)
    [IO.File]::WriteAllText((Join-Path $extra 'report.lua'),'return {}')
    & $tool check lake_cellar -Root $work | Out-Null
    # Check a nested asset in a fresh project, including the bytes in the ZIP.
    & $tool new image_check portable -Root $work | Out-Null
    $art = Join-Path $work 'image-check/scripts_modinstalled/art/icons'
    [void][IO.Directory]::CreateDirectory($art)
    $png = Join-Path $art '03.png'
    [IO.File]::WriteAllText($png,'wrong header')
    Assert-StarterRejected 'Invalid PNG header' { & $tool check image_check -Root $work }
    [IO.File]::WriteAllBytes($png,[byte[]]::new(524289))
    Assert-StarterRejected 'PNG exceeds' { & $tool pack image_check -Root $work }
    $logo = Join-Path $base 'assets/logo.png'
    $bytes = [IO.File]::ReadAllBytes($logo)
    $bytes[18] = 5
    [IO.File]::WriteAllBytes($png,$bytes)
    Assert-StarterRejected 'PNG dimensions' { & $tool check image_check -Root $work }
    [IO.File]::Copy($logo,$png,$true)
    & $tool pack image_check -Root $work | Out-Null
    $bundleZip = [IO.Compression.ZipFile]::OpenRead("$work/image-check-0.1.0.zip")
    try {
        $inputStream = $bundleZip.GetEntry('image-check/scripts_modinstalled/art/icons/03.png').Open()
        try {
            if ((Get-FileHash -InputStream $inputStream).Hash -ne (Get-FileHash -LiteralPath $logo).Hash) {
                throw 'Changed PNG in generated package'
            }
        } finally { $inputStream.Dispose() }
    } finally { $bundleZip.Dispose() }
    Write-Output 'SDK PNG path, header, size, dimensions and ZIP byte checks passed.'
    & $tool new sound_check portable -Root $work | Out-Null
    $sounds=Join-Path $work 'sound-check/scripts_modinstalled/sounds/ui'
    [void][IO.Directory]::CreateDirectory($sounds)
    $cue=Join-Path $sounds 'chime.wav'
    $sourceCue=Join-Path $base 'examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav'
    [IO.File]::WriteAllText($cue,'not a WAV file')
    Assert-StarterRejected 'Invalid PCM WAV' { & $tool check sound_check -Root $work }
    [IO.File]::WriteAllBytes($cue,[byte[]]::new(1048577))
    Assert-StarterRejected 'WAV exceeds' { & $tool pack sound_check -Root $work }
    $invalidWave=[IO.File]::ReadAllBytes($sourceCue)
    $invalidWave[34]=8
    [IO.File]::WriteAllBytes($cue,$invalidWave)
    Assert-StarterRejected 'Invalid PCM WAV' { & $tool check sound_check -Root $work }
    [IO.File]::Copy($sourceCue,$cue,$true)
    & $tool pack sound_check -Root $work | Out-Null
    $soundZip=[IO.Compression.ZipFile]::OpenRead("$work/sound-check-0.1.0.zip")
    try {
        $stream=$soundZip.GetEntry('sound-check/scripts_modinstalled/sounds/ui/chime.wav').Open()
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath $sourceCue).Hash) {
                throw 'Changed WAV in generated archive'
            }
        } finally { $stream.Dispose() }
    } finally { $soundZip.Dispose() }
    Write-Output 'SDK WAV header, size, format and ZIP byte checks passed.'
    # Native bundles are opt-in and separate. No binary is ever loaded here.
    $pack = Join-Path $work 'anvilweave-sdk/Pack-AnvilPlugin.ps1'
    $options = @{Root=$work; Version='1.0.0'; DFHackVersion=$DFHackVersion}
    $fake = Join-Path $extra 'wrong.plug.dll'
    [IO.File]::WriteAllText($fake,'plain text')
    Assert-StarterRejected 'Pack-AnvilPlugin' { & $tool pack lake_cellar -Root $work }
    Assert-StarterRejected 'PE DLL' { & $pack -Plugin $fake @options }
    Assert-StarterRejected 'plug\.dll' { & $pack -Plugin $info @options }
    Assert-StarterRejected 'exact DFHack' { & $pack -Plugin $fake -Root $work -Version 1.0.0 -DFHackVersion '../x' }
    if ($LuaDll) {
        [IO.File]::Copy($prefix[0],$fake,$true)
        Assert-StarterRejected 'Missing DFHack exports' { & $pack -Plugin $fake @options }
        $fixture = Join-Path (Split-Path -Parent $prefix[0]) 'plugins/eventful.plug.dll'
        if (Test-Path -LiteralPath $fixture) {
            & $pack -Plugin $fixture @options | Out-Null
            & $pack -Plugin $fixture @options | Out-Null
            $bundle = "eventful-1.0.0-dfhack-$DFHackVersion-win-x64"
            [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $work "$bundle.zip"),$work)
            $folder = Join-Path $work $bundle
            $manifest = [IO.File]::ReadAllText((Join-Path $folder 'manifest.json')) | ConvertFrom-Json
            $digest = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash
            if ($manifest.name -cne 'eventful' -or $manifest.version -ne '1.0.0' -or
                $manifest.file -cne 'eventful.plug.dll' -or $manifest.destination -ne 'hack/plugins' -or
                $manifest.dfhack -ne $options.DFHackVersion -or $manifest.platform -ne 'win-x64' -or
                $digest -ne $manifest.sha256 -or $digest -ne (Get-FileHash -LiteralPath (Join-Path $folder $manifest.file)).Hash -or
                !(Test-Path -LiteralPath (Join-Path $folder 'INSTALL.txt')) -or
                @(Get-ChildItem -LiteralPath $folder -Force).Count -ne 3) { throw 'Native package mismatch' }
            Write-Output 'Native package passed on the local eventful plugin (packaging only).'
            & (Join-Path $base 'tests/sdk/plugins.ps1') -Work $work -Bundle $bundle -DFHackVersion $DFHackVersion
        }
    }
    Push-Location -LiteralPath $work
    try {
        & $exe @prefix (Join-Path $base 'tests/sdk/types.lua')
        if ($LASTEXITCODE) { throw 'SDK declaration test failed' }
        & $exe @prefix (Join-Path $base 'tests/sdk/jobs-board.lua')
        if ($LASTEXITCODE) { throw 'Packaged Jobs Board test failed' }
        & $exe @prefix (Join-Path $base 'tests/sdk/center-roundtrip.lua')
        if ($LASTEXITCODE) { throw 'SDK conflict report import failed' }
        & $exe @prefix (Join-Path $base 'tests/sdk/projects.lua')
        if ($LASTEXITCODE) { throw 'Generated mod tests failed' }
    } finally { Pop-Location }
} finally {
    $actual = Get-Item -LiteralPath $work -Force
    if ($actual.Name -cne $name -or $actual.Parent.FullName -ne $parent.FullName.TrimEnd('\','/') -or
        ($actual.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected test directory $work" }
    Remove-Item -LiteralPath $actual.FullName -Recurse -Force
}
