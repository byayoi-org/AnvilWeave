# Decision rules consume AW's structured declarations and completed runs.
# Console output and probe messages are retained separately for troubleshooting.
function Get-AnvilUpdateDiagnosis($Record) {
    $before,$control,$after=$Record.baseline,$Record.control,$Record.candidate
    $base=$before.declarations.forward
    $old=$control.declarations.forward
    $new=$after.declarations.forward
    $known=@($Record.inputs.packages | ForEach-Object { $_.name })
    $rows=@{}
    $owners=@{}
    foreach ($data in $base,$old,$new) {
        if (!$data) { continue }
        foreach ($mod in $data.mods) {
            if (!$rows.ContainsKey($mod.id)) {
                $rows[$mod.id]=[ordered]@{id=$mod.id;version=$mod.version;verdict='unverified';reason='group_incomplete'}
            }
        }
    }
    $result=[ordered]@{
        format='aw-update/1';scope='simulated_group';verdict='unverified';reason='incomplete_evidence'
        advice='Review the failed stage and repeat with the unchanged packages.'
        mods=@($rows.Keys | Sort-Object | ForEach-Object { $rows[$_] })
    }
    function Resolve-Update($Verdict,$Reason,$Advice) {
        $result.verdict=$Verdict
        $result.reason=$Reason
        $result.advice=$Advice
        foreach ($row in $result.mods) {
            if ($row.reason -eq 'group_incomplete' -and $Verdict -eq 'unverified') { $row.reason=$Reason }
        }
        $result
    }
    function Get-Blockers($Snapshot) {
        if (!$Snapshot) { return }
        foreach ($mod in $Snapshot.mods) {
            foreach ($code in $mod.codes) {
                if ($code -in 'missing','version','conflict','duplicate_id','exclusive','cycle') {
                    $rows[$mod.id].verdict='dependency'
                    $rows[$mod.id].reason=$code
                    $rows[$mod.id].target=$mod.target
                    $mod.id
                }
            }
        }
    }
    if ($before.reason -eq 'command_collision' -and $before.collision) {
        $result.collision=$before.collision
        $pair=$before.collision.packages -join ' and '
        return Resolve-Update dependency command_collision "Check command '$($before.collision.command)' in $pair. Rename a conflicting alias and keep both owner IDs."
    }
    if (@(Get-Blockers $base).Count) {
        return Resolve-Update dependency baseline_dependency 'Resolve the reported installation or dependency conflict before testing an update.'
    }
    if ($before.status -ne 'passed') {
        return Resolve-Update unverified baseline_failed 'Reproduce a working baseline first. A failure here does not establish an update regression.'
    }
    if (!$base -or !$old -or !$new -or !$control.scriptsSha256 -or !$after.luaSha256 -or
        $control.scriptsSha256 -cne $before.scriptsSha256 -or $old.core -cne $base.core -or
        $control.simulatedDFHack -cne $after.simulatedDFHack -or $control.luaSha256 -cne $after.luaSha256) {
        return Resolve-Update unverified incomplete_control 'Repeat with the same old core and the same target host and Lua runtime on both sides.'
    }
    foreach ($run in $before,$control,$after) {
        $f=$run.declarations.forward
        if ($f.core -cne $run.coreVersion -or $f.mods.Count -ne $known.Count -or
            $rows.Count -ne $known.Count -or $f.policy -notin 'supported','unknown') { return $result }
        foreach ($mod in $f.mods) {
            if ($mod.version -cne $rows[$mod.id].version) { return $result }
        }
        if ($run.status -ne 'passed') { continue }
        foreach ($order in $run.passedOrders) {
            $snapshot=$run.declarations[$order]
            if (!$snapshot -or $snapshot.policy -cne $f.policy -or $snapshot.core -cne $f.core -or
                ($snapshot.mods | Sort-Object { $_.id } | ConvertTo-Json -Compress -Depth 5) -cne
                ($f.mods | Sort-Object { $_.id } | ConvertTo-Json -Compress -Depth 5)) {
                return Resolve-Update unverified order_mismatch 'Check declaration differences between the two registration orders.'
            }
        }
    }
    if (@(Get-Blockers $new).Count) {
        return Resolve-Update dependency candidate_dependency 'Check the specified dependency, version or conflict on the target.'
    }
    if ($base.policy -ne 'supported' -or $new.policy -ne 'supported') {
        return Resolve-Update unverified host_unverified 'AW has not verified this host for the standard Lua profile. Keep the current installation and test a supported build.'
    }
    foreach ($mod in $base.mods) { $owners[$mod.id]=$mod }
    foreach ($mod in @($old.mods)+@($new.mods)) {
        $src=$owners[$mod.id]
        if (!$src -or $src.contract -cne $mod.contract -or $src.profile -cne $mod.profile -or $src.df -cne $mod.df -or $src.dfhack -cne $mod.dfhack) {
            return Resolve-Update unverified declaration_changed 'Review how this client changes its dependencies, features or host declarations across runs.'
        }
    }
    foreach ($mod in $new.mods) {
        if ($mod.codes -contains 'df' -or $mod.codes -contains 'dfhack') {
            $row=$rows[$mod.id]
            $row.verdict='author_review'
            $row.reason='explicit_host_constraint'
            $row.df=$mod.df
            $row.dfhack=$mod.dfhack
        } elseif ($mod.codes -contains 'blocked') {
            $rows[$mod.id].reason='blocked_dependency'
            $rows[$mod.id].target=$mod.target
        }
    }
    if (@($result.mods | Where-Object verdict -eq 'author_review').Count) {
        return Resolve-Update author_review explicit_host_constraint 'Ask the listed owner to review the declared DF or DFHack constraint. Do not bypass version guards.'
    }
    if ($after.status -ne 'passed') {
        return Resolve-Update unverified candidate_failed 'Inspect the candidate lifecycle, host capabilities and probe. A test failure alone does not identify a mod author.'
    }
    $aliasChecks=@{}
    foreach ($data in $base,$old,$new) {
        foreach ($m in $data.mods) {
            if (($data -ne $old -and $m.codes -contains 'fallback') -or $m.status -eq 'degraded' -or $m.codes -contains 'unknown' -or $m.codes -contains 'registration' -or
                $m.profile -notin '-','fortress-lua') {
                return Resolve-Update unverified capability_review 'Verify affected features and components in a test installation.'
            }
            if (@($m.review | Where-Object { $_ -ne 'Release' }).Count) {
                if ($m.aliasGuardOnly -and $m.aliases.Count -and ($m.review -join ',') -in 'DFHack','DFHack,Release') {
                    $aliasChecks[$m.id]=$m.aliases
                    continue
                }
                return Resolve-Update unverified host_access 'Review direct host access with aw.ps1 audit and test the affected code in game.'
            }
        }
    }
    if ($aliasChecks.Count) {
        # Keep evidence scoped to the owners. Offline registration cannot establish
        # the actual DFHack command search order in a player's game.
        foreach ($id in $aliasChecks.Keys) {
            $rows[$id].aliases=$aliasChecks[$id]
            $rows[$id].reason='alias_resolution'
        }
        $result.reason='alias_resolution'
        $result.advice='Use anvilweave discover in the target installation. Check that each alias and main command resolve to the same package before trying them.'
        return $result
    }
    if (!$Record.carrySaves -and @($after.lifecycle | Where-Object managed -ne $true).Count) {
        return Resolve-Update unverified unmanaged 'Use a business probe and saved-state checks for clients without a managed lifecycle.'
    }
    if ($control.status -eq 'passed' -and $old.policy -eq 'supported') {
        foreach ($row in $result.mods) { $row.verdict='keep'; $row.reason='control_passed' }
        return Resolve-Update keep control_passed 'The current AW and the unchanged clients passed the simulated host change. Verify in game before rollout.'
    }
    $direct=@($old.mods | Where-Object { $_.profile -ceq 'fortress-lua' -and $_.codes -contains 'profile' })
    $extra=@($old.mods | ForEach-Object { $_.codes } | Where-Object { $_ -notin 'none','profile','blocked','fallback' })
    if ($base.core -cnotmatch '^\d+\.\d+\.\d+$' -or $new.core -cnotmatch '^\d+\.\d+\.\d+$' -or
        !($base.core -as [version]) -or !($new.core -as [version]) -or [version]$new.core -le [version]$base.core -or
        $control.status -ne 'unsupported' -or !$direct.Count -or $extra.Count -or
        $old.policy -ne 'unknown' -or $control.scriptsSha256 -ceq $after.scriptsSha256) {
        return Resolve-Update unverified inconclusive_control 'The control did not isolate an AW host profile failure. Check the old core and affected clients separately.'
    }
    foreach ($owner in $direct) {
        $rows[$owner.id].verdict='update_aw'
        $rows[$owner.id].reason='profile_restored'
    }
    foreach ($mod in $old.mods) {
        if ($mod.codes -contains 'blocked' -and $rows[$mod.id].verdict -ne 'update_aw') {
            $rows[$mod.id].reason='blocked_dependency'
            $rows[$mod.id].target=$mod.target
        }
    }
    Resolve-Update update_aw profile_restored 'Only changing AW restored the simulated group. Keep the original ZIPs and confirm the candidate in a test installation.'
}
