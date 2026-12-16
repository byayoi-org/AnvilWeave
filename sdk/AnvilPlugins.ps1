# Inspect one local AW native ZIP. No network, elevation, plugin execution or replacement.
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][string]$Package,
    [string]$HackPath,
    [string]$DFHackVersion,
    [string]$Sha256,
    [switch]$Install
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Archive.ps1')
. (Join-Path $PSScriptRoot 'PluginPackage.ps1')

# Read only two explicitly selected entries, never extract paths or run INSTALL.txt.
function Read-AnvilEntry($Entry, [IO.MemoryStream]$OutputStream, [long]$Limit) {
    if ($Entry.Length -lt 1 -or $Entry.Length -gt $Limit) { throw 'Invalid plugin entry size' }
    $source = $Entry.Open()
    try {
        $buffer = [byte[]]::new(65536)
        while (($count = $source.Read($buffer,0,$buffer.Length)) -gt 0) {
            if ($OutputStream.Length + $count -gt $Entry.Length) { throw 'Expanded plugin entry too large' }
            $OutputStream.Write($buffer,0,$count)
        }
        if ($OutputStream.Length -ne $Entry.Length) { throw 'Incomplete plugin entry' }
        $OutputStream.Position = 0
    } finally { $source.Dispose() }
}

function Read-AnvilBundle($Zip, [IO.MemoryStream]$Binary) {
    if ($Zip.Entries.Count -ne 3) { throw 'Expected exactly three AW plugin ZIP entries' }
    $manifest = @($Zip.Entries | Where-Object { $_.FullName -cmatch '\A[^/\\]+/manifest\.json\z' })
    if ($manifest.Count -ne 1) { throw 'Expected one AW plugin manifest' }
    $data = [IO.MemoryStream]::new()
    try {
        Read-AnvilEntry $manifest[0] $data 4096
        $text = [Text.UTF8Encoding]::new($false,$true).GetString($data.ToArray())
    } finally { $data.Dispose() }
    # Only the compact schema-1 document emitted by the SDK is accepted.
    # Rebuilding it rejects duplicate keys, alternate destinations and extra fields.
    $meta = ConvertFrom-Json -InputObject $text
    $expected = New-AnvilPluginMetadata $meta.name $meta.version $meta.dfhack $meta.sha256
    if (![string]::Equals($text,($expected | ConvertTo-Json -Compress),[StringComparison]::Ordinal)) {
        throw 'Unexpected AW manifest schema, platform, filename or destination'
    }
    $folder = "$($meta.name)-$($meta.version)-dfhack-$($meta.dfhack)-win-x64"
    foreach ($relative in @('manifest.json','INSTALL.txt',$meta.file)) {
        if (!$Zip.GetEntry("$folder/$relative")) { throw 'Unexpected plugin ZIP layout' }
    }
    Read-AnvilEntry ($Zip.GetEntry("$folder/$($meta.file)")) $Binary 128MB
    $digest = (Get-FileHash -InputStream $Binary -Algorithm SHA256).Hash
    if ($digest -ne $meta.sha256) { throw 'DLL SHA-256 mismatch' }
    $Binary.Position = 0
    Assert-AnvilPlugin $Binary
    $Binary.Position = 0
    return $meta
}

function Get-AnvilTarget([string]$Directory, [string]$File) {
    $dir = Get-Item -LiteralPath $Directory -Force
    Assert-AnvilPath $dir.FullName $true
    if ($dir.Name -ine 'hack') { throw 'Select the hack directory reported by DFHack' }
    Assert-AnvilPath (Join-Path $dir.FullName 'dfhack.dll') $false
    $plugins = Join-Path $dir.FullName 'plugins'
    Assert-AnvilPath $plugins $true
    return Join-Path $plugins $File
}

