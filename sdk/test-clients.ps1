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
    [ValidateSet('fresh','baseline','candidate','restart','downgrade','declarations')][string]$Stage='fresh',
    [hashtable]$SiteTransfer,
    [hashtable]$Observations,
    [hashtable]$CandidateTransfer,
    [hashtable]$DeclarationEvidence,
    [switch]$Trusted
)
$ErrorActionPreference = 'Stop'
if (!$Trusted) { throw 'Review the core, packages, probe and runtime first. Pass -Trusted to execute Lua. This is not a sandbox.' }
. (Join-Path $PSScriptRoot 'Archive.ps1')
$Stage = $Stage.ToLowerInvariant()
$collect=$Stage -eq 'declarations'
if ($collect -and ($null -eq $DeclarationEvidence -or $Probe -or $null -ne $SiteTransfer)) {
    throw 'Declaration checks need an evidence table and no probe or saved sites.'
}
if (!$collect -and $Stage -ne 'fresh' -and (!$Probe -or $null -eq $SiteTransfer)) {
    throw 'Use test-portability.ps1 -CarrySaves with a probe for cross-process replay.'
}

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

function Read-ClientPackage([string]$Path, [hashtable]$Owners) {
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
    # Only use declarations after check has matched every alias to its wrapper.
    # Reject ambiguous commands across the whole set before starting Lua.
    $aliases = @()
    $declaration = Join-Path $work "$command/aw-aliases.txt"
    if (Test-Path -LiteralPath $declaration -PathType Leaf) {
        $aliases = [IO.File]::ReadAllLines($declaration)
    }
    foreach ($name in @($command) + $aliases) {
        if ($Owners.ContainsKey($name)) {
            $failure=[InvalidOperationException]::new("Command collision '$name' between packages '$($Owners[$name])' and '$command'.")
            $failure.Data['awCommandCollision']=[ordered]@{command=$name; packages=@($Owners[$name],$command)}
            throw $failure
        }
        $Owners[$name] = $command
    }
    (@($command,$version) + $aliases) -join ' '
}

