# Test the extracted player ZIP against a disposable, unconnected game folder.
param([string]$Work,[string]$Bundle,[string]$DFHackVersion)
$ErrorActionPreference = 'Stop'
$player = Join-Path $Work 'anvilweave-plugins/AnvilPlugins.ps1'
$archive = Join-Path $Work "$Bundle.zip"
$root = Join-Path $Work 'sandbox/hack'
$plugins = Join-Path $root 'plugins'
if (Test-Path -LiteralPath $root) { throw 'Test target already exists' }
[void][IO.Directory]::CreateDirectory($plugins)
[IO.File]::WriteAllText((Join-Path $root 'dfhack.dll'),'QA marker only')
$dll = Join-Path $plugins 'eventful.plug.dll'
$hash = (Get-FileHash -LiteralPath $archive).Hash
$params = @{Package=$archive; HackPath=$root; DFHackVersion=$DFHackVersion; Sha256=$hash}
$confirmation = @{count=0; answer=''}
# Shadow the interactive prompt in this test scope only.
function Read-Host([string]$Prompt) {
    if ($Prompt -notmatch 'eventful') { throw 'No plugin name in confirmation' }
    $confirmation.count++
    if ($confirmation.answer -eq 'race') {
        [IO.File]::WriteAllText($dll,'existing copy')
        return 'eventful'
    }
    return $confirmation.answer
}
function Assert-PluginStatus([string]$Expected, $Report) {
    if ($Report.Status -cne $Expected) { throw "Expected $Expected, got $($Report.Status)" }
}
Assert-PluginStatus 'INSPECTED' (& $player $archive)
$preview = & $player @params
Assert-PluginStatus 'READY' $preview
if (!$preview.ReleaseHashCompared -or $preview.ZipSHA256 -ne $hash -or $preview.Name -cne 'eventful') {
    throw 'Bad preview'
}
Assert-StarterRejected 'needs -HackPath' { & $player $archive -Install }
Assert-StarterRejected 'ZIP SHA-256 mismatch' { & $player $archive -Sha256 ('0' * 64) }
$params.DFHackVersion = if ($DFHackVersion -eq '53.17-r1') { '53.17-r2' } else { '53.17-r1' }
Assert-PluginStatus 'INCOMPATIBLE' (& $player @params -Install)
$params.DFHackVersion = $DFHackVersion
if ($confirmation.count -or (Test-Path -LiteralPath $dll)) { throw 'Preview prompted or created a DLL' }

# Corrupt copies of a valid fixture without modifying the original archive.
foreach ($case in @('path','manifest','dll','duplicate','duplicate_key','invalid_pe')) {
    $bad = Join-Path $Work "$case.zip"
    # Build the fixture in one open stream. Reopening a freshly copied ZIP
    # for exclusive access can race a Windows background file reader.
    $output = [IO.File]::Open($bad,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $zip = $null
    try {
        $bytes = [IO.File]::ReadAllBytes($archive)
        $output.Write($bytes,0,$bytes.Length)
        $output.Position = 0
        $zip = [IO.Compression.ZipArchive]::new($output,[IO.Compression.ZipArchiveMode]::Update,$true)
        $manifest = $zip.GetEntry("$Bundle/manifest.json")
        $plugin = $zip.GetEntry("$Bundle/eventful.plug.dll")
        if ($case -eq 'path') {
            $plugin.Delete()
            [void]$zip.CreateEntry('../eventful.plug.dll')
            $reason = 'ZIP layout'
        } elseif ($case -eq 'duplicate') {
            [void]$zip.CreateEntry("$Bundle/manifest.json")
            $reason = 'three AW plugin ZIP entries'
        } else {
            $json = [IO.File]::ReadAllText((Join-Path $Work "$Bundle/manifest.json"))
            $reason = 'Unexpected AW manifest'
            if ($case -eq 'manifest') { $json = $json.Replace('hack/plugins','../other') }
            if ($case -eq 'duplicate_key') { $json = $json.Replace('{"schema":1','{"schema":1,"schema":1') }
            if ($case -eq 'dll' -or $case -eq 'invalid_pe') {
                $stream = $plugin.Open()
                try { $stream.SetLength(1); $stream.WriteByte(1) } finally { $stream.Dispose() }
                $reason = 'DLL SHA-256 mismatch'
                if ($case -eq 'invalid_pe') {
                    $stream = $plugin.Open()
                    try { $digest = (Get-FileHash -InputStream $stream).Hash.ToLowerInvariant() }
                    finally { $stream.Dispose() }
                    $json = $json.Replace($preview.DllSHA256,$digest)
                    $reason = 'PE DLL'
                }
            }
            $stream = $manifest.Open()
            try {
                $stream.SetLength(0)
                $buf = [Text.Encoding]::UTF8.GetBytes($json)
                $stream.Write($buf,0,$buf.Length)
            } finally { $stream.Dispose() }
        }
    } finally {
        try { if ($zip) { $zip.Dispose() } } finally { $output.Dispose() }
    }
    Assert-StarterRejected $reason { & $player $bad -HackPath $root -DFHackVersion $DFHackVersion -Install }
}
if ($confirmation.count -or @(Get-ChildItem -LiteralPath $plugins -Force).Count) { throw 'Invalid ZIP wrote to target' }
if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
    Assert-PluginStatus 'CANCELLED' (& $player @params -Install 6>$null)
    $confirmation.answer = 'Eventful'
    Assert-PluginStatus 'CANCELLED' (& $player @params -Install 6>$null)
    if (Test-Path -LiteralPath $dll) { throw 'Cancelled installation wrote a file' }
    $confirmation.answer = 'race'
    Assert-StarterRejected 'changed during confirmation' { & $player @params -Install 6>$null }
    Assert-PluginStatus 'CONFLICT' (& $player @params -Install 6>$null)
    if ([IO.File]::ReadAllText($dll) -cne 'existing copy') { throw 'Replaced another copy' }
    Remove-Item -LiteralPath $dll
    $confirmation.answer = 'eventful'
    Assert-PluginStatus 'INSTALLED' (& $player @params -Install 6>$null)
    Assert-PluginStatus 'PRESENT' (& $player @params -Install 6>$null)
    if ($confirmation.count -ne 4 -or (Get-FileHash -LiteralPath $dll).Hash -ne $preview.DllSHA256 -or
        @(Get-ChildItem -LiteralPath $plugins -Force).Count -ne 1) { throw 'Bad confirmed installation' }
}
Write-Output 'Native player checks passed on isolated local files.'
