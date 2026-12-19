# Run ./aw.ps1 new river_cellar stock from the SDK directory.
[CmdletBinding()]
param(
    [Parameter(Position=0)][ValidateSet('new','alias','check','pack','editor','templates','audit','help')][string]$Action='help',
    [Parameter(Position=1)][string]$Id,
    [Parameter(Position=2)][string]$Template='stock',
    [switch]$NoEditor,
    [string[]]$Aliases,
    [ValidatePattern('\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z')][string]$Version='0.1.0',
    [ValidateRange(1,2147483647)][int]$Build=1000,
    [string]$Root = (Get-Location).ProviderPath
)
$ErrorActionPreference = 'Stop'
if ($PSBoundParameters.ContainsKey('Aliases') -and
    ($Action -notin 'new','alias' -or !$Aliases.Count)) { throw 'Use -Aliases with new or alias and specify at least one command.' }
if ($Action -eq 'alias' -and !$Aliases.Count) { throw 'Specify -Aliases, e.g. -Aliases rc,cellar-quick.' }
if ($Action -eq 'help') {
    Write-Output @'
AnvilWeave starter projects
  ./aw.ps1 templates
  ./aw.ps1 new river_cellar [template] [-Version 0.1.0] [-Build 1000] [-NoEditor] [-Aliases rc,cellar-quick]
  ./aw.ps1 alias river_cellar -Aliases rc    # existing main module exports command(...)
  ./aw.ps1 editor river_cellar
  ./aw.ps1 check river_cellar
  ./aw.ps1 audit ./river-cellar    # read-only, also accepts non-SDK folders
  ./aw.ps1 pack river_cellar
Use -Root <existing directory> to select the parent of the project and ZIP.
'@
    return
}
. (Join-Path $PSScriptRoot 'Archive.ps1')
$starters = [ordered]@{
    stock      = @{Minimum='1.2.0'; Usage='[status]'; Sample='river_cellar'}
    census     = @{Minimum='1.2.0'; Usage='[status | start | stop]'; Sample='town_roster'}
    production = @{Minimum='1.2.0'; Usage='[status | start | stop]'; Sample='hill_forge'}
    notices    = @{Minimum='1.18.0'; Usage='[status | send]'; Sample='hall_news'}
    panel      = @{Minimum='1.19.0'; Usage='[status | open | off]'; Sample='cellar_panel'}
    debug      = @{Minimum='1.20.0'; Usage='[status | start | stop]'; Sample='roster_watch'}
    compat     = @{Minimum='1.28.0'; Usage='[status]'; Sample='map_reader'}
    portable   = @{Minimum='1.30.0'; Usage='[status]'; Sample='fortress_pulse'}
    lifecycle  = @{Minimum='1.29.0'; Usage='[status]'; Sample='pause_counter'}
}
if ($Action -ne 'new') {
    foreach ($option in @('Template','NoEditor','Version','Build')) {
        if ($PSBoundParameters.ContainsKey($option)) { throw "Only new takes $option." }
    }
}
if ($Action -eq 'audit') {
    if (!$Id) { throw 'Specify a mod or scripts directory to review.' }
    . (Join-Path $PSScriptRoot 'HostReview.ps1')
    $target = if ([IO.Path]::IsPathRooted($Id)) { $Id } else { Join-Path $Root $Id }
    Get-AnvilHostReview $target
    return
}
if ($Action -eq 'templates') {
    foreach ($key in $starters.Keys) {
        $row = $starters[$key]
        [pscustomobject]@{Template=$key; Minimum=$row.Minimum; Sample=$row.Sample; Usage=$row.Usage}
    }
    return
}
if (!$starters.Contains($Template)) { throw 'Unknown template. Run ./aw.ps1 templates for the full list.' }
if ($Id -cnotmatch '\A[a-z][a-z0-9]*(?:[-_][a-z0-9]+)*\z' -or
    $Id -match '^(anvilweave([-_]demo([-_]fr)?)?|aux|con|prn|nul|com[1-9]|lpt[1-9])$') {
    throw "Choose a unique lowercase ID such as river_cellar. Use letters, digits and single separators (- or _). Core, demo and device names are reserved."
}
$parent = Get-Item -LiteralPath $Root -Force
if ($parent -isnot [IO.DirectoryInfo]) { throw 'Root must be an existing directory.' }
$command = $Id.Replace('_','-')
$Id = $command.Replace('-','_')
$folder = Join-Path $parent.FullName $command
$entry = "scripts_modinstalled/$command.lua"
$editorFiles = @('.anvilweave/api.lua','.luarc.json')

