# Write one external config probe for test-portability.ps1 -CarrySaves.
# Example: ./new-upgrade-probe.ps1 -ModId orchard -Setting target -Default 20 -SiteA 31 -SiteB 17 -Updated 32 -Output ./target.lua
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ModId,
    [Parameter(Mandatory)][string]$Setting,
    [Parameter(Mandatory)][AllowEmptyString()][string]$Default,
    [Parameter(Mandatory)][AllowEmptyString()][string]$SiteA,
    [Parameter(Mandatory)][AllowEmptyString()][string]$SiteB,
    [Parameter(Mandatory)][AllowEmptyString()][string]$Updated,
    [Parameter(Mandatory)][string]$Output,
    [ValidateSet('integer','boolean','string')][string]$Kind='integer'
)
$ErrorActionPreference='Stop'
foreach ($name in $ModId,$Setting) {
    if ($name -cnotmatch '\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z') {
        throw 'Use the registered AW mod ID and one valid config key.'
    }
}

function ConvertTo-ProbeLiteral([string]$Value) {
    switch ($Kind) {
        'integer' {
            # Use the range that round-trips through a double-precision JSON reader.
            if ($Value -cnotmatch '\A(0|-?[1-9][0-9]{0,15})\z' -or
                [Math]::Abs([long]$Value) -gt 9007199254740991) {
                throw 'Use decimal integers from -9007199254740991 to 9007199254740991.'
            }
            return $Value
        }
        'boolean' {
            $boolean = $Value.ToLowerInvariant()
            if ($boolean -cnotmatch '\A(true|false)\z') { throw 'Use true or false for boolean settings.' }
            return $boolean
        }
        'string' {
            if ($Value -match '\p{Cc}') { throw 'Use single-line strings without control characters.' }
            return "'" + $Value.Replace('\','\\').Replace("'","\'") + "'"
        }
    }
}
$values = @(foreach ($v in $Default,$SiteA,$SiteB,$Updated) { ConvertTo-ProbeLiteral $v })
if ($values[1].Equals($values[2]) -or $values[1].Equals($values[3])) {
    throw 'SiteA must differ from both SiteB and Updated.'
}
if ($values[0] -cin $values[1..3] -or $values[2].Equals($values[3])) {
    Write-Warning 'Repeated values can mask resets or swapped sites. Prefer four distinct values where possible.'
}

# Interpolate only validated identifiers and encoded scalars. Never evaluate user content.
$header = "-- Generated AW config probe. Keep this file outside the client ZIP." + [char]10 +
    "local id, key = '$ModId', '$Setting'" + [char]10 +
    "local default, a, b, updated = " + ($values -join ', ') + [char]10
$body = @'
local aw, ctx = ...
if ctx.phase~='loaded' then return end
assert(({'A','B','A'})[ctx.index]==ctx.site, 'Expected the A-B-A load sequence')
local m = aw.mod(id)
local function expect(value)
    local actual = m:config(key)
    assert(actual==value, ('%s %s site %s #%d %s.%s expected %s, got %s'):format(
        ctx.stage, ctx.order, ctx.site, ctx.index, id, key, tostring(value), tostring(actual)))
end
local function write(value)
    m:configure{[key]=value}
    expect(value)
end
if ctx.stage=='baseline' then
    expect(({default,default,a})[ctx.index])
    if ctx.index<3 then write(({a,b})[ctx.index]) end
elseif ctx.stage=='candidate' then
    expect(({a,b,updated})[ctx.index])
    if ctx.index==1 then write(updated) end
elseif ctx.stage=='restart' or ctx.stage=='downgrade' then
    expect(({updated,b,updated})[ctx.index])
    return true, ctx.stage
else
    error('Use -CarrySaves with this probe')
end
return true
'@
$path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$leaf = [IO.Path]::GetFileName($path)
if ([IO.Path]::GetExtension($leaf) -ine '.lua' -or $leaf.Contains(':') -or
    $leaf -match '^(con|prn|aux|nul|com[1-9]|lpt[1-9])\.') {
    throw 'Choose a new .lua file for the external probe.'
}
$bytes = [Text.UTF8Encoding]::new($false,$true).GetBytes($header + $body.Replace([string][char]13,'') + [char]10)
$stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
"Created $path"
