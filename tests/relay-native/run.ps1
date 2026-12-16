# A fresh temporary directory and two actual OS processes.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Runner,
    [Parameter(Mandatory)][string]$LuaDll,
    [Parameter(Mandatory)][string]$ModulePath
)
$ErrorActionPreference='Stop'
$exe=(Get-Command -Name $Runner -CommandType Application).Source
$dll=(Get-Item -LiteralPath $LuaDll).FullName
$module=(Get-Item -LiteralPath $ModulePath).FullName
$check=Join-Path $PSScriptRoot 'check.lua'
$parent=[IO.DirectoryInfo]::new([IO.Path]::GetTempPath())
$name='aw-relay-tests-'+[guid]::NewGuid().ToString('N')
$root=Join-Path $parent.FullName $name
$log=Join-Path $root 'anvilweave-remote-v1.log'
$tip=Join-Path $root 'anvilweave-remote-v1.tip'
function Start-RelayTest([string]$Phase) {
    $argsList='"'+$dll+'" "'+$check+'"'
    $info=[Diagnostics.ProcessStartInfo]::new($exe,$argsList)
    $info.WorkingDirectory=$root
    $info.UseShellExecute=$false
    $info.WindowStyle='Hidden'
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $info.EnvironmentVariables['AW_RELAY_TEST_ROOT']=$root
    $info.EnvironmentVariables['AW_RELAY_DLL']=$module
    $info.EnvironmentVariables['AW_RELAY_PHASE']=$Phase
    return [Diagnostics.Process]::Start($info)
}
function Complete-RelayTest([Diagnostics.Process]$Process,[string]$Phase) {
    try {
        if (!$Process.WaitForExit(15000)) { throw "$Phase timed out" }
        $out=$Process.StandardOutput.ReadToEnd().Trim()
        if ($Process.ExitCode -ne 0 -or $out -cne "PASS $Phase") {
            throw "Failed $Phase ($($Process.ExitCode)) $out $($Process.StandardError.ReadToEnd())"
        }
    } finally {
        $Process.Dispose()
    }
}
function Invoke-RelayTest([string]$Phase) {
    Complete-RelayTest (Start-RelayTest $Phase) $Phase
}
$null=New-Item -ItemType Directory -Path $root
try {
    $holder=Start-RelayTest holder
    try {
        $ready=$holder.StandardOutput.ReadLineAsync()
        if (!$ready.Wait(15000) -or $ready.Result -cne 'LOCKED') { throw 'Unable to acquire process lock' }
        Invoke-RelayTest compete
    } finally {
        if (!$holder.HasExited) { $holder.StandardInput.WriteLine('done'); $holder.StandardInput.Close() }
        Complete-RelayTest $holder holder
    }
    Invoke-RelayTest reopen
    'PASS strict Ed25519, binary signatures, random, contention, reopen, stale predecessor and capacity'
    $oldLog=[IO.File]::ReadAllBytes($log)
    $oldTip=[IO.File]::ReadAllBytes($tip)
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        if ([Convert]::ToBase64String($oldTip) -cne [Convert]::ToBase64String($sha.ComputeHash($oldLog))) {
            throw 'Independent SHA-256 check failed'
        }
    } finally { $sha.Dispose() }
    # Windows denies replacement while a reader withholds FILE_SHARE_DELETE.
    foreach ($path in $log,$tip) {
        $stream=[IO.File]::OpenRead($path)
        try { Invoke-RelayTest blocked_replace } finally { $stream.Dispose() }
        if ($path -eq $log) { Invoke-RelayTest reopen }
        else { Invoke-RelayTest broken }
    }
    # Reproduce complete-line truncation and the loss of either or both files.
    [IO.File]::WriteAllBytes($log,[Text.Encoding]::ASCII.GetBytes("reserve" + [char]10))
    Invoke-RelayTest broken
    [IO.File]::WriteAllBytes($log,$oldLog)
    [IO.File]::Move($log,"$log.held")
    Invoke-RelayTest broken
    [IO.File]::Move($tip,"$tip.held")
    Invoke-RelayTest broken
    [IO.File]::Move("$log.held",$log)
    Invoke-RelayTest broken
    [IO.File]::Move("$tip.held",$tip)
    Invoke-RelayTest reopen
    if (Get-ChildItem -LiteralPath $root -Filter '*.tmp' -Force) { throw 'Unexpected temporary file' }
    'PASS SHA-256, write failures, torn pair, complete-line truncation, missing log, missing tip and both missing'
} finally {
    $dir=Get-Item -LiteralPath $root -Force
    if ($dir.FullName -ne [IO.Path]::GetFullPath($root) -or $dir.Name -cne $name -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unexpected cleanup path $root" }
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force
}