function Add-AnvilEditorFiles([string]$Destination) {
    Assert-AnvilPath (Join-Path $PSScriptRoot 'editor') $true
    $types = Join-Path $Destination '.anvilweave'
    if (!(Test-Path -LiteralPath $types)) { [void][IO.Directory]::CreateDirectory($types) }
    Assert-AnvilPath $types $true
    foreach ($relative in $editorFiles) {
        $source = Join-Path $PSScriptRoot ('editor/' + [IO.Path]::GetFileName($relative))
        $target = Join-Path $Destination $relative
        Assert-AnvilPath $source $false
        if (Test-Path -LiteralPath $target) {
            Assert-AnvilPath $target $false
            if ((Get-FileHash -LiteralPath $source).Hash -ne (Get-FileHash -LiteralPath $target).Hash) {
                Write-Warning "Kept existing $target. Compare it with $source."
            }
        } else {
            [IO.File]::Copy($source,$target,$false)
        }
    }
}

function Read-StarterFile([string]$Name) {
    $path = Join-Path $PSScriptRoot "templates/$Name"
    Assert-AnvilPath $path $false
    return [IO.File]::ReadAllText($path).Replace("`r`n","`n").TrimEnd()
}

# Treat names as commands only. Never interpret an alias as a path or a registration.
$aliasFile = 'aw-aliases.txt'
function Get-AliasFiles([string[]]$Names) {
    if ($Names.Count -notin 1..16) { throw 'Expected 1 to 16 command aliases.' }
    $files = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
    $wrapper = (Read-StarterFile 'alias.lua.in').Replace('@@COMMAND@@',$command)
    foreach ($name in $Names) {
        if ($name.Length -gt 64 -or $name -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z' -or
            $name -match '^(anvilweave(-demo(-fr)?)?|aux|con|prn|nul|com[1-9]|lpt[1-9])$' -or $name -eq $command) {
            throw "Invalid or reserved command alias '$name'. Use a short lowercase command distinct from '$command'."
        }
        $relative = "scripts_modinstalled/$name.lua"
        if ($files.Contains($relative)) { throw "Duplicate command alias '$name'." }
        $files[$relative] = $wrapper
    }
    $files[$aliasFile] = $Names -join "`n"
    return $files
}

function Assert-AliasMain([string]$Source) {
    . (Join-Path $PSScriptRoot 'HostReview.ps1')
    # Ignore examples in strings and comments. The client runner separately
    # verifies that the exported function is present in module mode.
    $Source = (Get-AnvilLuaLexer -LiteralsOnly).Replace($Source,' ')
    if ([regex]::Matches($Source,'(?m)^[ \t]*function[ \t]+command[ \t]*\(').Count -ne 1 -or
        $Source -cnotmatch '(?m)^\s*aw\.register\(ID,\s*\{' -or
        [regex]::Matches($Source,'\baw\s*\.\s*register\s*\(').Count -ne 1) {
        throw 'Aliases require one aw.register call and one exported function command(...) in the main script.'
    }
}

function Test-AliasFiles([string[]]$Paths) {
    if ([array]::IndexOf($Paths,$aliasFile) -lt 0) { return @{} }
    $manifest = Join-Path $folder $aliasFile
    if ((Get-Item -LiteralPath $manifest).Length -gt 1056) { throw 'Alias manifest too large.' }
    $lines = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($manifest))
    $names = ($lines -creplace '\r?\n\z','') -csplit '\r?\n'
    $expected = Get-AliasFiles $names
    foreach ($relative in $expected.Keys) {
        if ($relative -ceq $aliasFile) { continue }
        if ([array]::IndexOf($Paths,$relative) -lt 0) { throw "Missing declared alias $relative." }
        $path = Join-Path $folder $relative
        if ((Get-Item -LiteralPath $path).Length -gt 8KB -or
            ![string]::Equals([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($path)).Replace("`r`n","`n"),
                ($expected[$relative]+"`n"),[StringComparison]::Ordinal)) {
            throw "Modified alias $relative. Use the generated forwarding script without additional code."
        }
    }
    return $expected
}