function Write-AnvilPlugin([string]$Target, [IO.MemoryStream]$Binary, [string]$Digest) {
    # Never expose a partial DLL, even if the destination appears during confirmation.
    $stage = Join-Path ([IO.Path]::GetDirectoryName($Target)) ('.aw-' + [guid]::NewGuid().ToString('N') + '.tmp')
    $new = [IO.File]::Open($stage,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        try {
            $Binary.CopyTo($new)
            $new.Flush()
            $new.Position = 0
            if ((Get-FileHash -InputStream $new -Algorithm SHA256).Hash -ne $Digest) {
                throw 'Staged DLL SHA-256 mismatch'
            }
        } finally { $new.Dispose() }
        [IO.File]::Move($stage,$Target)
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage }
    }
}

if ($Install -and (!$HackPath -or !$DFHackVersion)) { throw 'Installation needs -HackPath and -DFHackVersion' }
if ($DFHackVersion -and $DFHackVersion -cnotmatch '\A[0-9]+\.[0-9]+-[A-Za-z0-9][A-Za-z0-9._-]*\z') {
    throw 'Expected the exact running DFHack version'
}
if ($PSBoundParameters.ContainsKey('Sha256') -and $Sha256 -notmatch '\A[a-f0-9]{64}\z') {
    throw 'Expected the release ZIP SHA-256'
}
$path = (Resolve-Path -LiteralPath $Package).ProviderPath
Assert-AnvilPath $path $false
$bytes = [IO.MemoryStream]::new()
try {
    $inputFile = [IO.File]::OpenRead($path)
    try {
        $hash = (Get-FileHash -InputStream $inputFile -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($Sha256 -and $Sha256 -ne $hash) { throw 'Release ZIP SHA-256 mismatch' }
        $inputFile.Position = 0
        $zip = [IO.Compression.ZipArchive]::new($inputFile,[IO.Compression.ZipArchiveMode]::Read,$true)
        try { $meta = Read-AnvilBundle $zip $bytes } finally { $zip.Dispose() }
    } finally { $inputFile.Dispose() }
    $result = [pscustomobject][ordered]@{
        Status='INSPECTED'; Name=$meta.name; Version=$meta.version; Platform=$meta.platform
        Requires=$meta.dfhack; HostVersion=$DFHackVersion; Destination=$null
        ZipSHA256=$hash; ReleaseHashCompared=[bool]$Sha256; DllSHA256=$meta.sha256; ExistingSHA256=$null
    }
    if ($HackPath) {
        $target = Get-AnvilTarget $HackPath $meta.file
        $result.Destination = $target
        if (Test-Path -LiteralPath $target) {
            Assert-AnvilPath $target $false
            $result.ExistingSHA256 = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
    if ($DFHackVersion -and $DFHackVersion -cne $meta.dfhack) {
        $result.Status = 'INCOMPATIBLE'
    } elseif ($result.ExistingSHA256) {
        $result.Status = if ($result.ExistingSHA256 -eq $meta.sha256) { 'PRESENT' } else { 'CONFLICT' }
    } elseif ($HackPath -and $DFHackVersion) {
        $result.Status = 'READY'
    }
    if ($Install -and $result.Status -eq 'READY') {
        if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or ![Environment]::Is64BitOperatingSystem) {
            throw 'Installation requires Windows x64'
        }
        Write-Host ($result | Format-List | Out-String -Width 240)
        Write-Host 'Close Dwarf Fortress. Native code runs with your privileges on the next start.'
        if (!$Sha256) { Write-Host 'No publisher ZIP hash supplied. Verify the hash and the source before installing.' }
        $answer = Read-Host "If you trust this release, type $($meta.name) to install. Enter cancels"
        if (![string]::Equals($answer,$meta.name,[StringComparison]::Ordinal)) {
            $result.Status = 'CANCELLED'
        } else {
            if ((Get-AnvilTarget $HackPath $meta.file) -cne $target -or (Test-Path -LiteralPath $target)) {
                throw 'Destination changed during confirmation. No file replaced.'
            }
            Write-AnvilPlugin $target $bytes $meta.sha256
            $result.Status = 'INSTALLED'
            Write-Host "Restart the game and check with: anvilweave plugin $($meta.name) $DFHackVersion"
        }
    }
    $result
} finally { $bytes.Dispose() }
