# Compare a reviewed, unchanged SDK client set on two Lua runtimes.
[CmdletBinding(DefaultParameterSetName='Compare')]
param(
    [Parameter(Mandatory)][ValidateCount(1,24)][string[]]$Package,
    [Parameter(Mandatory)][string]$LockFile,
    [string]$Probe,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$CarrySaves,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$VerifyRestart,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$CheckDowngrade,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$DiagnoseUpdate,
    [Parameter(Mandatory,ParameterSetName='Lock')][switch]$CreateLock,
    [Parameter(Mandatory,ParameterSetName='Lock')][ValidateSet('example','author','local')][string]$Origin,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][switch]$Trusted,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Report,
    [Parameter(Mandatory,ParameterSetName='Standalone')][string]$BaselineLua,
    [Parameter(Mandatory,ParameterSetName='Standalone')][string]$CandidateLua,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$BaselineLuaDll,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$CandidateLuaDll,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$BaselineVersion,
    [Parameter(Mandatory,ParameterSetName='Standalone')]
    [Parameter(Mandatory,ParameterSetName='Compare')][ValidatePattern('\A[0-9]+\.[0-9]+-r[0-9]+\z')][string]$CandidateVersion,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][string]$BaselineCoreDirectory,
    [Parameter(ParameterSetName='Standalone')]
    [Parameter(ParameterSetName='Compare')][string]$CandidateCoreDirectory
)
# Backward-compatible entry point. The distribution and repository run the same driver.
& (Join-Path $PSScriptRoot '../sdk/test-portability.ps1') @PSBoundParameters
