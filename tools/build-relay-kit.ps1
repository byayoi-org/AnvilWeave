# Build the optional bridge and reference harness separately from the game mod.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory,[string]$Zig=$env:AW_ZIG,[switch]$ServiceOnly)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/sdk/Archive.ps1"
$out=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $out) { throw 'Select a new output directory for the relay kit.' }
$null=New-Item -ItemType Directory -Path $out
Assert-AnvilPath $out $true
# Keep the exact inputs of both archives for independent byte verification.
$kits=@()
if (!$ServiceOnly) {
    $stage=Join-Path $out 'inputs/awrelay'
    & "$PSScriptRoot/build-relay.ps1" -OutputDirectory $stage -Zig $Zig | Out-Null
    $dll=(Get-FileHash -LiteralPath "$stage/awrelay.dll").Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$stage/DLL-SHA256.txt","$dll  awrelay.dll"+[char]10,[Text.Encoding]::ASCII)
    foreach ($file in 'LICENSE','sdk/REMOTE.md','sdk/MESSAGING.md','native/relay/README.md') {
        Copy-Item -LiteralPath "$root/$file" -Destination $stage
    }
    # Keep the binary and protocol at 1.0.0, but give the corrected guide a distinct archive name.
    $componentGuide=Join-Path $stage 'README.md'
    [IO.File]::WriteAllText($componentGuide,[IO.File]::ReadAllText($componentGuide).Replace('](../../sdk/',']('),[Text.UTF8Encoding]::new($false))
    $component=@{Name='awrelay';Source=$stage;Paths=@('awrelay.dll','DLL-SHA256.txt','LICENSE','README.md','REMOTE.md','MESSAGING.md')}
    Publish-AnvilArchive $component "$out/anvilweave-relay-1.0.0-windows-x64-docs1.zip"
    $kits+=$component
}
# Fixed allowlist. Never recurse into a service database or a local spool.
$testdir=Join-Path $out 'inputs/relay'
$null=New-Item -Type Directory -Path $testdir
$paths=@('README.md','issuer.py','adapter.py','test_relay.py','vectors.json',
    'cargo.py','test_cargo.py','cargo-vectors.json','CARGO.md')
foreach ($name in $paths) { Copy-Item -LiteralPath "$root/relay/$name" -Destination $testdir }
foreach ($name in 'LICENSE','REMOTE.md','MESSAGING.md') {
    $source=if ($name -eq 'LICENSE') { "$root/$name" } else { "$root/sdk/$name" }
    Copy-Item -LiteralPath $source -Destination $testdir
}
# Resolve SDK links against the packaged copies in this flat directory.
$guide=Join-Path $testdir 'CARGO.md'
[IO.File]::WriteAllText($guide,[IO.File]::ReadAllText($guide).Replace('](../sdk/',']('),[Text.UTF8Encoding]::new($false))
# The service and SDK each have their own CARGO.md.
Copy-Item -LiteralPath "$root/sdk/CARGO.md" -Destination "$testdir/CARGO-API.md"
$test=@{Name='relay';Source=$testdir;Paths=$paths+@('LICENSE','REMOTE.md','MESSAGING.md','CARGO-API.md')}
# Both kits are flat. A repository-relative Markdown link will break after extraction.
foreach ($kit in ($kits + @($test))) {
    foreach ($doc in $kit.Paths -like '*.md') {
        $text=[IO.File]::ReadAllText((Join-Path $kit.Source $doc))
        foreach ($link in [regex]::Matches($text,'\]\(([^():#\s]+\.md)(?:#[^)]*)?\)')) {
            if ($kit.Paths -cnotcontains $link.Groups[1].Value) {
                throw "Missing guide in $($kit.Name)/$doc $($link.Groups[1].Value)"
            }
        }
    }
}
Publish-AnvilArchive $test "$out/anvilweave-test-service-1.1.2.zip"
if ($ServiceOnly) { return }
foreach ($sample in 'relay-inbox','relay-parcel','relay-cargo','cargo-stock') {
    $folder="$root/examples/$sample"
    $entry=@{Name=$sample;Source=$folder;Paths=@('LICENSE','README.md','info.txt',"scripts_modinstalled/$sample.lua")}
    & "$root/sdk/aw.ps1" check $sample -Root "$root/examples" | Out-Null
    Publish-AnvilArchive $entry "$out/$sample-1.0.0.zip"
}
$lines=@(foreach ($file in Get-ChildItem -LiteralPath $out -Filter '*.zip' -File | Sort-Object Name) {
    (Get-FileHash -LiteralPath $file.FullName).Hash.ToLowerInvariant()+'  '+$file.Name
})
if ($lines.Count -ne 6) {throw 'Unexpected relay kit contents'}
[IO.File]::WriteAllText("$out/SHA256SUMS.txt",($lines -join [char]10)+[char]10,[Text.Encoding]::ASCII)
