# Advisory source review only. Never import, execute or rewrite the target mod.
function Get-AnvilHostReview([string]$Project) {
    $dir = Get-Item -LiteralPath $Project -Force
    Assert-AnvilPath $dir.FullName $true
    $entries = [Collections.Generic.List[object]]::new()
    $scripts = 0
    function Add-ReviewFile([IO.DirectoryInfo]$Base) {
        foreach ($item in Get-ChildItem -LiteralPath $Base.FullName -Force) {
            if ($item.Name -in '.git','.anvilweave') { continue }
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Cannot review linked path $($item.FullName)"
            }
            if ($item.PSIsContainer) { Add-ReviewFile $item }
            elseif ($item.Extension -in '.lua','.dll','.so','.dylib') { $item }
        }
    }
    $files = @(Add-ReviewFile $dir | Sort-Object FullName)
    # Match long brackets with the same number of "=" signs. Keep literal
    # module names for imports but never search prose for Lua identifiers.
    $lexer = [regex]::new(@'
(?xs)
(?<comment> -- \[(?<ceq>=*)\[ .*? (?:\]\k<ceq>\]|\z) | --[^\r\n]* )
| (?<string> \[(?<eq>=*)\[ (?<body>.*?) (?:\]\k<eq>\]|\z)
           | "(?<body> (?:\\.|[^"\\])* )"
           | '(?<body> (?:\\.|[^'\\])* )' )
| (?<word> [a-zA-Z_][a-zA-Z0-9_]* (?: \s* \. \s* [a-zA-Z_][a-zA-Z0-9_]* )* )
| (?<symbol> [^\s] )
'@)
    $suggestions = @{
        DFHack='Prefer a public AW method. Put unavoidable Lua dependencies in feature checks.'
        DF='Use an AW snapshot or event when available. Verify raw DF structures per release.'
        Native='Check binary versions separately. A Lua profile does not approve native code.'
        Internal='Use the public anvilweave entry point. Internal scripts can change.'
        Module='Review the imported DFHack module and keep a fallback for optional features.'
        Release='Review this fixed DFHack version. Retain native pins. Consider a profile for Lua.'
        Dynamic='Review dynamically loaded code and any additional dependencies separately.'
    }
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($dir.FullName.Length).TrimStart('\','/').Replace('\','/')
        if ($file.Extension -ne '.lua') {
            $entries.Add([pscustomobject]@{Path=$relative; Line=0; Kind='Native'; Symbol=$file.Name
                Count=1; Advice=$suggestions.Native})
            continue
        }
        $scripts++
        $source = [IO.File]::ReadAllText($file.FullName).Replace("`r`n","`n").Replace("`r","`n")
        $previous = ''
        $line = 1
        $pos = 0
        $index = @{}
        foreach ($token in $lexer.Matches($source)) {
            if ($token.Groups['comment'].Success) { continue }
            $kind = $null
            if ($token.Groups['word'].Success) {
                $symbol = $token.Value -replace '\s',''
                switch -CaseSensitive -Regex ($symbol) {
                    '^dfhack(\.|$)' { $kind='DFHack' }
                    '^df(\.|$)' { $kind='DF' }
                    '^(package\.loadlib|ffi)(\.|$)' { $kind='Native' }
                    '^(load|loadfile|dofile)$' { $kind='Dynamic' }
                }
                $previous = $symbol
            } elseif ($token.Groups['string'].Success) {
                $symbol = $token.Groups['body'].Value
                if ($previous -cin 'require','reqscript','dfhack.script_environment') {
                    if ($symbol -cmatch '^internal[./]anvilweave[./]') { $kind='Internal' }
                    elseif ($symbol -cmatch '^(plugins|gui|dfhack)([./]|$)') { $kind='Module' }
                    elseif ($symbol -ceq 'ffi') { $kind='Native' }
                }
                if ($symbol -cmatch '^(?:[<>=]*\d+\.\d+-r\d+[a-zA-Z0-9_.-]*\s*)+$') { $kind='Release' }
                $previous = ''
            } elseif ($token.Value -cne '(') { $previous = '' }
            if (!$kind) { continue }
            $key = "$kind/$symbol"
            if ($index.ContainsKey($key)) { $index[$key].Count++; continue }
            $line += [regex]::Matches($source.Substring($pos,$token.Index-$pos),"`n").Count
            $pos = $token.Index
            $row = [pscustomobject]@{Path=$relative; Line=$line; Kind=$kind; Symbol=$symbol
                Count=1; Advice=$suggestions[$kind]}
            $index[$key] = $row
            $entries.Add($row)
        }
    }
    [pscustomobject]@{
        Project=$dir.Name; Scripts=$scripts; Findings=$entries.ToArray()
        Note='Advisory only. Review aliases, generated code and unscanned dependencies manually.'
    }
}
