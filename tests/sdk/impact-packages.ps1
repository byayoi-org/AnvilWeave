# Compare complete SDK package sets, including replacements with identical names and versions.
[CmdletBinding(DefaultParameterSetName='Lua')]
param(
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Core,
    [Parameter(ParameterSetName='Lua')][string]$Lua='lua',
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$Runner,
    [Parameter(Mandatory,ParameterSetName='DFHack')][string]$LuaDll
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$sdkPath=(Get-Item -LiteralPath $Sdk).FullName
$tool=Join-Path $sdkPath 'aw.ps1'
$compare=Join-Path $sdkPath 'Compare-Updates.ps1'
$runtime=if ($Runner) { @{Runner=$Runner;LuaDll=$LuaDll} } else { @{Lua=$Lua} }
$runtime.CoreDirectory=(Get-Item -LiteralPath $Core).FullName

function New-ImpactFixture([string]$Id,[string]$Requires,[string]$Optional,[string]$Prefix,[string]$Alias) {
    $dir=[IO.Directory]::CreateDirectory((Join-Path $root ([guid]::NewGuid().ToString('N')))).FullName
    $command=$Id.Replace('_','-')
    $options=@{Root=$dir;NoEditor=$true}
    if ($Alias) { $options.Aliases=@($Alias) }
    & $tool new $Id stock @options | Out-Null
    $entry="$dir/$command/scripts_modinstalled/$command.lua"
    $source=[IO.File]::ReadAllText($entry)
    $declaration="requires={anvilweave='^1.2.0'},"
    if (!$source.Contains($declaration)) { throw 'Unexpected stock template' }
    $replacement=$declaration
    if ($Requires) { $replacement="requires={anvilweave='^1.2.0', $Requires='^0.1.0'}," }
    if ($Optional) { $replacement+="`n    optional={$Optional='^0.1.0'}," }
    if ($Prefix) { $source="$Prefix`n$source" }
    [IO.File]::WriteAllText($entry,$source.Replace($declaration,$replacement))
    & $tool pack $Id -Root $dir | Out-Null
    "$dir/$command-0.1.0.zip"
}

function Test-ImpactComparison([string]$Case,[string[]]$Before,[string[]]$After,[string]$Verdict) {
    $report=& $compare @runtime -Trusted -Before $Before -After $After
    if (@($report).Count -ne 1 -or $report.format -cne 'aw-package-impact/1' -or
        $report.scope -cne 'simulated' -or $report.verdict -cne $Verdict) {
        throw "$Case expected $Verdict, got $($report.verdict)"
    }
    $byId=@{}
    foreach ($row in $report.mods) {
        if (!$row.id -or $byId.ContainsKey($row.id) -or $row.contractChanged -isnot [bool] -or
            $row.packageChanged -isnot [bool]) { throw "$Case invalid or duplicate row $($row.id)" }
        $byId[$row.id]=$row
    }
    return $byId
}

function Assert-ImpactRow($Rows,[string]$Id,[string]$Action,$PackageChanged=$false,$ContractChanged=$false) {
    $row=$Rows[$Id]
    if ($row.id -cne $Id -or $row.action -cne $Action -or
        ($null -ne $PackageChanged -and $row.packageChanged -ne $PackageChanged) -or
        ($null -ne $ContractChanged -and $row.contractChanged -ne $ContractChanged)) {
        throw "Expected $Id $Action, got $($row.action) (package $($row.packageChanged), contract $($row.contractChanged))"
    }
}

$root=[IO.Directory]::CreateTempSubdirectory('AW-impact-').FullName
try {
    $provider=New-ImpactFixture fruit_source
    $client=New-ImpactFixture fruit_shop -Requires fruit_source
    $consumer=New-ImpactFixture town_board -Requires fruit_shop
    $optional=New-ImpactFixture taste_panel -Optional fruit_source
    $unrelated=New-ImpactFixture weather_note
    $others=@($client,$consumer,$optional,$unrelated)
    $original=@($provider)+$others
    $refused=$false
    try { & $compare @runtime -Before $original -After $original | Out-Null }
    catch { if ($_.Exception.Message -notmatch 'Trusted') { throw }; $refused=$true }
    if (!$refused) { throw 'Comparison ran without -Trusted' }
    $reordered=@($others)+$provider
    $rows=Test-ImpactComparison identical $original $reordered unchanged
    foreach ($id in 'fruit_source','fruit_shop','town_board','taste_panel','weather_note') {
        Assert-ImpactRow $rows $id unaffected
    }
    'PASS trusted execution required and unchanged ZIP sets stable across ordering'

    $replacement=New-ImpactFixture fruit_source -Requires seed_vendor
    $rows=Test-ImpactComparison replacement $original (@($replacement)+$others) blocked
    Assert-ImpactRow $rows fruit_source blocked $true $true
    if (($rows.town_board.chain -join '/') -cne 'town_board/fruit_shop/fruit_source/seed_vendor') {
        throw 'Wrong indirect blocker chain'
    }
    Assert-ImpactRow $rows fruit_shop blocked
    Assert-ImpactRow $rows town_board blocked
    Assert-ImpactRow $rows taste_panel optional
    Assert-ImpactRow $rows weather_note unaffected
    $edit=New-ImpactFixture fruit_source -Prefix 'local new_value = 7'
    $rows=Test-ImpactComparison content $original (@($edit)+$others) review
    Assert-ImpactRow $rows fruit_source review $true $false
    Assert-ImpactRow $rows fruit_shop compatible
    Assert-ImpactRow $rows town_board compatible
    if (($rows.town_board.chain -join '/') -cne 'town_board/fruit_shop/fruit_source') { throw 'Wrong indirect review chain' }
    Assert-ImpactRow $rows weather_note unaffected
    'PASS same-version ZIP replacement distinguishes contract changes from content changes'

    $rows=Test-ImpactComparison removal $original $others blocked
    Assert-ImpactRow $rows fruit_source removed $true $null
    Assert-ImpactRow $rows fruit_shop blocked
    Assert-ImpactRow $rows town_board blocked
    Assert-ImpactRow $rows taste_panel optional
    Assert-ImpactRow $rows weather_note unaffected
    $rows=Test-ImpactComparison restore $others $original review
    Assert-ImpactRow $rows fruit_source added $true $null
    Assert-ImpactRow $rows fruit_shop restored
    Assert-ImpactRow $rows town_board restored
    Assert-ImpactRow $rows taste_panel optional
    Assert-ImpactRow $rows weather_note unaffected
    $rows=Test-ImpactComparison new_blocker @($unrelated) @($unrelated,$client) blocked
    Assert-ImpactRow $rows fruit_shop blocked $true $null
    'PASS required and optional removal, recovery and blocked new provider'

    $bad=Join-Path $root 'invalid.zip'
    [IO.File]::WriteAllText($bad,'invalid archive')
    $collision=New-ImpactFixture second_source -Alias fruit-source
    $crash=New-ImpactFixture fruit_source -Prefix "error('fixture stopped before registration')"
    $null=Test-ImpactComparison malformed $original (@($bad)+$others) unverified
    $null=Test-ImpactComparison collision $original ($original+@($collision)) unverified
    $null=Test-ImpactComparison interrupted $original (@($crash)+$others) unverified
    'PASS invalid ZIP, command collision and interrupted module cannot produce a clean verdict'
} finally {
    $item=Get-Item -LiteralPath $root -Force
    if ($item.Parent.FullName -ne [IO.DirectoryInfo]::new([IO.Path]::GetTempPath()).FullName.TrimEnd('\','/') -or
        $item.Name -notlike 'AW-impact-*' -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Unexpected fixture path'
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}
