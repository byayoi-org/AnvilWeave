# Verify the published protocol samples with AW's Lua and the actual optional DLL.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Runner,
    [Parameter(Mandatory)][string]$LuaDll,
    [Parameter(Mandatory)][string]$ModulePath,
    [string]$CoreDirectory,
    [string]$Vectors,
    [string]$CargoVectors
)
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if (!$Vectors) { $Vectors=Join-Path $repo 'relay/vectors.json' }
if (!$CoreDirectory) { $CoreDirectory=Join-Path $repo 'mod/anvilweave' }
$exe=(Get-Command -Name $Runner -CommandType Application).Source
$dll=(Get-Item -LiteralPath $LuaDll).FullName
$module=(Get-Item -LiteralPath $ModulePath).FullName
$sample=Get-Content -LiteralPath $Vectors -Raw -Encoding UTF8 | ConvertFrom-Json
$parent=Join-Path $repo 'dist/remote-1450'
[void][IO.Directory]::CreateDirectory($parent)
if ((Get-Item -LiteralPath $parent).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Unexpected test root $parent"
}
$name='awx-vectors-'+[guid]::NewGuid().ToString('N')
$base=Join-Path $parent $name
$null=New-Item -ItemType Directory -Path $base
$envValues=@{
    AW_VECTOR_ROOT=$base
    AW_VECTOR_DLL=$module
    AW_VECTOR_CORE=(Get-Item -LiteralPath $CoreDirectory).FullName
}
$old=@{}
foreach ($key in $envValues.Keys) { $old[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }

# Pass data, never generated Lua code. Preserve embedded newlines in malformed inputs.
function ConvertTo-VectorBytes([string]$Wire) {
    [BitConverter]::ToString([Text.Encoding]::UTF8.GetBytes($Wire)).Replace('-','')
}

try {
    foreach ($slot in 'source','target','copy','elsewhere') {
        $null=New-Item -ItemType Directory -Path (Join-Path $base $slot)
    }
    $lines=@("$($sample.service) $($sample.kid) $($sample.public_key) $($sample.now) $($sample.manifest)")
    foreach ($entry in $sample.valid.PSObject.Properties) {
        $group=if ($sample.requests -contains $entry.Name) { 'request' } else { 'service' }
        $lines+="$group $($entry.Name) $(ConvertTo-VectorBytes $entry.Value)"
    }
    foreach ($entry in $sample.reject_as_signed) {
        $lines+="reject $($entry.error) $(ConvertTo-VectorBytes $entry.wire)"
    }
    foreach ($entry in $sample.mismatched_grants) {
        $lines+="mismatch $($entry.mismatch) $(ConvertTo-VectorBytes $entry.wire)"
    }
    [IO.File]::WriteAllLines((Join-Path $base 'vectors.txt'),[string[]]$lines,[Text.Encoding]::ASCII)
    foreach ($key in $envValues.Keys) { [Environment]::SetEnvironmentVariable($key,$envValues[$key],'Process') }
    $output=@(& $exe $dll (Join-Path $PSScriptRoot 'vectors.lua') 2>&1)
    $output
    if ($LASTEXITCODE -or $output[-1] -cne 'PASS AWX1 signed state machine') {
        throw "AWX1 fixture failed, exit $LASTEXITCODE"
    }
    if ($CargoVectors) {
        $cargo=Get-Content -LiteralPath $CargoVectors -Raw -Encoding UTF8 | ConvertFrom-Json
        $lines=@("$($cargo.service) $($cargo.kid) $($cargo.public_key) $($cargo.now) $($cargo.manifest) $($cargo.body)")
        foreach ($entry in $cargo.valid.PSObject.Properties) {
            $group=if ($cargo.requests -contains $entry.Name) { 'request' } else { 'service' }
            $lines+="$group $($entry.Name) $(ConvertTo-VectorBytes $entry.Value)"
        }
        foreach ($entry in $cargo.reject_as_signed) {
            $lines+="reject $($entry.error) $(ConvertTo-VectorBytes $entry.wire)"
        }
        foreach ($entry in $cargo.mismatched_grants) {
            $lines+="mismatch $($entry.mismatch) $(ConvertTo-VectorBytes $entry.wire)"
        }
        foreach ($entry in $cargo.additional.PSObject.Properties) {
            $lines+="extra $(ConvertTo-VectorBytes $entry.Value.body) $(ConvertTo-VectorBytes $entry.Value.wire)"
        }
        foreach ($entry in $cargo.reject_bodies) { $lines+="body invalid $(ConvertTo-VectorBytes $entry)" }
        foreach ($entry in $cargo.wrong_bodies) { $lines+="body different $(ConvertTo-VectorBytes $entry)" }
        [IO.File]::WriteAllLines((Join-Path $base 'cargo.txt'),[string[]]$lines,[Text.Encoding]::ASCII)
        $output=@(& $exe $dll (Join-Path $PSScriptRoot 'cargo-vectors.lua') 2>&1)
        $output
        if ($LASTEXITCODE -or $output[-1] -cne 'PASS AWX2 signed vectors and manifest bindings') {
            throw "AWX2 fixture failed, exit $LASTEXITCODE"
        }
    }
} finally {
    foreach ($key in $envValues.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key],'Process') }
    $dir=Get-Item -LiteralPath $base -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($base) -or $dir.Name -cne $name -or
        $dir.Parent.FullName -ne [IO.Path]::GetFullPath($parent) -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $base" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
