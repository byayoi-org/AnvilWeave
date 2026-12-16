# Generate seven deliberately synthetic DF packages in a NEW staging directory.
# These are disposable integration fixtures. Never install in a player's mods folder.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $dest) { throw 'Use a new staging directory' }
$files=@{
    'aw_legacy' = @{'old-script'='visits=(visits or 0)+1'}
    'aw_first' = @{'aw-overlap'='visits=(visits or 0)+1'}
    'aw_second' = @{'aw-overlap'='visits=(visits or 0)+1'}
    'aw_content' = @{}
    'aw_alias' = @{
        'different-entry'="reqscript('internal/demo-adapter')"
        'internal/demo-adapter'="reqscript('anvilweave').register('aw_different',{version='1.0.0'})"
    }
    'aw_stopped' = @{'aw-stopped'="reqscript('anvilweave').register('aw_stopped',{version='1.0.0',unavailable='unsupported test condition'})"}
    'aw_missing' = @{'aw-missing'="reqscript('anvilweave').register('aw_missing',{version='1.0.0',requires={aw_legacy='*'}})"}
}
$null=New-Item -ItemType Directory -Path $dest
$lf=[char]10
foreach ($id in $files.Keys) {
    $path=Join-Path $dest $id
    $null=New-Item -ItemType Directory -Path $path
    $info=@("[ID:$id]",'[NUMERIC_VERSION:100]','[DISPLAYED_VERSION:1.0.0-alpha]',"[NAME:QA $id]",'[DESCRIPTION:Offline discovery QA fixture]','')
    [IO.File]::WriteAllText("$path/info.txt",($info -join $lf))
    foreach ($entry in $files[$id].GetEnumerator()) {
        $script=Join-Path "$path/scripts_modinstalled" ($entry.Key+'.lua')
        $null=[IO.Directory]::CreateDirectory((Split-Path -Parent $script))
        [IO.File]::WriteAllText($script,('--@ module=true'+$lf+$entry.Value+$lf))
    }
}
Write-Output "Prepared $($files.Count) discovery test packages."
