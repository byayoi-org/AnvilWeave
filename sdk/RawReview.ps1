# This file runs only in the SDK package reviewer. It receives bounded text,
# never opens a package file and never attempts to apply a mod's patches.
function New-RawReview {
    # A token is a definition only under its own OBJECT header. For example,
    # [CREATURE:DWARF] under OBJECT:ENTITY is a reference.
    $types=@{
        BODY='BODY BODYGLOSS'
        BUILDING='BUILDING_WORKSHOP BUILDING_FURNACE'
        DESCRIPTOR_COLOR='COLOR'
        DESCRIPTOR_PATTERN='COLOR_PATTERN'
        DESCRIPTOR_SHAPE='SHAPE'
        LANGUAGE='TRANSLATION SYMBOL WORD'
        ITEM='ITEM_AMMO ITEM_ARMOR ITEM_FOOD ITEM_GLOVES ITEM_HELM ITEM_INSTRUMENT ITEM_PANTS ITEM_SHIELD ITEM_SHOES ITEM_SIEGEAMMO ITEM_TOOL ITEM_TOY ITEM_TRAPCOMP ITEM_WEAPON'
    }
    foreach ($kind in 'BODY_DETAIL_PLAN','CREATURE','CREATURE_VARIATION','ENTITY','INORGANIC',
             'INTERACTION','MATERIAL_TEMPLATE','MUSIC','PLANT','REACTION','SOUND','TEXT_SET','TISSUE_TEMPLATE') {
        $types[$kind]=$kind
    }
    $owners=@{}
    foreach ($kind in $types.Keys) {
        foreach ($tag in $types[$kind].Split(' ')) { $owners[$tag]=$kind }
    }
    # Match only complete bracketed tokens at a line boundary or after another
    # token. Delimiters such as SELECT_CREATURE stop the preceding definition.
    $pattern='(?m)(?:^|(?<=\]))[ \t]*(?<tag>\[(?<edit>SELECT_|CUT_|PLUS_)?(?<name>OBJECT|' +
        ($owners.Keys -join '|') + ')(?::(?<value>[^\[\]\n]*))?(?:\]|(?<broken>(?=\n|\[|\z))))'
    @{
        markers=[regex]::new($pattern,[Text.RegularExpressions.RegexOptions]::None,[TimeSpan]::FromSeconds(1))
        objects=$types;owners=$owners;remaining=65536;packages=@{}
        groups=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        limited=[Collections.Generic.HashSet[int]]::new()
    }
}

function Read-RawDefinitions($State,$Record,[string]$Text) {
    $pkg=$Record.package
    $State.packages[$pkg.ref]=$pkg
    $text=$Text.Replace("`r`n","`n").Replace("`r","`n")
    $object=''
    $partial=$false
    $line=1
    $pos=0
    $current=$null
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $m=$State.markers.Match($text)
        while ($true) {
            if ($m.Success) {
                $name=$m.Groups['name'].Value
                if (--$State.remaining -lt 0) {
                    if ($State.limited.Add($pkg.ref)) { Add-ReviewGap $pkg raw_limit $Record.relative }
                    return
                }
                if ($name -cne 'OBJECT' -and $State.owners[$name] -cne $object) {
                    $m=$m.NextMatch()
                    continue
                }
                $at=$m.Groups['tag'].Index
            } else { $at=$text.Length }
            if ($current) {
                # Compare this definition alone. Unrelated definitions, the
                # file header and following patch blocks cannot change its hash.
                $body=$text.Substring($pos,$at-$pos).TrimEnd(" `t`n".ToCharArray())
                if (!$body.Contains([char]0xfffd)) {
                    $bytes=[Text.Encoding]::UTF8.GetBytes($body)
                    $current.sha256=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
                }
                $current=$null
            }
            if (!$m.Success) { break }
            $line+=[regex]::Matches($text.Substring($pos,$at-$pos),"`n").Count
            $pos=$at
            $value=$m.Groups['value'].Value
            $edit=$m.Groups['edit'].Success
            $bad=$m.Groups['broken'].Success
            $m=$m.NextMatch()
            if ($name -ceq 'OBJECT') {
                $object=''
                if ($edit -or $bad -or $value -cnotmatch '^[A-Z_]+$' -or !$State.objects.ContainsKey($value)) {
                    $partial=$true
                } else { $object=$value }
                continue
            }
            if ($edit) { continue }
            $id=$value
            if ($name -ceq 'BODYGLOSS') {
                # The gloss name is followed by four inflection fields.
                $parts=$value.Split(':')
                if ($parts.Count -ne 5 -or $parts -contains '') { $bad=$true }
                $id=$parts[0]
            }
            if ($bad -or !$id -or $id.Trim() -cne $id -or $id -match '[:\p{Cc}\ufffd]' -or
                [Text.Encoding]::UTF8.GetByteCount($id) -gt 255) {
                $partial=$true
                continue
            }
            $key="$($object):$($name):$id"
            $current=[pscustomobject]@{package=$pkg.ref;path=$Record.relative;line=$line;sha256=$null}
            Add-ReviewGroup $State.groups $key $current
            $pkg.rawDefinitions++
        }
    } catch [Text.RegularExpressions.RegexMatchTimeoutException] {
        $partial=$true
    } finally { $sha.Dispose() }
    if ($partial -or !$object) { Add-ReviewGap $pkg raw_unknown $Record.relative }
}

function Complete-RawReview($State) {
    $reported=0
    foreach ($key in ($State.groups.get_Keys() | Sort-Object -CaseSensitive)) {
        $rows=$State.groups[$key]
        if ($rows.Count -lt 2) { continue }
        # A copied language pack alone can repeat thousands of IDs. Leave
        # room for the other checks and explicitly mark incomplete results.
        if ($reported -ge 512 -or $rows.Count -gt 64) {
            foreach ($r in $rows) {
                if ($State.limited.Add($r.package)) {
                    Add-ReviewGap $State.packages[$r.package] raw_limit $r.path
                }
            }
            if ($reported -ge 512) { continue }
        }
        $object,$token,$id=$key.Split(':')
        $refs=@($rows | ForEach-Object package | Sort-Object -Unique)
        $content='same'
        foreach ($r in $rows) {
            if (!$r.sha256) { $content='unknown'; break }
            if ($r.sha256 -cne $rows[0].sha256) { $content='different' }
        }
        Add-ReviewFinding raw_duplicate $refs ([pscustomobject]@{
            object=$object;token=$token;id=$id;content=$content;count=$rows.Count
            definitions=$rows.GetRange(0,[math]::Min($rows.Count,64)).ToArray()
        })
        $reported++
    }
}

