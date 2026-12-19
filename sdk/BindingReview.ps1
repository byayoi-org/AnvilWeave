# Helpers for PackageReview.ps1. Inspect masked source only, without calling Lua.
function New-BindingReview {
    $timeout=[TimeSpan]::FromMilliseconds(500)
    $literal='(?<arg>(?>\x01+))'
    $list=$literal+'(?:\s*,\s*'+$literal+'){0,11}'
    $table='\{\s*'+$list+'\s*,?\s*\}'
    @{
        events=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        keys=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        count=0
        start=[regex]::new('\bdfhack\s*\.\s*(?<op>onStateChange|run_command(?:_silent)?|hotkey\s*\.\s*addKeybind)\b\s*','None',$timeout)
        member=[regex]::new('\G(?:\.\s*(?<dot>[A-Za-z_][A-Za-z_0-9]*)|\[\s*(?<sub>\x01+)\s*\])\s*','None',$timeout)
        write=[regex]::new('\G=(?!=)\s*(?:(?<fn>function)\s*\(|(?<handler>[A-Za-z_][A-Za-z_0-9]*)(?<gap>\s*))','None',$timeout)
        args=[regex]::new('\G(?:\(\s*(?:'+$list+'|(?:'+$literal+'\s*,\s*)?'+$table+')\s*\)|'+$table+'|'+$literal+')','None',$timeout)
    }
}

function ConvertTo-ReviewHotkey([string]$Spec) {
    # Keep to unambiguous keys, without trying to emulate the SDL name lookup.
    if ($Spec.Length -gt 256) { return }
    $combo,$where=$Spec.Split('@',2)
    $parts=$combo.ToUpperInvariant().Split('-')
    $key=$parts[-1]
    if ($key -cnotmatch '\A(?:[A-Z0-9]|F(?:[1-9]|1\d|2[0-4])|MOUSE(?:[4-9]|1[0-5])|SPACE|TAB|RETURN|ESCAPE|BACKSPACE|DELETE|INSERT|HOME|END|UP|DOWN|LEFT|RIGHT|PAGEUP|PAGEDOWN|\x60)\z') { return }
    $mods=@{}
    for ($n=0; $n -lt $parts.Count-1; $n++) {
        $part=$parts[$n]
        if ($part -cnotin 'CTRL','ALT','SUPER','SHIFT' -or $mods.ContainsKey($part)) { return }
        $mods[$part]=$true
    }
    $prefix=foreach ($part in 'Ctrl','Alt','Super','Shift') { if ($mods.ContainsKey($part)) { $part+'-' } }
    if ($null -ne $where) {
        if ($where.Split('|').Count -gt 8 -or $where -cnotmatch '\A[A-Za-z0-9_.-]+(?:[/|][A-Za-z0-9_.-]+)*\z') { return }
    } else { $where='' }
    @{key=($prefix -join '')+$key;focus=$where}
}

