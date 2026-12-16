# Shared by the core build and the standalone SDK.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Assert-AnvilPath([string]$Path, [bool]$Directory) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -ne $Directory -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected file type or link at $Path"
    }
}

function Read-AnvilField([string]$Path, [string]$Pattern, [string]$Name) {
    $text = [IO.File]::ReadAllText($Path)
    $found = [regex]::Matches($text, $Pattern, [Text.RegularExpressions.RegexOptions]::Multiline)
    if ($found.Count -ne 1) { throw "Expected one $Name in $Path" }
    return $found[0].Groups[1].Value
}

# Walk one directory at a time. Do not follow directory junctions or include
# local tests, editor backups, Steam upload metadata, or unreviewed modules.
function Get-AnvilSourcePaths([string]$Directory, [string]$Prefix) {
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link in package source $item" }
        if ($item.PSIsContainer) {
            Get-AnvilSourcePaths $item.FullName ($Prefix + $item.Name + '/')
        } else {
            if ($item.Length -eq 0) { throw "Empty file $item" }
            $Prefix + $item.Name
        }
    }
}

function New-AnvilArchive($Package, [string]$Path) {
    $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($relative in $Package.Paths) {
            $entry = $zip.CreateEntry($Package.Name + '/' + $relative, [IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
            $stream = $entry.Open()
            try {
                $bytes = [IO.File]::ReadAllBytes((Join-Path $Package.Source $relative))
                $stream.Write($bytes, 0, $bytes.Length)
            } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
}

function Assert-AnvilArchive($Package, [string]$Path) {
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        if ($zip.Entries.Count -ne $Package.Paths.Count) { throw "Wrong file count in $Path" }
        foreach ($relative in $Package.Paths) {
            $name = $Package.Name + '/' + $relative
            $entry = $zip.GetEntry($name)
            if (!$entry) { throw "Missing $name in $Path" }
            $source = Get-Item -LiteralPath (Join-Path $Package.Source $relative)
            if ($entry.Length -ne $source.Length) { throw "Length mismatch for $name" }
            $stream = $entry.Open()
            try { $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
            finally { $stream.Dispose() }
            if ($hash -ne (Get-FileHash -LiteralPath $source.FullName -Algorithm SHA256).Hash) {
                throw "SHA-256 mismatch for $name"
            }
        }
    } finally { $zip.Dispose() }
}

# Verify the staged archive before publishing it. Never replace a different build.
function Publish-AnvilArchive($Package, [string]$Path) {
    $stage = Join-Path (Split-Path -Parent $Path) ([guid]::NewGuid().ToString('N') + '.tmp')
    try {
        New-AnvilArchive $Package $stage
        Assert-AnvilArchive $Package $stage
        $hash = (Get-FileHash -LiteralPath $stage -Algorithm SHA256).Hash
        if (Test-Path -LiteralPath $Path) {
            Assert-AnvilPath $Path $false
            if ($hash -ne (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash) {
                throw "Different archive already exists at $Path. Increase the version or move the previous ZIP."
            }
        } else {
            [IO.File]::Move($stage, $Path)
        }
        Write-Output "$($hash.ToLowerInvariant())  $Path"
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage }
    }
}
