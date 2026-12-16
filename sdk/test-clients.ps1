# Exercise reviewed SDK packages in an isolated directory, never in a game installation.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$CoreDirectory,
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Package,
    [Parameter(ParameterSetName='Lua')][string]$Lua = 'lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll,
    [ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$DFHackVersion = '53.17-r2',
    [string]$Probe,
    [switch]$Trusted
)
$ErrorActionPreference = 'Stop'
if (!$Trusted) { throw 'Review the core, packages, probe and runtime first. Pass -Trusted to execute Lua. This is not a sandbox.' }
. (Join-Path $PSScriptRoot 'Archive.ps1')

$runtime = @()
if ($PSCmdlet.ParameterSetName -eq 'DFHack') {
    $Lua = $Runner
    $runtime = @((Get-Item -LiteralPath $LuaDll).FullName)
}
$exe = (Get-Command -Name $Lua -CommandType Application | Select-Object -First 1).Source
$scripts = Join-Path $CoreDirectory 'scripts_modinstalled'
Assert-AnvilPath (Join-Path $scripts 'anvilweave.lua') $false
$parent = [IO.DirectoryInfo]::new([IO.Path]::GetTempPath())
$name = 'AW-clients-' + [guid]::NewGuid().ToString('N')
$work = Join-Path $parent.FullName $name

function Read-ClientPackage([string]$Path) {
    Assert-AnvilPath $Path $false
    $file = Get-Item -LiteralPath $Path
    if ($file.Extension -ne '.zip' -or $file.Length -gt 32MB) { throw "Expected a ZIP up to 32 MiB at $Path" }
    $zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
    try {
        if ($zip.Entries.Count -notin 1..256) { throw "Expected 1 to 256 files in $Path" }
        $command = $null
        $seen = @{}
        $size = 0
        $buffer = [byte[]]::new(65536)
        foreach ($entry in $zip.Entries) {
            $key = $entry.FullName
            # Only simple SDK names, never directories, links, drive names or alternate streams.
            if ($key.Length -gt 200 -or $seen.ContainsKey($key) -or
                $key -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*/(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9]+)?\z' -or
                $key -match '(^|/)(con|prn|aux|nul|com[1-9]|lpt[1-9])([/.]|$)' -or
                ($entry.ExternalAttributes -band 0x400) -or
                (($entry.ExternalAttributes -shr 16) -band 0xf000) -notin @(0,0x8000)) {
                throw "Unsafe or duplicate ZIP entry in $Path"
            }
            $seen[$key] = $true
            $folder = $key.Split('/')[0]
            if (!$command) {
                $command = $folder
                if (Test-Path -LiteralPath (Join-Path $work $command)) { throw "Duplicate or reserved package $command" }
            }
            if ($command -cne $folder) { throw "Multiple package roots in $Path" }
            $size += $entry.Length
            if ($entry.Length -le 0 -or $size -gt 32MB) { throw "Empty file or uncompressed size limit exceeded in $Path" }
            $target = Join-Path $work $key
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            $source = $entry.Open()
            try {
                $out = [IO.File]::Open($target, [IO.FileMode]::CreateNew)
                try {
                    while (($count = $source.Read($buffer,0,$buffer.Length)) -gt 0) {
                        if ($out.Length + $count -gt $entry.Length) { throw "Oversized entry $key" }
                        $out.Write($buffer,0,$count)
                    }
                    if ($out.Length -ne $entry.Length) { throw "Truncated entry $key" }
                } finally { $out.Dispose() }
            } finally { $source.Dispose() }
        }
    } finally { $zip.Dispose() }
    & (Join-Path $PSScriptRoot 'aw.ps1') check $command -Root $work | Out-Null
    $version = Read-AnvilField (Join-Path $work "$command/info.txt") '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'version'
    "$command $version"
}

if (Test-Path -LiteralPath $work) { throw "Unexpected directory $work" }
[void][IO.Directory]::CreateDirectory($work)
try {
    Copy-Item -LiteralPath $scripts -Destination (Join-Path $work 'anvilweave') -Recurse
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'test-clients.lua') -Destination $work
    if ($Probe) {
        Assert-AnvilPath $Probe $false
        Copy-Item -LiteralPath $Probe -Destination (Join-Path $work 'probe.lua')
    }
    $clients = @(foreach ($path in $Package) { Read-ClientPackage $path })
    Push-Location -LiteralPath $work
    try {
        $orders = @('forward')
        if ($clients.Count -gt 1) { $orders += 'reverse' }
        foreach ($order in $orders) {
            if ($order -eq 'reverse') { [array]::Reverse($clients) }
            $manifest = @($order, $DFHackVersion, [string][bool]$Probe) + $clients
            [IO.File]::WriteAllLines((Join-Path $work 'clients.txt'), [string[]]$manifest, [Text.Encoding]::ASCII)
            # Windows PowerShell otherwise throws at the first stderr line and drops the Lua trace.
            try {
                $ErrorActionPreference = 'Continue'
                $log = @(& $exe @runtime 'test-clients.lua' 2>&1)
            } finally { $ErrorActionPreference = 'Stop' }
            if ($LASTEXITCODE -ne 0 -or $log[-1] -cne "PASS $order A-B-A") {
                throw "Client test failed ($order, exit $LASTEXITCODE). $($log -join [Environment]::NewLine)"
            }
            $log
        }
    } finally { Pop-Location }
} finally {
    $dir = Get-Item -LiteralPath $work -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($work) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $work" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