function Add-StarterAliases {
    if (Test-Path -LiteralPath (Join-Path $folder $aliasFile)) { throw 'This project already has an alias manifest.' }
    Assert-AliasMain ([IO.File]::ReadAllText((Join-Path $folder $entry)))
    $extra = Get-AliasFiles $Aliases
    # Create only new files, with the declaration last. Never overwrite an existing script.
    $created = [Collections.Generic.List[string]]::new()
    try {
        foreach ($relative in $extra.Keys) {
            $path = Join-Path $folder $relative
            $stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
            try {
                $created.Add($path)
                $bytes = [Text.Encoding]::ASCII.GetBytes($extra[$relative]+"`n")
                $stream.Write($bytes,0,$bytes.Length)
            } finally { $stream.Dispose() }
        }
        Get-StarterPackage | Out-Null
    } catch {
        foreach ($file in $created) { [IO.File]::Delete($file) }
        throw
    }
    Write-Output "Added aliases for $command ($($Aliases -join ', '))."
}

function New-StarterProject {
    if (Test-Path -LiteralPath $folder) { throw "Project already exists: $folder" }
    $kind = $Template.ToLowerInvariant()
    $guide = (Read-StarterFile "$kind.md") -split "`n`n", 2
    $row = $starters[$kind]
    $usage = $row.Usage
    $spec = if ($kind -eq 'notices') { (Read-StarterFile 'translations.lua.in') + "`n" }
            elseif ($kind -in 'compat','lifecycle','portable') { (Read-StarterFile "$kind.lua.in") + "`n" }
            else { '' }
    $body = Read-StarterFile "$kind.lua"
    $dispatch = (Read-StarterFile 'command.lua.in').Replace('@@BODY@@',$body)
    if ($Aliases.Count) {
        $indented = ($dispatch -split "`n" | ForEach-Object { if ($_) { "    $_" } else { '' } }) -join "`n"
        $dispatch = "function command(...)`n$indented`nend`nif dfhack_flags.module then return end`nreturn command(...)"
    } else {
        $dispatch = "if dfhack_flags.module then return end`n`n$dispatch"
    }
    $values = [ordered]@{
        DISPATCH=$dispatch
        DESCRIPTION=$guide[0]
        GUIDE=$guide[1]
        SPEC=$spec
        MIN=$row.Minimum
        VERSION=$Version
        BUILD=[string]$Build
        USAGE=$usage
        COMMAND=$command
        ID=$Id
    }
    $files = [ordered]@{
        'info.txt'=Read-StarterFile 'info.txt.in'
        'README.md'=Read-StarterFile 'README.md.in'
        $entry=Read-StarterFile 'main.lua.in'
    }
    if ($Aliases.Count) {
        $extra = Get-AliasFiles $Aliases
        foreach ($relative in $extra.Keys) { $files[$relative] = $extra[$relative] }
        $files['README.md'] += "`n`nAliases / 命令别名  " + ($Aliases -join ', ')
    }
    $stage = Join-Path $parent.FullName ('.aw-' + [guid]::NewGuid().ToString('N'))
    foreach ($path in @($folder, $stage)) {
        $dir = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($path))
        if ($dir.TrimEnd('\','/') -cne $parent.FullName.TrimEnd('\','/')) {
            throw "Expected a direct child of $($parent.FullName)"
        }
    }
    if (Test-Path -LiteralPath $stage) { throw "Staging path already exists: $stage" }
    try {
        [void][IO.Directory]::CreateDirectory((Join-Path $stage 'scripts_modinstalled'))
        foreach ($relative in $files.Keys) {
            $text = $files[$relative]
            foreach ($key in $values.Keys) { $text = $text.Replace("@@$key@@", $values[$key]) }
            if ($text -match '@@[A-Z]+@@') { throw "Unresolved placeholder in $relative" }
            [IO.File]::WriteAllText((Join-Path $stage $relative), $text + "`n", [Text.UTF8Encoding]::new($false))
        }
        [IO.File]::Copy((Join-Path $PSScriptRoot 'LICENSE'), (Join-Path $stage 'LICENSE'))
        if (!$NoEditor) { Add-AnvilEditorFiles $stage }
        # Windows can briefly lock a newly written file during a directory rename.
        # Retry only the atomic rename, never merge into an existing project.
        for ($attempt=1; ; $attempt++) {
            try {
                [IO.Directory]::Move($stage, $folder)
                break
            } catch [UnauthorizedAccessException], [IO.IOException] {
                if ($attempt -ge 5 -or (Test-Path -LiteralPath $folder)) { throw }
                Start-Sleep -Milliseconds (50 * $attempt)
            }
        }
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
    Write-Output "Created $folder ($kind). Edit $entry."
    Write-Output "DFHack: anvilweave doctor, then load a fortress and run $command $usage"
}

function Assert-StarterImage([string]$Relative) {
    $path = Join-Path $folder $Relative
    if ($Relative.Substring('scripts_modinstalled/'.Length).Length -gt 240 -or
        $Relative -match '/(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(/|\.)') {
        throw "Invalid PNG path '$Relative'"
    }
    if ((Get-Item -LiteralPath $path).Length -gt 512KB) { throw "PNG exceeds 512 KiB: $Relative" }
    # Only preflight the header. AW validates the full stream at registration.
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -lt 57 -or
        [BitConverter]::ToString($bytes,0,16) -cne '89-50-4E-47-0D-0A-1A-0A-00-00-00-0D-49-48-44-52') {
        throw "Invalid PNG header: $Relative"
    }
    foreach ($offset in 16,20) {
        $edge = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,$offset))
        if ($edge -lt 1 -or $edge -gt 1024) { throw "PNG dimensions outside 1..1024: $Relative" }
    }
}