function Read-LuaBindings($State,$Record,[string]$Text) {
    if ($Text -cnotmatch 'onStateChange|keybinding|addKeybind') { return }
    $pkg=$Record.package
    $file=$Record.relative
    $flags=@{bad=$false}
    # The outer reader rejects control bytes 1 and 2. Positions are kept so
    # argument spans point back to the exact source, including after comments.
    $code=$mask.Replace($Text,[Text.RegularExpressions.MatchEvaluator]{
        param($m)
        if ($m.Groups['bad'].Success) { $flags.bad=$true }
        if ($m.Groups['comment'].Success) { return ' '*$m.Length }
        if ($m.Groups['body'].Success) {
            if ($m.Value -cmatch '(?<!\\)[\r\n]') { $flags.bad=$true }
            if (!$m.Value.Contains('\')) { return ([string][char]1)*$m.Length }
        }
        return ([string][char]2)*$m.Length
    })
    if ($flags.bad) { Add-ReviewGap $pkg binding_unknown $file; return }
    $line=1
    $pos=0
    $seen=0
    $unknown=$false
    foreach ($m in $State.start.Matches($code)) {
        if (++$seen -gt 256 -or $State.count -ge 1024) {
            Add-ReviewGap $pkg binding_limit $file
            return
        }
        $at=$m.Index-1
        while ($at -ge 0 -and [char]::IsWhiteSpace($code[$at])) { $at-- }
        if ($at -ge 0 -and $code[$at] -in '.',':') { continue }
        $i=$m.Index+$m.Length
        $op=$m.Groups['op'].Value
        $focus=$null
        if ($op -ceq 'onStateChange') {
            $index=$State.events
            $field=$State.member.Match($code,$i)
            if (!$field.Success) {
                if ($code.Substring($i) -cmatch '\A\[[^\]]{1,256}\]\s*=(?!=)\s*(?!nil\b)\S') { $unknown=$true }
                continue
            }
            $i+=$field.Length
            $key=$field.Groups['dot'].Value
            if (!$key) {
                $span=$field.Groups['sub']
                $key=$Text.Substring($span.Index+1,$span.Length-2)
            }
            # Traditional function declaration or assignment to a literal
            # function / a single identifier. Reads, equality and nil are ignored.
            if ($code[$i] -eq '(' -and $field.Groups['dot'].Success -and $at -ge 7 -and
                $code.Substring([Math]::Max(0,$at-8),[Math]::Min(9,$at+1)) -cmatch '\bfunction\z') {
                $action='function'
            } else {
                $write=$State.write.Match($code,$i)
                if (!$write.Success) { continue }
                $handler=$write.Groups['handler'].Value
                if ($handler -ceq 'nil') { continue }
                if ($handler) {
                    $end=$i+$write.Length
                    if ($handler -cin 'true','false','function' -or ($end -lt $code.Length -and
                        $code[$end] -ne ';' -and $code.Substring($end) -cnotmatch '\A(?:end|else|elseif|until)\b' -and
                        ($write.Groups['gap'].Value -notmatch '[\r\n]' -or
                         $code.Substring($end) -cmatch '\A(?:[^A-Za-z_]|and\b|or\b)'))) { $unknown=$true;continue }
                }
                $action='assign'
            }
            if ($key -cnotmatch '\A[A-Za-z0-9_./-]{1,128}\z') { $unknown=$true;continue }
        } else {
            $index=$State.keys
            $native=$op.StartsWith('hotkey')
            $call=$State.args.Match($code,$i)
            if (!$call.Success) {
                if ($native -or $Text.Substring($i) -cmatch '\A\s*[(\{]\s*[''"]keybinding\b') { $unknown=$true }
                continue
            }
            $argsList=@(foreach ($span in $call.Groups['arg'].Captures) {
                $Text.Substring($span.Index+1,$span.Length-2)
            })
            if ($native) {
                if ($call.Value.Contains('{') -or $argsList.Count -ne 2 -or [string]::IsNullOrWhiteSpace($argsList[1])) { $unknown=$true;continue }
                $spec=$argsList[0]
                $action='add'
            } elseif ($argsList.Count -eq 1) {
                # A one-element table is passed as argv, not a command line.
                if ($call.Value.Contains('{')) { continue }
                if ($argsList[0] -cnotmatch '\A[ \t]*keybinding[ \t]+(add|set)[ \t]+([^ \t]+)[ \t]+\S') { continue }
                $action,$spec=$Matches[1],$Matches[2]
            } else {
                if ($argsList[0] -cne 'keybinding' -or $argsList[1] -cnotin 'add','set') { continue }
                if ($argsList.Count -lt 4 -or [string]::IsNullOrWhiteSpace($argsList[3])) { $unknown=$true;continue }
                $action,$spec=$argsList[1],$argsList[2]
            }
            $hotkey=ConvertTo-ReviewHotkey $spec
            if (!$hotkey) { $unknown=$true;continue }
            $key=$hotkey.key
            $focus=$hotkey.focus
        }
        if ($index.ContainsKey($key) -and $index[$key].Count -ge 32) {
            Add-ReviewGap $pkg binding_limit $file
            return
        }
        $line+=[regex]::Matches($Text.Substring($pos,$m.Index-$pos),'\r\n|\r|\n').Count
        $pos=$m.Index
        Add-ReviewGroup $index $key ([pscustomobject]@{package=$pkg.ref;file=$file;line=$line;action=$action;focus=$focus})
        $pkg.bindings++
        $State.count++
    }
    if ($unknown) { Add-ReviewGap $pkg binding_unknown $file }
}

function Get-BindingOverlap([string]$Left,[string]$Right) {
    foreach ($a in $Left.Split('|')) {
        foreach ($b in $Right.Split('|')) {
            if (!$a -and !$b) { return '*' }
            if (!$a -or $b.Equals($a,[StringComparison]::OrdinalIgnoreCase) -or
                $b.StartsWith($a+'/',[StringComparison]::OrdinalIgnoreCase)) { return $b }
            if (!$b -or $a.StartsWith($b+'/',[StringComparison]::OrdinalIgnoreCase)) { return $a }
        }
    }
}

function Complete-BindingReview($State) {
    foreach ($key in ($State.events.get_Keys() | Sort-Object -CaseSensitive)) {
        if ($State.events[$key].Count -lt 2) { continue }
        $sites=@($State.events[$key] | Sort-Object package,file,line)
        $sources=@($sites | ForEach-Object package | Sort-Object -Unique)
        if ($sources.Count -gt 1) {
            Add-ReviewFinding state_callback_collision $sources ([pscustomobject]@{key=$key;sites=$sites})
        }
    }
    # Report pairs. A global shortcut overlapping two disjoint contexts does
    # not imply those two contexts overlap each other.
    foreach ($key in ($State.keys.get_Keys() | Sort-Object -CaseSensitive)) {
        if ($State.keys[$key].Count -lt 2) { continue }
        $sites=@($State.keys[$key] | Sort-Object package,file,line)
        for ($i=0;$i -lt $sites.Count;$i++) {
            $a=$sites[$i]
            for ($j=$i+1;$j -lt $sites.Count;$j++) {
                $b=$sites[$j]
                if ($a.package -eq $b.package) { continue }
                $focus=Get-BindingOverlap $a.focus $b.focus
                if ($focus) {
                    Add-ReviewFinding keybinding_overlap @($a.package,$b.package) ([pscustomobject]@{
                        key=$key;focus=$focus;sites=@($a,$b)
                    })
                }
            }
        }
    }
}