$root=$work
if (Test-Path -LiteralPath $root) { throw "Unexpected directory $root" }
[void][IO.Directory]::CreateDirectory($root)
try {
    $orders = @('forward')
    if ($Package.Count -gt 1) { $orders += 'reverse' }
    # Relaunch from clean files as well as a fresh Lua state. Only the
    # selected order's explicit site transfer may cross process boundaries.
    foreach ($order in $orders) {
        $work = Join-Path $root $order
        [void][IO.Directory]::CreateDirectory($work)
        Copy-Item -LiteralPath $scripts -Destination (Join-Path $work 'anvilweave') -Recurse
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'test-clients.lua') -Destination $work
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'client-state.lua') -Destination $work
        if ($Probe) {
            Assert-AnvilPath $Probe $false
            Copy-Item -LiteralPath $Probe -Destination (Join-Path $work 'probe.lua')
        }
        $owners = @{}
        $clients = @(foreach ($path in $Package) { Read-ClientPackage $path $owners })
        if ($null -ne $DeclarationEvidence) {
            . (Join-Path $PSScriptRoot 'HostReview.ps1')
            $reviews=@{}
            foreach ($client in $clients) {
                $key=$client.Split(' ')[0]
                $review=Get-AnvilHostReview (Join-Path $work $key)
                # Only wrappers already matched against our template may explain the resolver access.
                $aliases=@($client.Split(' ') | Select-Object -Skip 2)
                $wrappers=@($aliases | ForEach-Object { "scripts_modinstalled/$_.lua" })
                $access=@($review.Findings | Where-Object Kind -ne 'Release')
                $other=@($access | Where-Object {
                    $_.Path -cnotin $wrappers -or $_.Kind -cne 'DFHack' -or $_.Symbol -cne 'dfhack.findScript'
                })
                $reviews[$key]=@{
                    kinds=@($review.Findings | ForEach-Object Kind | Sort-Object -Unique)
                    aliases=$aliases
                    guardOnly=($aliases.Count -gt 0 -and $access.Count -eq $aliases.Count -and !$other.Count)
                }
            }
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'update-evidence.lua') -Destination $work
        }
        Push-Location -LiteralPath $work
        try {
            if ($order -eq 'reverse') { [array]::Reverse($clients) }
            $statePath = Join-Path $work "sites-$order.bin"
            $done = Join-Path $work "done-$order.txt"
            if ($Stage -in 'candidate','restart','downgrade') {
                $bytes = $SiteTransfer[$order]
                if ($bytes -isnot [byte[]] -or !$bytes.Length -or $bytes.Length -gt 4MB) {
                    throw "Missing or invalid state for $order"
                }
                [IO.File]::WriteAllBytes($statePath,$bytes)
            }
            $manifest = @($order, $DFHackVersion, [string][bool]$Probe, $Stage, [string]($null -ne $CandidateTransfer),
                [string]($null -ne $DeclarationEvidence)) + $clients
            [IO.File]::WriteAllLines((Join-Path $work 'clients.txt'), [string[]]$manifest, [Text.Encoding]::ASCII)
            # Windows PowerShell otherwise throws at the first stderr line and drops the Lua trace.
            try {
                $ErrorActionPreference = 'Continue'
                $log = @(& $exe @runtime 'test-clients.lua' 2>&1)
            } finally { $ErrorActionPreference = 'Stop' }
            $updatePath=Join-Path $work "update-$order.txt"
            if ($null -ne $DeclarationEvidence -and (Test-Path -LiteralPath $updatePath -PathType Leaf)) {
                Assert-AnvilPath $updatePath $false
                if ((Get-Item -LiteralPath $updatePath).Length -gt 128KB) { throw 'Oversized declaration evidence' }
                $lines=[IO.File]::ReadAllLines($updatePath)
                $header=$lines[0].Split('|')
                if ($lines.Count -ne $clients.Count+1 -or $header.Count -ne 5 -or $header[1] -cne $DFHackVersion -or
                    $header[2] -cne $Stage -or $header[3] -cne $order -or $header[4] -cnotin 'supported','unknown' -or
                    $log[0] -cne "AW $($header[0]) | simulated DFHack $DFHackVersion | $order") { throw 'Invalid declaration header' }
                $width=if ($collect) { 11 } else { 9 }
                $declared=@(for ($i=0; $i -lt $clients.Count; $i++) {
                    $clientName,$release=$clients[$i].Split(' ')[0,1]
                    $fields=$lines[$i+1].Split('|')
                    if ($fields.Count -ne $width -or $fields[0] -cne $clientName.Replace('-','_') -or $fields[1] -cne $release) {
                        throw 'Incomplete declaration evidence'
                    }
                    $record=[ordered]@{id=$fields[0];version=$fields[1];status=$fields[2];profile=$fields[3]
                        codes=@($fields[4].Split(','));df=$fields[5];dfhack=$fields[6];target=$fields[7]
                        contract=$fields[8];review=$reviews[$clientName].kinds}
                    if ($collect) {
                        if ($fields[9] -cnotin 'ready','blocked') { throw 'Invalid registration state' }
                        $record.registration=$fields[9]
                        $record.links=@(foreach ($link in $fields[10].Split(';')) {
                            if ($link -eq '-') { continue }
                            $parts=$link.Split(':')
                            if ($parts.Count -ne 5 -or $parts[0] -cnotin 'requires','optional' -or
                                $parts[3] -cnotin 'ready','version','blocked','missing','absent') {
                                throw 'Invalid dependency link'
                            }
                            [ordered]@{kind=$parts[0];target=$parts[1];range=$parts[2];state=$parts[3];found=$parts[4]}
                        })
                    }
                    if ($reviews[$clientName].aliases.Count) {
                        $record.aliases=$reviews[$clientName].aliases
                        $record.aliasGuardOnly=$reviews[$clientName].guardOnly
                    }
                    $record
                })
                $DeclarationEvidence[$order]=[ordered]@{core=$header[0];policy=$header[4];mods=$declared}
            }
            if ($collect) {
                if ($LASTEXITCODE -ne 0 -or $log[-1] -cne "PASS $order declarations" -or !$DeclarationEvidence.ContainsKey($order)) {
                    throw "Incomplete declaration scan ($order)"
                }
                continue
            }
            if ($LASTEXITCODE -ne 0 -or $log[-1] -cne "PASS $order A-B-A" -or !(Test-Path -LiteralPath $done -PathType Leaf)) {
                throw "Client test failed ($order, exit $LASTEXITCODE). $($log -join [Environment]::NewLine)"
            }
            Assert-AnvilPath $done $false
            $rows = [IO.File]::ReadAllLines($done)
            if ($rows.Count -ne $clients.Count+1 -or $rows[0] -cnotmatch '^(\S+) (\S+) (\S+) (\S+)$' -or
                $Matches[2] -cne $DFHackVersion -or $Matches[3] -cne $Stage -or $Matches[4] -cne $order -or
                $log[0] -cne "AW $($Matches[1]) | simulated DFHack $DFHackVersion | $order") {
                throw "Missing completion record for $order"
            }
            $coreVersion = $Matches[1]
            $observed = @(for ($i=0; $i -lt $clients.Count; $i++) {
                $id = $clients[$i].Split(' ')[0].Replace('-','_')
                if ($rows[$i+1] -cnotmatch '^(\S+) (true 3 3|false 0 0)$' -or $Matches[1] -cne $id) {
                    throw "Incomplete lifecycle observations for $id"
                }
                $fields = $Matches[2].Split(' ')
                [ordered]@{order=$order; id=$id; managed=$fields[0] -ceq 'true'; loads=[int]$fields[1]; unloads=[int]$fields[2]}
            })
            if ($Stage -eq 'baseline' -or ($Stage -eq 'candidate' -and $null -ne $CandidateTransfer)) {
                $outputPath = Join-Path $work "saved-$order.bin"
                Assert-AnvilPath $outputPath $false
                $size = (Get-Item -LiteralPath $outputPath).Length
                if (!$size -or $size -gt 4MB) { throw 'Invalid site transfer size' }
                $saved = [IO.File]::ReadAllBytes($outputPath)
                if ($Stage -eq 'baseline') { $SiteTransfer[$order] = $saved }
                else { $CandidateTransfer[$order] = $saved }
            }
            if ($null -ne $Observations) {
                $Observations[$order] = @{core=$coreVersion; lifecycle=$observed}
            }
            $log
        } finally { Pop-Location }
    }
} finally {
    $dir = Get-Item -LiteralPath $root -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($root) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $root" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
