# Package a single author-selected DFHack plugin. No installation or DLL loading.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Plugin,
    [Parameter(Mandatory)][string]$DFHackVersion,
    [Parameter(Mandatory)][string]$Version,
    [string]$Root = '.'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Archive.ps1')
. (Join-Path $PSScriptRoot 'PluginPackage.ps1')

$source = (Resolve-Path -LiteralPath $Plugin).ProviderPath
Assert-AnvilPath $source $false
$file = [IO.Path]::GetFileName($source)
if ($file -cnotmatch '\A([a-zA-Z0-9_][a-zA-Z0-9_-]*)\.plug\.dll\z') { throw 'Expected <name>.plug.dll' }
$name = $Matches[1]
if ((Get-Item -LiteralPath $source).Length -gt 128MB) { throw 'AW plugin limit is 128 MiB' }
$hash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
$metadata = New-AnvilPluginMetadata $name $Version $DFHackVersion $hash
$dest = (Get-Item -LiteralPath $Root).FullName
Assert-AnvilPath $dest $true
$stage = Join-Path $dest ('.plugin-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $stage) { throw "Unexpected staging path $stage" }
$bundle = "$name-$Version-dfhack-$DFHackVersion-win-x64"
$paths = @($file, 'manifest.json', 'INSTALL.txt')
[void][IO.Directory]::CreateDirectory($stage)
try {
    $copy = Join-Path $stage $file
    [IO.File]::Copy($source,$copy)
    $stream = [IO.File]::OpenRead($copy)
    try { Assert-AnvilPlugin $stream } finally { $stream.Dispose() }
    if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne $hash) { throw 'Plugin changed while packaging' }
    [IO.File]::WriteAllText((Join-Path $stage 'manifest.json'), ($metadata | ConvertTo-Json -Compress))
    $instructions = @"
$name $Version for Windows x64 / DFHack $DFHackVersion
Native code runs with your account privileges. Install only from a trusted source.
Verify the release and compare Get-FileHash .\$file -Algorithm SHA256 with
$hash
Check DFHack's version and run the following DFHack console command to locate hack:
lua print(dfhack.getHackPath())
Close the game. Copy only $file to the plugins subdirectory of that hack directory.
Stop if the file already exists. Check its origin before replacing or removing it.
Restart and check with: plug $name
If installed but unloaded, consult the DFHack log and the author before using: load $name
Enable only if required and supported. For removal close the game and remove this copy.
The author supplies the target version. DFHack checks the plugin name, version and ABI.
"@
    [IO.File]::WriteAllText((Join-Path $stage 'INSTALL.txt'),$instructions)
    Publish-AnvilArchive @{Name=$bundle; Source=$stage; Paths=$paths} (Join-Path $dest "$bundle.zip")
} finally {
    foreach ($path in $paths) {
        $item = Join-Path $stage $path
        if (Test-Path -LiteralPath $item) { Remove-Item -LiteralPath $item -Force }
    }
    [IO.Directory]::Delete($stage)
}
