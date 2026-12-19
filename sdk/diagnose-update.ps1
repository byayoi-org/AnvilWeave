# Compare a locked client set with a control run that changes only the host.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Package,
    [Parameter(Mandatory)][string]$LockFile,
    [Parameter(Mandatory)][string]$Report,
    [Parameter(Mandatory)][string]$BaselineCoreDirectory,
    [Parameter(Mandatory)][string]$CandidateCoreDirectory,
    [Parameter(Mandatory)][string]$BaselineVersion,
    [Parameter(Mandatory)][string]$CandidateVersion,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='DLL')][string]$CandidateLuaDll,
    [string]$Probe,
    [switch]$CarrySaves,
    [switch]$Trusted
)
$ErrorActionPreference='Stop'
$argsForRun=@{} + $PSBoundParameters
if ($PSCmdlet.ParameterSetName -eq 'Lua') {
    $argsForRun.Remove('Lua')
    $argsForRun.BaselineLua=$argsForRun.CandidateLua=$Lua
}
& (Join-Path $PSScriptRoot 'test-portability.ps1') @argsForRun -DiagnoseUpdate
