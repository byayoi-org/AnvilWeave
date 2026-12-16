# The author and player tools share the same schema, names and binary checks.
function New-AnvilPluginMetadata([string]$Name, [string]$Version, [string]$DFHackVersion, [string]$Hash) {
    if ($DFHackVersion -cnotmatch '\A[0-9]+\.[0-9]+-[A-Za-z0-9][A-Za-z0-9._-]*\z') {
        throw 'Expected an exact DFHack version such as 53.17-r1'
    }
    if ($Version -cnotmatch '\A(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}\z') { throw 'Expected plugin version x.y.z' }
    if ($Name -cnotmatch '\A[a-zA-Z0-9_][a-zA-Z0-9_-]*\z' -or
        $Name -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])$') { throw 'Invalid or reserved plugin name' }
    if ($Hash -cnotmatch '\A[a-f0-9]{64}\z') { throw 'Invalid plugin SHA-256' }
    return [ordered]@{schema=1; name=$Name; version=$Version; dfhack=$DFHackVersion
        platform='win-x64'; file="$Name.plug.dll"; destination='hack/plugins'; sha256=$Hash}
}

# File-backed section ranges only. All reads are bounded by the input file.
function Get-AnvilFileOffset($Sections, [long]$Rva, [long]$Size) {
    foreach ($section in $Sections) {
        $delta = $Rva - $section.Rva
        if ($delta -ge 0 -and $delta + $Size -le $section.Size) { return $section.Offset + $delta }
    }
    throw 'Invalid PE export directory or name table'
}

# PE32+ layout: https://learn.microsoft.com/en-us/windows/win32/debug/pe-format
# Check exported names only. DFHack must check their values and initialize the plugin.
function Assert-AnvilPlugin([IO.Stream]$Stream) {
    $reader = [IO.BinaryReader]::new($Stream, [Text.Encoding]::ASCII, $true)
    try {
        $file = $reader.BaseStream
        if ($file.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5a4d) { throw 'Expected a PE DLL' }
        $file.Position = 60
        $pe = [long]$reader.ReadUInt32()
        $file.Position = $pe
        if ($pe + 24 -gt $file.Length -or $reader.ReadUInt32() -ne 0x4550 -or
            $reader.ReadUInt16() -ne 0x8664) { throw 'Expected a Windows x64 PE file' }
        $count = $reader.ReadUInt16()
        $file.Position = $pe + 20
        $size = $reader.ReadUInt16()
        $sectionsAt = $pe + 24 + $size
        if ($count -lt 1 -or $count -gt 96 -or $size -lt 120 -or $sectionsAt + 40*$count -gt $file.Length -or
            !($reader.ReadUInt16() -band 0x2000) -or $reader.ReadUInt16() -ne 0x20b) {
            throw 'Expected a valid Windows x64 DLL'
        }
        $file.Position = $pe + 24 + 108
        if (!$reader.ReadUInt32()) { throw 'No PE data directories' }
        $exports = $reader.ReadUInt32()
        if (!$exports -or $reader.ReadUInt32() -lt 40) { throw 'No PE exports' }
        $sections = for ($i=0; $i -lt $count; $i++) {
            $file.Position = $sectionsAt + 40*$i + 12
            $rva = [long]$reader.ReadUInt32()
            $rawSize = [long]$reader.ReadUInt32()
            $offset = [long]$reader.ReadUInt32()
            if ($offset + $rawSize -gt $file.Length) { throw 'Truncated PE section' }
            @{Rva=$rva; Size=$rawSize; Offset=$offset}
        }
        $file.Position = (Get-AnvilFileOffset $sections $exports 40) + 24
        $names = $reader.ReadUInt32()
        if (!$names -or $names -gt 65536) { throw 'Invalid PE export count' }
        $file.Position += 4
        $table = Get-AnvilFileOffset $sections $reader.ReadUInt32() (4*$names)
        $required = @('plugin_name','plugin_version','plugin_abi_version','plugin_self','plugin_init','plugin_globals')
        for ($i=0; $i -lt $names -and $required.Count; $i++) {
            $file.Position = $table + 4*$i
            $file.Position = Get-AnvilFileOffset $sections $reader.ReadUInt32() 1
            $symbol = [Text.Encoding]::ASCII.GetString($reader.ReadBytes(32))
            $end = $symbol.IndexOf([char]0)
            if ($end -gt 0) { $required = @($required -cne $symbol.Substring(0,$end)) }
        }
        if ($required.Count) { throw "Missing DFHack exports: $($required -join ', ')" }
    } finally { $reader.Dispose() }
}
