# Exercise an extracted SDK and core with disposable projects only.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Core,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Sdk=(Get-Item -LiteralPath $Sdk).FullName
$tool=Join-Path $Sdk 'aw.ps1'
$runtime=if ($Runner) { @{Runner=$Runner;LuaDll=$LuaDll} } else { @{Lua=$Lua} }
$runtime.CoreDirectory=(Get-Item -LiteralPath $Core).FullName
$clients=Join-Path $Sdk 'test-clients.ps1'
$name='AW aliases '+[guid]::NewGuid().ToString('N')
$root=Join-Path ([IO.Path]::GetTempPath()) $name
$project="$root/river-cellar"
$main="$project/scripts_modinstalled/river-cellar.lua"
$aliasFile="$project/scripts_modinstalled/rc.lua"
$manifest="$project/aw-aliases.txt"

function Assert-AliasRejected([string]$Case,[scriptblock]$Attempt,[string]$Pattern='.') {
    try { & $Attempt | Out-Null }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Unexpected acceptance of $Case"
}
function Test-AliasChange([string]$Path,$Replacement,[string]$Case) {
    $original=[IO.File]::ReadAllBytes($Path)
    try {
        if ($null -eq $Replacement) { Remove-Item -LiteralPath $Path }
        else { [IO.File]::WriteAllText($Path,$Replacement) }
        foreach ($action in 'check','pack') {
            Assert-AliasRejected "$action $Case" { & $tool $action river_cellar -Root $root } 'alias|unexpected file'
        }
        if (Test-Path -LiteralPath "$root/river-cellar-0.1.0.zip") { throw "Partial ZIP for $Case" }
    } finally { [IO.File]::WriteAllBytes($Path,$original) }
}
function Assert-AliasArchive([string]$Package,[string[]]$Extra=@()) {
    & $tool check $Package -Root $root | Out-Null
    & $tool pack $Package -Root $root | Out-Null
    $path="$root/$Package-0.1.0.zip"
    $zip=[IO.Compression.ZipFile]::OpenRead($path)
    try {
        $files=@('info.txt','README.md','LICENSE',"scripts_modinstalled/$Package.lua")+$Extra
        $expected=$files | ForEach-Object { "$Package/$_" }
        if (Compare-Object $expected $zip.Entries.FullName -CaseSensitive) { throw "Wrong files in $Package" }
    } finally { $zip.Dispose() }
    $path
}
if (Test-Path -LiteralPath $root) { throw "Unexpected test directory $root" }
[void][IO.Directory]::CreateDirectory($root)
try {
    & $tool new river_cellar stock -Aliases @('rc','cellar-quick') -NoEditor -Root $root | Out-Null
    $names=[IO.File]::ReadAllLines($manifest)
    if (Compare-Object @('rc','cellar-quick') $names -CaseSensitive) { throw 'Alias declaration mismatch' }
    foreach ($bad in 'river-cellar-bad','anvilweave','rc','RC','con','lpt1','../escape','dir/rc','x\rc','rc.lua','x_y','9cmd','x--y',('x'*65)) {
        Assert-AliasRejected "new alias $bad" {
            & $tool new river_cellar_bad stock -Aliases @('rc',$bad) -Root $root
        } 'command alias'
        if (Test-Path -LiteralPath "$root/river-cellar-bad") { throw 'Invalid alias produced a project' }
    }
    Assert-AliasRejected 'empty alias' {
        & $tool new empty_name -Aliases @('') -Root $root
    } 'alias'
    Assert-AliasRejected 'over 16 aliases' {
        & $tool new too_many -Aliases @(1..17 | ForEach-Object { "rc$_" }) -Root $root
    } 'command aliases'
    Test-AliasChange $manifest $null 'undeclared wrappers'
    Test-AliasChange $manifest "rc`ncellar-quick`nrc`n" 'duplicate name'
    Test-AliasChange $manifest "rc`n../cellar-quick`n" 'path escape'
    $wrapper=[IO.File]::ReadAllText($aliasFile)
    Test-AliasChange $aliasFile $null 'missing wrapper'
    Test-AliasChange $aliasFile ($wrapper.Replace('river-cellar','other-mod')) 'wrong owner'
    Test-AliasChange $aliasFile ("aw.register('other', {})`n"+$wrapper) 'extra registration'
    Test-AliasChange $aliasFile ($wrapper+"`0") 'trailing NUL'
    $source=[IO.File]::ReadAllText($main)
    Test-AliasChange $main ($source -replace 'function command\(', 'function hidden(') 'missing command'
    Test-AliasChange $main ("aw.register(ID, {})`n"+$source) 'multiple owner registrations'
    Test-AliasChange $main ($source+"`naw --[[ extra ]] . register(ID, {})`n") 'comment between tokens'
    $note="--[=[`nfunction command() end`naw.register(ID, {})`n]=]`nlocal text='aw.register(ID, {})'`n"
    [IO.File]::WriteAllText($main,$note+$source)
    & $tool check river_cellar -Root $root | Out-Null
    [IO.File]::WriteAllText($main,$source)
    $extra=@('aw-aliases.txt','scripts_modinstalled/rc.lua')
    $parcel=Assert-AliasArchive river-cellar ($extra+'scripts_modinstalled/cellar-quick.lua')
    & $tool new town_watch stock -Root $root | Out-Null
    Assert-AliasRejected 'no exported command' { & $tool alias town_watch -Aliases tw -Root $root } 'command'
    $ordinary=Assert-AliasArchive town-watch
    'PASS alias creation, invalid declarations, wrapper integrity and unchanged single-entry ZIP'

    # An existing project already exporting command can opt in without a main file rewrite.
    $legacy="$root/existing"
    [void][IO.Directory]::CreateDirectory($legacy)
    & $tool new river_cellar stock -NoEditor -Root $legacy | Out-Null
    $legacyMain="$legacy/river-cellar/scripts_modinstalled/river-cellar.lua"
    Copy-Item -LiteralPath $main -Destination $legacyMain
    & $tool alias river_cellar -Aliases rc -Root $legacy | Out-Null
    & $tool check river_cellar -Root $legacy | Out-Null
    if ((Get-FileHash -LiteralPath $main).Hash -ne (Get-FileHash -LiteralPath $legacyMain).Hash) { throw 'Alias changed existing main' }
    Assert-AliasRejected 'second alias action' { & $tool alias river_cellar -Aliases other -Root $legacy } 'manifest'
    $log=@(& $clients -Package @($parcel,$ordinary) -Trusted @runtime)
    foreach ($alias in $names) {
        if (@($log -ceq "scan alias $alias -> river-cellar").Count -ne 2) { throw "Missing alias scans for $alias" }
    }
    # A real export must be reachable during a module scan, not just present in the text.
    $early=$source.Replace('function command(', "if dfhack_flags.module then return end`nfunction command(")
    [IO.File]::WriteAllText($legacyMain,$early)
    & $tool pack river_cellar -Root $legacy | Out-Null
    Assert-AliasRejected 'unreachable export' {
        & $clients -Package "$legacy/river-cellar-0.1.0.zip" -Trusted @runtime
    } 'does not export command'
    'PASS existing command, module export and forward/reverse alias scans'

    & $tool new north_gate stock -Aliases rc -Root $root | Out-Null
    & $tool new rc stock -Root $root | Out-Null
    foreach ($other in 'north-gate','rc') {
        $peer=if ($other -eq 'rc') { Assert-AliasArchive rc } else { Assert-AliasArchive north-gate $extra }
        $report=& "$Sdk/PackageReview.ps1" -Path @($project,"$root/$other")
        $hits=@($report.findings | Where-Object code -eq 'entry_collision')
        if ($hits.Count -ne 1 -or ($hits[0].packages -join ',') -ne '1,2' -or
            ($hits[0].evidence.name -join ',') -cne 'rc,rc') { throw "Missing rc collision for $other" }
        $pair=@($parcel,$peer)
        foreach ($order in 'forward','reverse') {
            Assert-AliasRejected "$order $other" { & $clients -Package $pair -Trusted @runtime } "(?=.*rc)(?=.*river-cellar)(?=.*$other).*collision"
            [array]::Reverse($pair)
        }
    }
    'PASS alias/alias and alias/main conflicts in static review and client preflight'

    # The update report must distinguish an identified collision from unknown live resolution.
    $options=@{BaselineCoreDirectory=$runtime.CoreDirectory;CandidateCoreDirectory=$runtime.CoreDirectory
        BaselineVersion='53.18-r1';CandidateVersion='53.18-r1';Trusted=$true}
    if ($Runner) {
        $options.Runner=$Runner
        $options.BaselineLuaDll=$options.CandidateLuaDll=$LuaDll
    } else { $options.Lua=$Lua }
    & $tool new host_example stock -Aliases he -NoEditor -Root $root | Out-Null
    $src="$root/host-example/scripts_modinstalled/host-example.lua"
    [IO.File]::WriteAllText($src,"local read = dfhack.getDFVersion`n"+[IO.File]::ReadAllText($src))
    & $tool pack host_example -Root $root | Out-Null
    $cases=[ordered]@{command_collision=$peer;alias_resolution=$ordinary;host_access="$root/host-example-0.1.0.zip"}
    foreach ($reason in $cases.Keys) {
        $clientSet=@{Package=@($parcel,$cases[$reason]);LockFile="$root/$reason.lock.json"}
        & "$Sdk/test-portability.ps1" @clientSet -CreateLock -Origin local | Out-Null
        $report="$root/$reason.json"
        Assert-AliasRejected "diagnosis $reason" {
            & "$Sdk/diagnose-update.ps1" @clientSet @options -Report $report
        } "reason=$reason"
        $data=Get-Content -LiteralPath $report -Raw | ConvertFrom-Json
        $diag=$data.diagnosis
        if ($diag.reason -ne $reason -or $data.allPassed) { throw "Unexpected classification for $reason" }
        if ($reason -eq 'command_collision') {
            if ($diag.verdict -ne 'dependency' -or $diag.collision.command -cne 'rc' -or
                ($diag.collision.packages -join ',') -cne 'river-cellar,rc') { throw 'Missing command owners' }
        } elseif ($reason -eq 'alias_resolution') {
            $owner=@($diag.mods | Where-Object reason -eq $reason)
            if ($diag.verdict -ne 'unverified' -or $owner.Count -ne 1 -or $owner[0].id -ne 'river_cellar' -or
                ($owner[0].aliases -join ',') -cne 'rc,cellar-quick') { throw 'Wrong alias attribution' }
        }
    }
    'PASS collision evidence, alias resolution and direct host review remain distinct'
} finally {
    $item=Get-Item -LiteralPath $root -Force
    if ($item.FullName -cne [IO.Path]::GetFullPath($root) -or $item.Name -cne $name -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected fixture path' }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}