function Assert-StarterSound([string]$Relative) {
    $path=Join-Path $folder $Relative
    if ($Relative.Substring('scripts_modinstalled/'.Length).Length -gt 240 -or
        $Relative -match '/(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(/|\.)') { throw "Invalid WAV path '$Relative'" }
    if ((Get-Item -LiteralPath $path).Length -gt 1MB) { throw "WAV exceeds 1 MiB: $Relative" }
    $b=[IO.File]::ReadAllBytes($path)
    $ascii=[Text.Encoding]::ASCII
    $bad="Invalid PCM WAV: $Relative"
    if ($b.Length -lt 44 -or $ascii.GetString($b,0,4) -cne 'RIFF' -or
        $ascii.GetString($b,8,4) -cne 'WAVE' -or [BitConverter]::ToUInt32($b,4) -ne ($b.Length-8)) { throw $bad }
    $at=12
    $rate=0
    $data=$false
    while ($at -lt $b.Length) {
        if ($at+8 -gt $b.Length) { throw $bad }
        $tag=$ascii.GetString($b,$at,4)
        $n=[long][BitConverter]::ToUInt32($b,$at+4)
        $start=$at+8
        $at=$start+$n+($n%2)
        if ($at -gt $b.Length) { throw $bad }
        if ($tag -ceq 'fmt ') {
            if ($rate -or $n -lt 16) { throw $bad }
            $channels=[BitConverter]::ToUInt16($b,$start+2)
            $rate=[BitConverter]::ToUInt32($b,$start+4)
            if ([BitConverter]::ToUInt16($b,$start) -ne 1 -or $channels -notin 1,2 -or
                $rate -lt 8000 -or $rate -gt 48000 -or [BitConverter]::ToUInt16($b,$start+14) -ne 16 -or
                [BitConverter]::ToUInt16($b,$start+12) -ne 2*$channels -or
                [BitConverter]::ToUInt32($b,$start+8) -ne 2*$channels*$rate) { throw $bad }
        } elseif ($tag -ceq 'data') {
            if (!$rate -or $data -or !$n -or $n%(2*$channels) -or $n -gt 10*$rate*$channels) { throw $bad }
            $data=$true
        }
    }
    if (!$data) { throw $bad }
}

