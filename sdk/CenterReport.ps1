# Serialize only the evidence understood by the in-game conflict center.
# Input is the structured offline review. No file access or command evaluation.
function ConvertTo-CenterReport($Report) {
    $partial=[bool]$Report.partial
    $stamp=[DateTime]::UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'",[cultureinfo]::InvariantCulture)
    $packages=[Collections.Generic.HashSet[int]]::new()
    $body=[Text.StringBuilder]::new()
    $refPattern='\A(?:[1-9]|[1-5][0-9]|6[0-4])\z'
    foreach ($p in $Report.packages) {
        if ($p.partial) { $partial=$true }
        $number=[string]$p.ref
        $id=[string]$p.id
        if ($number -cnotmatch $refPattern -or $id -cnotmatch '\A[A-Za-z0-9_.-]{1,128}\z' -or
            $id -in '.','..' -or !$packages.Add([int]$number)) {
            $partial=$true
            continue
        }
        [void]$body.Append("P`t$number`t$id`t")
        $version='?'
        if ($null -ne $p.numericVersion) {
            $v=[string]$p.numericVersion
            if ($v -cmatch '\A(?:0|[1-9][0-9]{0,9})\z' -and [long]$v -le 2147483647) { $version=$v }
            else { $partial=$true }
        }
        [void]$body.Append("$version`n")
    }

    # Large groups of identical RAWs should not crowd out actionable findings.
    $supported=$Report.findings | Where-Object {
        $_.code -cmatch '\A(?:raw_duplicate|state_callback_collision|keybinding_overlap)\z'
    } | Sort-Object -Stable {
        if ($_.code -cne 'raw_duplicate') { 0 }
        elseif ($_.evidence.content -ceq 'different') { 1 }
        elseif ($_.evidence.content -ceq 'unknown') { 2 }
        else { 3 }
    }
    $field='\A[A-Za-z0-9_./:*+@|-]{1,200}\z'
    $rows=[Collections.Generic.List[object]]::new()
    foreach ($finding in $supported) {
        if ($rows.Count -ge 128) { $partial=$true; break }
        $refs=[Collections.Generic.SortedSet[int]]::new()
        foreach ($source in $finding.packages) {
            if ([string]$source -cnotmatch $refPattern -or !$packages.Contains([int]$source)) {
                # Do not silently re-attribute a collision to a subset of packages.
                $refs.Clear()
                break
            }
            [void]$refs.Add([int]$source)
        }
        if (!$refs.Count) { $partial=$true; continue }
        $code=[string]$finding.code
        $e=$finding.evidence
        $raw=$code -ceq 'raw_duplicate'
        if ($raw) {
            $subject="$($e.object):$($e.token):$($e.id)"
            $context=[string]$e.content
            $sites=$e.definitions
            if ($subject -cnotmatch '\A[^:]+:[^:]+:[^:]+\z' -or
                $context -cnotmatch '\A(?:same|different|unknown)\z') { $partial=$true; continue }
        } else {
            $subject=[string]$e.key
            $context=if ($code -ceq 'keybinding_overlap') { [string]$e.focus } else { '-' }
            $sites=$e.sites
        }
        if ($subject -cnotmatch $field -or $context -cnotmatch $field) { $partial=$true; continue }
        $locations=[Collections.Generic.List[string]]::new()
        foreach ($site in $sites) {
            $source=[string]$site.package
            $path=if ($raw) { [string]$site.path } else { [string]$site.file }
            $line=[string]$site.line
            if ($source -cnotmatch $refPattern -or !$refs.Contains([int]$source) -or
                $line -cnotmatch '\A[1-9][0-9]{0,6}\z' -or [int]$line -gt 1048576 -or
                $path -cnotmatch '\A[A-Za-z0-9_./-]{1,200}\z' -or $path -cmatch '/\.{0,2}/' -or
                ($raw -and $path -cnotmatch '\Aobjects/.+\.txt\z') -or
                (!$raw -and $path -cnotmatch '\Ascripts_mod(?:active|installed)/.+\.lua\z')) {
                $partial=$true
                continue
            }
            $location="$($source):$($path):$line"
            if ($locations.Contains($location)) { continue }
            if ($locations.Count -ge 8) { $partial=$true; break }
            $locations.Add($location)
        }
        if (!$locations.Count) { $partial=$true }
        $rows.Add([pscustomobject]@{
            prefix="F`t$code`t$subject`t$context`t$($refs -join ',')`t"
            locations=$locations
        })
    }

    # Reserve every row first. Within these field limits the header, package
    # rows and 128 findings with '-' always fit. Only the samples may overflow.
    $head="AWCR1`t$stamp`t{0}`t$($packages.Count)`t$($rows.Count)`n"
    $remaining=131072-($head -f 0).Length-$body.Length
    foreach ($row in $rows) { $remaining-=$row.prefix.Length+2 }
    foreach ($row in $rows) {
        $samples=$row.locations -join ','
        while ($samples.Length -gt $remaining+1) {
            $partial=$true
            $row.locations.RemoveAt($row.locations.Count-1)
            $samples=$row.locations -join ','
        }
        if (!$samples) { $samples='-' }
        $remaining-=$samples.Length-1
        [void]$body.Append("$($row.prefix)$samples`n")
    }
    ($head -f [int]$partial)+$body.ToString()
}
