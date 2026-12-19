# Regression test of the standalone SDK client test driver and two frozen client packages.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll,
    [string]$DFHackVersion='53.17-r2',
    [string]$SdkDirectory,
    [string]$CoreDirectory,
    [string]$PackageDirectory
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo = Split-Path -Parent $PSScriptRoot
if (!$SdkDirectory) { $SdkDirectory = Join-Path $repo 'sdk' }
if (!$CoreDirectory) { $CoreDirectory = Join-Path $repo 'mod/anvilweave' }
$test = Join-Path $SdkDirectory 'test-clients.ps1'
$params = @{CoreDirectory=$CoreDirectory; DFHackVersion=$DFHackVersion}
if ($PSCmdlet.ParameterSetName -eq 'DFHack') {
    $params.Runner=$Runner
    $params.LuaDll=$LuaDll
} else { $params.Lua=$Lua }

function Assert-ClientFailure([string]$Pattern,[scriptblock]$Action) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        Write-Output "PASS rejected $Pattern"
        return
    }
    throw "Expected the client test to fail with $Pattern"
}

function New-EditedPackage([string]$Entry,[string]$Find,[string]$Replace) {
    Copy-Item -LiteralPath $orchard -Destination $bad -Force
    $zip = [IO.Compression.ZipFile]::Open($bad, [IO.Compression.ZipArchiveMode]::Update)
    try {
        if ($Find) {
            $existing = $zip.GetEntry($Entry)
            $reader = [IO.StreamReader]::new($existing.Open())
            try { $source = $reader.ReadToEnd() } finally { $reader.Dispose() }
            if (!$source.Contains($Find)) { throw "Missing test marker $Find" }
            $Replace = $source.Replace($Find,$Replace)
            $existing.Delete()
        }
        $writer = [IO.StreamWriter]::new($zip.CreateEntry($Entry).Open())
        try { $writer.Write($Replace) } finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
}

$root = Join-Path ([IO.Path]::GetTempPath()) ('AW client kit '+[guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $root) { throw "Unexpected directory $root" }
[void][IO.Directory]::CreateDirectory($root)
try {
    if (!$PackageDirectory) { $PackageDirectory = Join-Path $repo 'tests/fixtures/clients' }
    $orchard = Join-Path $PackageDirectory 'orchard-2.0.0.zip'
    $board = Join-Path $PackageDirectory 'stock-board-1.0.0.zip'
    if ((Get-FileHash -LiteralPath $orchard).Hash -ne '71f165125cfadb5371d55f8a1c56f9c4acb61eb4a93e9a05680a437eca93388b' -or
        (Get-FileHash -LiteralPath $board).Hash -ne 'f8c6433aa55edfed751b95964e403cab7b44117905108f7aac8aec536aff5a1a') {
        throw 'Expected the frozen Orchard 2.0.0 and Stock Board 1.0.0 ZIPs'
    }
    # Pin the actual installed archives. Compare the example files separately
    # since the same input may compress differently on another .NET runtime.
    . (Join-Path $SdkDirectory 'Archive.ps1')
    $samples = Join-Path $SdkDirectory 'examples'
    if (!(Test-Path -LiteralPath $samples)) { $samples = Join-Path $repo 'examples' }
    foreach ($name in 'orchard','stock-board') {
        $sample = Join-Path $samples $name
        $archive = if ($name -eq 'orchard') { $orchard } else { $board }
        $files = @(Get-AnvilSourcePaths $sample '')
        Assert-AnvilArchive @{Name=$name;Source=$sample;Paths=$files} $archive
    }
    $probe = Join-Path $root 'client probe.lua'
    $bad = Join-Path $root 'bad.zip'
    $verify = @'
local aw, ctx = ...
if ctx.phase~='loaded' then return end
local function check(target,updates)
    local found = {}
    for _,r in ipairs(aw.debugSnapshot('stock_board',{kind='watch'}).entries) do found[r.key]=r.value end
    assert(found.target==target and found.updates==updates, 'stale or duplicate subscription')
end
if not aw.check('orchard') then
    check(nil,1)
    return
end
check(ctx.index==3 and 31 or 20,1)
local ok,stock = aw.mod('stock_board'):readShared('orchard','stock','^1.0.0')
assert(ok and stock.apples==12)
if ctx.index==1 then
    local write=dfhack.persistent.saveSiteData
    dfhack.persistent.saveSiteData=function() error('simulated storage failure') end
    local m=aw.mod('orchard')
    local saved,why=pcall(m.configure,m,{target=25})
    dfhack.persistent.saveSiteData=write
    assert(not saved and tostring(why):find('simulated storage failure',1,true))
    check(20,1)
    aw.mod('orchard'):configure{target=31}
    aw.mod('orchard'):configure{target=31}
    check(31,2)
    m:shareConfig('target','2.0.0')
    check(nil,3)
    local report=aw.diagnostics('stock_board')
    if report.shared then
        local reason=assert(report.shared[1])
        assert(reason.reason=='interface_version' and reason.actual=='2.0.0' and reason.expected=='^1.0.0')
    end
    m:shareConfig('target','1.0.0')
    check(31,4)
    aw.stop('orchard')
    check(nil,5)
    aw.restart('orchard')
    check(31,6)
    assert(not pcall(m.configure,m,{target=5}))
end
'@
    [IO.File]::WriteAllText($probe,$verify)
    $result = @(& $test @params -Package $orchard,$board -Trusted -Probe $probe)
    if ($result -cnotcontains 'PASS forward A-B-A' -or $result -cnotcontains 'PASS reverse A-B-A') { throw 'Missing test order' }
    $result
    & $test @params -Package $board -Trusted -Probe $probe

    Assert-ClientFailure '-Trusted' { & $test @params -Package $orchard -Probe $probe }
    Assert-ClientFailure 'Duplicate or reserved' { & $test @params -Package $board,$board -Trusted }
    foreach ($entry in 'orchard/../outside.txt','orchard/INFO.txt','orchard/NUL.txt','another/info.txt') {
        New-EditedPackage $entry '' 'invalid'
        Assert-ClientFailure 'Unsafe or duplicate|Multiple package roots' { & $test @params -Package $bad -Trusted }
    }
    $entry = 'orchard/scripts_modinstalled/orchard.lua'
    New-EditedPackage $entry "anvilweave='^1.42.0'" "anvilweave='^1.42.0',missing_mod='*'"
    Assert-ClientFailure 'missing_mod' { & $test @params -Package $bad -Trusted }
    New-EditedPackage $entry 'start=function(m)' "start=function(m) error('client start failed')"
    Assert-ClientFailure 'client start failed' { & $test @params -Package $bad -Trusted }
    [IO.File]::WriteAllText($probe,"local _,ctx=...; if ctx.order=='reverse' and ctx.index==3 then error('probe failed') end")
    Assert-ClientFailure 'probe failed' { & $test @params -Package $orchard,$board -Trusted -Probe $probe }
    [IO.File]::WriteAllText($probe,'os.exit(0)')
    Assert-ClientFailure 'Client test failed' { & $test @params -Package $board -Trusted -Probe $probe }
    [IO.File]::WriteAllText($probe,"print('PASS forward A-B-A'); os.exit(0)")
    Assert-ClientFailure 'Client test failed' { & $test @params -Package $board -Trusted -Probe $probe }
    'PASS SDK client kit'
} finally {
    $dir = Get-Item -LiteralPath $root -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($root) -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $root" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