function Get-StarterPackage {
    Assert-AnvilPath $folder $true
    # Traverse and validate the whole tree before excluding the two local editor files.
    [string[]]$paths = @(Get-AnvilSourcePaths $folder '' | Where-Object { $_ -cnotin $editorFiles })
    [Array]::Sort($paths, [StringComparer]::Ordinal)
    $required = @('info.txt','README.md','LICENSE',$entry)
    foreach ($file in $required) {
        if ($file -cnotin $paths) { throw "Missing $file in $folder" }
    }
    $aliasFiles = Test-AliasFiles $paths
    foreach ($file in $paths) {
        if ($aliasFiles.Contains($file) -or $file -cin $required -or $file -ceq 'preview.png') { continue }
        if ($file -cmatch '^scripts_modinstalled/art/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\.png$') {
            Assert-StarterImage $file
            continue
        }
        if ($file -cmatch '^scripts_modinstalled/sounds/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\.wav$') {
            Assert-StarterSound $file
            continue
        }
        if ($file -match '\.plug\.dll$') {
            throw "Keep '$file' outside the mod. Use Pack-AnvilPlugin.ps1 for a separate native ZIP."
        }
        if ($file -cnotmatch "^scripts_modinstalled/internal/$command/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\.lua$") {
            throw "Unexpected file '$file'. Keep local files outside the project. See the SDK README for supported paths."
        }
    }
    $info = Join-Path $folder 'info.txt'
    $script = Join-Path $folder $entry
    $modId = Read-AnvilField $info '^\[ID:([^\]]+)\]\s*$' 'ID'
    $version = Read-AnvilField $info '^\[DISPLAYED_VERSION:([^\]]+)\]\s*$' 'displayed version'
    $build = Read-AnvilField $info '^\[NUMERIC_VERSION:([^\]]+)\]\s*$' 'numeric version'
    $declared = Read-AnvilField $script "^\s*local\s+ID\s*=\s*'([^']+)'\s*$" 'Lua ID (use a separate local ID line)'
    $luaVersion = Read-AnvilField $script "^\s*version\s*=\s*'([^']+)'\s*,\s*$" 'Lua version (use a separate version line ending with a comma)'
    if ($Id -cne $modId -or $Id -cne $declared) { throw "Expected ID $Id in info.txt and $entry" }
    if ($version -cne $luaVersion -or $version -notmatch '^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$' -or
        $build -notmatch '^[1-9][0-9]*$') {
        throw "Check version numbers in info.txt and $entry. Both versions must match (e.g. 0.1.0)."
    }
    $source = [IO.File]::ReadAllText($script)
    if ($source -cnotmatch '(?m)^--@ module=true\s*$' -or
        $source -cnotmatch '(?m)^\s*aw\.register\(ID,\s*\{' -or
        $source -cnotmatch "(?m)^\s*requires\s*=\s*\{\s*anvilweave\s*=\s*'\^1\.([2-9]|[1-9][0-9]+)\.(0|[1-9][0-9]*)'\s*[,}]") {
        throw "Expected --@ module=true, aw.register(ID, { and a separate requires dependency line starting with anvilweave (e.g. ^1.30.0) in $entry. See the SDK examples."
    }
    if ($aliasFiles.Count) { Assert-AliasMain $source }
    return @{ Name=$command; Source=$folder; Paths=$paths; Version=$version }
}

if ($Action -eq 'new') {
    New-StarterProject
} else {
    $package = Get-StarterPackage
    Write-Output "Checked $Id $($package.Version) ($($package.Paths.Count) files)."
    if ($Action -eq 'alias') { Add-StarterAliases }
    if ($Action -eq 'editor') {
        Add-AnvilEditorFiles $folder
        Write-Output "Open $folder as the workspace folder in a LuaLS editor."
    }
    if ($Action -eq 'pack') {
        Publish-AnvilArchive $package (Join-Path $parent.FullName "$command-$($package.Version).zip")
    }
}
