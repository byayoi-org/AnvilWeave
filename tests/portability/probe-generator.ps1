# Exercise only local fixtures with the generated Lua. Works with an extracted SDK.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [string]$SdkDirectory = (Join-Path $PSScriptRoot '../../sdk'),
    [Parameter(ParameterSetName='Lua')][string]$Lua = 'lua',
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$LuaDll
)
$ErrorActionPreference='Stop'
$tool = (Get-Item -LiteralPath (Join-Path $SdkDirectory 'new-upgrade-probe.ps1')).FullName
$prefix = @()
if ($PSCmdlet.ParameterSetName -eq 'DLL') {
    $Lua = $Runner
    $prefix = @((Get-Item -LiteralPath $LuaDll).FullName)
}
$exe = (Get-Command -Name $Lua -CommandType Application | Select-Object -First 1).Source
$name = 'AW-probe-' + [guid]::NewGuid().ToString('N')
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) $name)).FullName
try {
    Push-Location -LiteralPath $work
    try {
        $base = @{ModId='orchard'; Setting='target'; Default=20; SiteA=31; SiteB=17; Updated=32}
        & $tool @base -Output ./target.lua | Out-Null
        $hash = (Get-FileHash -LiteralPath ./target.lua).Hash
        function Assert-RejectedProbe([hashtable]$Replace) {
            $args2 = $base.Clone()
            $args2.Output = './refused.lua'
            foreach ($key in $Replace.Keys) { $args2[$key] = $Replace[$key] }
            try { & $tool @args2 | Out-Null } catch { return }
            throw "Accepted invalid probe with overridden keys $($Replace.Keys)"
        }
        Assert-RejectedProbe @{Output='./target.lua'; Updated=75}
        Assert-RejectedProbe @{Output='./target.ps1'}
        Assert-RejectedProbe @{ModId="abc' --"}
        Assert-RejectedProbe @{Setting='bad key'}
        Assert-RejectedProbe @{Updated='32; error(0)'}
        Assert-RejectedProbe @{SiteB='9007199254740992'}
        Assert-RejectedProbe @{Default='9.5'}
        Assert-RejectedProbe @{Updated=31}
        Assert-RejectedProbe @{SiteB=31}
        Assert-RejectedProbe @{Kind='boolean'; Default=$false; SiteA='yes'; SiteB=$false; Updated=$false}
        Assert-RejectedProbe @{Kind='string'; SiteB=('line' + [char]10 + 'break')}
        if ((Get-FileHash -LiteralPath ./target.lua).Hash -ne $hash -or
            (Test-Path -LiteralPath ./refused.lua) -or (Test-Path -LiteralPath ./target.ps1)) {
            throw 'Rejected input wrote or replaced a file.'
        }
        & $tool -ModId orchard -Setting 'board.enabled' -Kind boolean -Default $false -SiteA true -SiteB False -Updated $false -Output ./flag.lua -WarningAction SilentlyContinue | Out-Null
        & $tool -ModId orchard -Setting 'menu' -Kind string -Default '' -SiteA "Bob's" -SiteB 'a\b' -Updated "'; error(1) --" -Output ./choice.lua | Out-Null
        & $tool -ModId orchard -Setting 'limit' -Default -10 -SiteA -9007199254740991 -SiteB 0 -Updated 9007199254740991 -Output ./bounds.lua | Out-Null
        $test = @'
local function replay(file, key, default, a, b, updated)
    local f = assert(loadfile(file..'.lua','t'))
    local m, writes, site = {}, 0
    local sites = {A=default,B=default}
    function m:config(k)
        assert(k==key)
        return sites[site]
    end
    function m:configure(patch)
        assert(patch[key]~=nil)
        writes = writes+1
        sites[site] = patch[key]
    end
    local aw = {mod=function(id) assert(id=='orchard'); return m end}
    for _,phase in ipairs{'registered','unloaded'} do
        assert(f(aw,{phase=phase})==nil)
    end
    local function call(stage, i)
        site = ({'A','B','A'})[i]
        return f(aw, {phase='loaded',order='forward',site=site,index=i,stage=stage})
    end
    assert(not pcall(call,'fresh',1))
    for _,stage in ipairs{'baseline','candidate','restart','downgrade'} do
        if stage~='baseline' then
            local saved = sites.A
            sites.A = 'wrong value'
            local before = writes
            local ok, reason = pcall(call,stage,1)
            assert(not ok and tostring(reason):find('expected',1,true))
            assert(writes==before, 'wrote before checking the imported value')
            sites.A = saved
        end
        for i=1,3 do
            local ok, why = call(stage,i)
            assert(ok==true)
            if stage=='restart' or stage=='downgrade' then assert(why==stage) end
        end
        if stage=='baseline' then assert(writes==2 and sites.A==a and sites.B==b)
        else assert(writes==3 and sites.A==updated and sites.B==b) end
    end
end
replay('target','target',20,31,17,32)
replay('bounds','limit',-10,-9007199254740991,0,9007199254740991)
replay('flag','board.enabled',false,true,false,false)
replay('choice','menu','',"Bob's",'a\\b',"'; error(1) --")
print('PASS generated upgrade probes, value checks, refusals, restart and downgrade reads')
'@
        [IO.File]::WriteAllText("$work/run.lua",$test,[Text.UTF8Encoding]::new($false))
        & $exe @prefix 'run.lua'
        if ($LASTEXITCODE -ne 0) { throw 'Generated probe tests failed' }
    } finally { Pop-Location }
} finally {
    $dir = Get-Item -LiteralPath $work -Force
    if ($dir.FullName -cne [IO.Path]::GetFullPath($work) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $work" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
