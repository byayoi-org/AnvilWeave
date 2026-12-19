# Offline comparison of explicit local DF package directories. Only the SDK's
# own parsers are imported. No code from the inspected packages is loaded.
[CmdletBinding(DefaultParameterSetName='object')]
param(
    [Parameter(Mandatory,Position=0)][ValidateCount(1,64)][string[]]$Path,
    [Parameter(ParameterSetName='json')][switch]$Json,
    [Parameter(ParameterSetName='game')][switch]$GameReport,
    [Parameter(ParameterSetName='summary')][switch]$Summary
)
$ErrorActionPreference='Stop'
$utf8=[Text.UTF8Encoding]::new($false,$true)
$files=[Collections.Generic.List[object]]::new()
$findings=[Collections.Generic.List[object]]::new()
$packages=[Collections.Generic.List[object]]::new()
$roots=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$ids=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$exactCommands=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$commands=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)
$budget=@{entries=16384;bytes=8MB;raw=16MB}
. (Join-Path $PSScriptRoot 'RawReview.ps1')
. (Join-Path $PSScriptRoot 'BindingReview.ps1')
$rawState=New-RawReview
$bindingState=New-BindingReview
$advice=@{
    raw_duplicate='Check whether both packages load in the same world. Compare the RAW definitions at the listed lines before enabling both.'
    raw_unknown='Check the object type and definition boundaries manually.'
    raw_encoding='Only ASCII tokens were inspected. Verify the original encoding before comparing content.'
    raw_limit='Review the skipped RAW definitions in smaller package sets.'
    state_callback_collision='Give each mod its own state callback key. Check whether one assignment intentionally replaces the other.'
    keybinding_overlap='Check both targets and their focus in game. Rebind one action or narrow the context if needed.'
    binding_limit='Review skipped registrations in smaller files or package sets.'
    binding_unknown='Review malformed or dynamic registrations manually.'
    duplicate_id='Compare the info.txt IDs and check which copy DF selected.'
    multiple_versions='Check the installed build and save requirements before choosing a version.'
    entry_collision='Check the selected script with anvilweave discover or script-info in the actual game.'
    entry_case_collision='Check filename case and resolution on the target platform.'
    host_version_check='Review the comparison and the fallback branch with the author. Keep version guards intact.'
    native_file='Check native compatibility and installation separately.'
    metadata_unknown='Verify the missing or ambiguous info.txt fields manually.'
    invalid_entry='Verify the script name in DFHack.'
    source_limit='Review skipped files separately or scan fewer packages.'
    source_unknown='Check the file encoding and syntax manually.'
}
function Add-ReviewFinding($Code,[int[]]$Sources,$Evidence) {
    if ($findings.Count -ge 2048) { throw 'Too many findings. Review smaller sets.' }
    $level=if ($Code -eq 'raw_duplicate' -and $Evidence.content -eq 'unknown') { 'unknown' }
        elseif ($Code -eq 'entry_collision' -and $Sources.Count -eq 1) { 'info' }
        elseif ($Code -in 'raw_unknown','raw_limit','raw_encoding','source_limit','source_unknown','invalid_entry',
        'metadata_unknown','binding_unknown','binding_limit') { 'unknown' }
        elseif ($Code -in 'duplicate_id','multiple_versions','entry_collision','state_callback_collision','keybinding_overlap' -or
                ($Code -eq 'raw_duplicate' -and $Evidence.content -eq 'different')) { 'review' }
        else { 'info' }
    $findings.Add([pscustomobject]@{code=$Code;packages=$Sources;evidence=$Evidence;advice=$advice[$Code];level=$level})
}
function Add-ReviewGap($Pkg,$Code,$File) {
    $Pkg.partial=$true
    Add-ReviewFinding $Code $Pkg.ref $File
}
function Add-ReviewGroup($Index,[string]$Key,$Row) {
    if (!$Index.ContainsKey($Key)) { $Index[$Key]=[Collections.Generic.List[object]]::new() }
    $Index[$Key].Add($Row)
}
function Test-ReviewLink($Item) {
    if (($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $Item.LinkType) {
        throw 'Linked paths are not supported. Review ordinary local copies.'
    }
}
# Visit only explicit package roots. Never open native files.
function Add-ReviewDirectory($Directory,$Pkg,$Prefix,$Depth) {
    if ($Depth -gt 16) { throw 'Package tree exceeds the depth limit.' }
    foreach ($child in $Directory.EnumerateFileSystemInfos()) {
        if (--$budget.entries -lt 0) { throw 'Package trees exceed the entry limit.' }
        Test-ReviewLink $child
        if ($child.Name -in '.git','.anvilweave') { continue }
        if ($child.Name -match '[\x00-\x1f\x7f\\:]') { throw 'Invalid package path.' }
        $rel=$Prefix+$child.Name
        if ($child -is [IO.DirectoryInfo]) {
            Add-ReviewDirectory $child $Pkg ($rel+'/') ($Depth+1)
        } elseif ($rel -ceq 'info.txt' -or $rel -cmatch '^objects/[^/]+\.txt$' -or
                  $rel -cmatch '^scripts_mod(installed|active)/.*\.lua$' -or
                  $child.Extension -in '.dll','.dylib','.so') {
            $files.Add([pscustomobject]@{file=$child;relative=$rel;package=$Pkg})
        }
    }
}
foreach ($inputPath in $Path) {
    if ([string]::IsNullOrWhiteSpace($inputPath) -or $inputPath -match '^[\\/]{2}|::|[\x00-\x1f\x7f]') {
        throw 'Specify an explicit local package directory.'
    }
    $provider=$drive=$null
    $resolved=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($inputPath,[ref]$provider,[ref]$drive)
    if ($provider.Name -ne 'FileSystem' -or $resolved -match '^[\\/]{2}' -or $drive.DisplayRoot -match '^[\\/]{2}') {
        throw 'Expected a local filesystem directory.'
    }
    $dir=[IO.DirectoryInfo]::new($resolved)
    if (!$dir.Parent -or !$dir.Exists -or !$roots.Add($dir.FullName.TrimEnd('\','/'))) {
        throw 'Specify each existing package directory once. Files and volume roots are not packages.'
    }
    for ($p=$dir; $p; $p=$p.Parent) { Test-ReviewLink $p }
    $pkg=[pscustomobject]@{
        ref=$packages.Count+1;folder=$dir.Name;id=$null;displayedVersion=$null;numericVersion=$null
        rawFiles=0;rawDefinitions=0;bindings=0
        scripts=0;entries=[Collections.Generic.List[object]]::new();partial=$false
    }
    $packages.Add($pkg)
    Add-ReviewDirectory $dir $pkg '' 0
}

function Read-ReviewFile($Record,[switch]$Raw) {
    $f=$Record.file
    $f.Refresh()
    Test-ReviewLink $f
    $pool=if ($Raw) { 'raw' } else { 'bytes' }
    $limit=if ($Raw) { 1MB } else { 65536 }
    if ($f.Length -gt $limit -or $f.Length -gt $budget[$pool]) {
        $gap=if ($Raw) { 'raw_limit' } else { 'source_limit' }
        Add-ReviewGap $Record.package $gap $Record.relative
        return
    }
    if (!$f.Length) {
        Add-ReviewGap $Record.package source_unknown $Record.relative
        return
    }
    # Never read the rest of an unexpectedly growing file.
    $bytes=[byte[]]::new($f.Length)
    $stream=$f.Open([IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $pos=0
        while ($pos -lt $bytes.Length) {
            $n=$stream.Read($bytes,$pos,$bytes.Length-$pos)
            if (!$n) { throw 'Package changed during review.' }
            $pos+=$n
        }
        if ($stream.Length -ne $bytes.Length) { throw 'Package changed during review.' }
    } finally { $stream.Dispose() }
    $budget[$pool]-=$bytes.Length
    try { $text=$utf8.GetString($bytes).TrimStart([char]0xfeff) }
    catch [Text.DecoderFallbackException] {
        if (!$Raw) { Add-ReviewGap $Record.package source_unknown $Record.relative; return }
        Add-ReviewGap $Record.package raw_encoding $Record.relative
        $text=[Text.Encoding]::Latin1.GetString($bytes) -creplace '[^\x00-\x7f]',[char]0xfffd
    }
    if ($text -match '[\x00-\x08\x0e-\x1f]') { Add-ReviewGap $Record.package source_unknown $Record.relative;return }
    [pscustomobject]@{text=$text;bytes=$bytes}
}
function Read-PackageInfo($Record) {
    $pkg=$Record.package
    $data=Read-ReviewFile $Record
    if (!$data) { return }
    foreach ($field in 'ID','NUMERIC_VERSION','DISPLAYED_VERSION') {
        $values=[regex]::Matches($data.text,"(?m)^[ \t]*\[$($field):([^\]\r\n]*)\][ \t]*\r?$")
        if (!$values.Count -and $field -ne 'ID') { continue }
        if ($values.Count -ne 1) { Add-ReviewGap $pkg metadata_unknown $field;continue }
        $v=$values[0].Groups[1].Value
        if ([string]::IsNullOrWhiteSpace($v) -or $utf8.GetByteCount($v) -gt 255 -or $v -match '[/\\:\p{Cc}\[]') {
            Add-ReviewGap $pkg metadata_unknown $field
        } elseif ($field -eq 'ID') {
            $pkg.id=$v
            Add-ReviewGroup $ids $v $pkg
        } elseif ($field -eq 'DISPLAYED_VERSION') { $pkg.displayedVersion=$v }
        elseif ($v -cmatch '^\d+$' -and $null -ne ($v -as [int])) { $pkg.numericVersion=[int]$v }
        else { Add-ReviewGap $pkg metadata_unknown $field }
    }
}
# Keep positions intact but hide comments and strings. Only properly closed
# short literals containing a release number can participate in a comparison.
$timeout=[TimeSpan]::FromMilliseconds(500)
$mask=[regex]::new(@'
(?sx)
    (?<comment> -- \[(?<eq>=*)\[ .*? (?:\]\k<eq>\] | (?<bad>\z)) | --[^\r\n]* )
  | \[(?<tag>=*)\[ .*? (?:\]\k<tag>\] | (?<bad>\z))
  | "(?<body> (?:\\.|[^"\\])* ) (?: " | (?<bad>\z))
  | '(?<body> (?:\\.|[^'\\])* ) (?: ' | (?<bad>\z))
'@,[Text.RegularExpressions.RegexOptions]::None,$timeout)
$getter='dfhack\s*\.\s*(?<api>getDFHackVersion|getDFVersion)\s*\(\s*\)'
$version='\x01(?<release>\d+\.\d+(?:-r\d+)?|v0\.\d+\.\d+ win64 STEAM)\x01'
$operator='\s*(?<op>==|~=)\s*'
$comparison=[regex]::new("(?<direct>\b$getter$operator$version)|$version$operator$getter",[Text.RegularExpressions.RegexOptions]::None,$timeout)
function Read-HostComparison($Record,$Text) {
    if ($Text -cnotmatch 'getDF(?:Hack)?Version') { return }
    $result=@{bad=$false}
    $masked=$mask.Replace($Text,[Text.RegularExpressions.MatchEvaluator]{
        param($m)
        if ($m.Groups['bad'].Success) { $result.bad=$true }
        if ($m.Groups['comment'].Success) { return ' '*$m.Length }
        if ($m.Groups['body'].Value -cmatch '\A(?:\d+\.\d+(?:-r\d+)?|v0\.\d+\.\d+ win64 STEAM)\z') {
            return [char]1+$m.Groups['body'].Value+[char]1
        }
        return '?'*$m.Length
    })
    if ($result.bad) { Add-ReviewGap $Record.package source_unknown $Record.relative;return }
    $pos=0
    $line=1
    foreach ($m in $comparison.Matches($masked)) {
        $api=$m.Groups['api'].Value
        $release=$m.Groups['release'].Value
        if (($api -ceq 'getDFHackVersion') -ne $release.Contains('-r')) { continue }
        # Exclude concatenated constants, namespaced getters and value suffixes.
        if ($masked.Substring(0,$m.Index) -match '[.:+\-*/%^#]\s*\z' -or
            $masked.Substring($m.Index+$m.Length) -match '^\s*[.:+\-*/%^\[(]') { continue }
        $line+=[regex]::Matches($Text.Substring($pos,$m.Index-$pos),'\r\n|\n|\r').Count
        $pos=$m.Index
        Add-ReviewFinding host_version_check $Record.package.ref ([pscustomobject]@{
            path=$Record.relative;line=$line;api=$api;operator=$m.Groups['op'].Value;literal=$release
        })
    }
}
foreach ($record in ($files | Sort-Object @{Expression={$_.relative -cne 'info.txt'}},relative)) {
    $pkg=$record.package
    $rel=$record.relative
    if ($rel -ceq 'info.txt') { Read-PackageInfo $record;continue }
    if ($rel -cmatch '^objects/[^/]+\.txt$') {
        $pkg.rawFiles++
        $source=Read-ReviewFile $record -Raw
        if ($source) {
            try { Read-RawDefinitions $rawState $record $source.text }
            catch [Text.RegularExpressions.RegexMatchTimeoutException] { Add-ReviewGap $pkg raw_unknown $rel }
        }
        continue
    }
    if ($record.file.Extension -ne '.lua') {
        Add-ReviewFinding native_file $pkg.ref $rel
        continue
    }
    $source=Read-ReviewFile $record
    if ($rel -cmatch '^scripts_mod(installed|active)/([^/]*)\.lua$') {
        $scope,$name=$Matches[1],$Matches[2]
        if ([string]::IsNullOrWhiteSpace($name) -or $name -in '.','..' -or $utf8.GetByteCount($name) -gt 255) {
            Add-ReviewGap $pkg invalid_entry $rel
        } else {
            $hash=$null
            if ($source) {
                $sha=[Security.Cryptography.SHA256]::Create()
                try { $hash=[BitConverter]::ToString($sha.ComputeHash($source.bytes)).Replace('-','').ToLowerInvariant() }
                finally { $sha.Dispose() }
            }
            $entry=[pscustomobject]@{package=$pkg.ref;name=$name;scope=$scope;sha256=$hash;selected=$null}
            $pkg.entries.Add($entry)
            Add-ReviewGroup $exactCommands $name $entry
            Add-ReviewGroup $commands $name $entry
        }
    }
    if (!$source) { continue }
    $pkg.scripts++
    try { Read-LuaBindings $bindingState $record $source.text }
    catch [Text.RegularExpressions.RegexMatchTimeoutException] { Add-ReviewGap $pkg binding_unknown $rel }
    try { Read-HostComparison $record $source.text }
    catch [Text.RegularExpressions.RegexMatchTimeoutException] { Add-ReviewGap $pkg source_unknown $rel }
}
Complete-RawReview $rawState
Complete-BindingReview $bindingState
foreach ($pkg in $packages) {
    if (!$pkg.id -and !$pkg.partial) { Add-ReviewGap $pkg metadata_unknown 'info.txt' }
}
foreach ($id in ($ids.get_Keys() | Sort-Object -CaseSensitive)) {
    $group=$ids[$id]
    if ($group.Count -lt 2) { continue }
    Add-ReviewFinding duplicate_id $group.ref $id
    foreach ($field in 'numericVersion','displayedVersion') {
        $known=@($group | ForEach-Object { $_.$field } | Where-Object { $null -ne $_ } | Sort-Object -Unique -CaseSensitive)
        if ($known.Count -ge 2) {
            Add-ReviewFinding multiple_versions $group.ref ([pscustomobject]@{id=$id;field=$field;values=$known})
            break
        }
    }
}
foreach ($index in $exactCommands,$commands) {
    foreach ($name in ($index.get_Keys() | Sort-Object -CaseSensitive)) {
        $group=$index[$name]
        if ($group.Count -lt 2) { continue }
        $code='entry_collision'
        if ($index -eq $commands) {
            if ($exactCommands[$name].Count -eq $group.Count) { continue }
            $code='entry_case_collision'
        }
        $sources=@($group | ForEach-Object package | Sort-Object -Unique)
        Add-ReviewFinding $code $sources $group.ToArray()
    }
}
$report=[pscustomobject]@{
    format='aw-package-review/1';scope='offline_static';compatibility='unknown'
    partial=($packages.partial -contains $true)
    packages=$packages.ToArray();findings=$findings.ToArray()
}
# Short player-facing view. Keep line references and the package numbers
# from the object report. Never interpolate values as commands or markup.
function Format-ReviewSummary($Report) {
    $lines=[Collections.Generic.List[string]]::new()
    $groups=@{review='需核对';unknown='待确认';info='参考'}
    $coverage=if ($Report.partial) { '部分内容未能检查' } else { '已完成可识别范围内的检查' }
    $lines.Add("只读对照  ·  $($Report.packages.Count) 个模组包  ·  $coverage")
    foreach ($pkg in $Report.packages) {
        $id=if ($pkg.id) { $pkg.id } else { '未知 ID' }
        $build=if ($null -ne $pkg.numericVersion) { " #$($pkg.numericVersion)" } else { '' }
        $lines.Add("[$($pkg.ref)] $id$build  ·  RAW 定义 $($pkg.rawDefinitions)  ·  Lua 脚本 $($pkg.scripts)  ·  回调和按键 $($pkg.bindings)")
    }
    if (!$Report.findings.Count) { $lines.Add('已检查的内容中没有发现需提示的项目。') }
    foreach ($level in 'review','unknown','info') {
        foreach ($f in $Report.findings) {
            if ($f.level -ne $level) { continue }
            $e=$f.evidence
            $refs=($f.packages | ForEach-Object { "[$_]" }) -join ' '
            $locations=@()
            $msg=switch ($f.code) {
                raw_duplicate {
                    $locations=@($e.definitions | ForEach-Object { "[$($_.package)] $($_.path)  第 $($_.line) 行" })
                    $tip=switch ($e.content) {
                        'same' { '文本一致，核对是否有意共用。' }
                        'different' { '文本不同，请核对同一世界是否启用了两份定义，向作者确认合并方式。' }
                        default { '无法比较完整文本，请人工核对原文件。' }
                    }
                    "重复 RAW 定义  $($e.object) / $($e.token) / $($e.id)  ·  $tip"
                }
                { $_ -in 'state_callback_collision','keybinding_overlap' } {
                    $locations=@($e.sites | ForEach-Object { "[$($_.package)] $($_.file)  第 $($_.line) 行" })
                    if ($f.code -eq 'state_callback_collision') {
                        "同名状态回调  $($e.key)  ·  后写入的函数可能替换前一个。请作者给回调键加上各自的模组 ID。"
                    } else {
                        "快捷键可能重叠  $($e.key) @ $($e.focus)  ·  在对应界面核对两个操作，必要时改绑其中一个。"
                    }
                }
                duplicate_id { "同名模组包  $e  ·  用 anvilweave discover 核实当前选中的包。" }
                multiple_versions { "存在多个版本  $($e.id)  $($e.values -join ' / ')  ·  核对当前存档要求和实际安装版本。" }
                { $_ -in 'entry_collision','entry_case_collision' } {
                    $names=($e | ForEach-Object { "$($_.scope)/$($_.name)" } | Sort-Object -Unique -CaseSensitive) -join '  /  '
                    "入口名称可能重叠  $names  ·  用 anvilweave conflicts 核实实际搜索结果。"
                }
                host_version_check { "固定版本比较  $($e.path) 第 $($e.line) 行  $($e.literal)  ·  核对备用路径，保留版本保护。" }
                native_file { "原生文件  $e  ·  请单独核查适用平台和宿主版本。" }
                raw_encoding { "只检查了 ASCII 标记  $e  ·  请核对文件编码和原始定义。" }
                { $_ -in 'raw_limit','source_limit','binding_limit' } { "超出检查上限  $e  ·  分批检查，单个大文件请人工核对。" }
                binding_unknown { "无法确认回调或按键  $e  ·  请检查动态表达式及调用方式。" }
                raw_unknown { "无法确认 RAW 定义范围  $e  ·  请检查对象类别及标记。" }
                default { "信息不完整  $e  ·  请核对文件、编码和字段。" }
            }
            $lines.Add("【$($groups[$level])】 $refs  $msg")
            foreach ($loc in $locations) { $lines.Add("    $loc") }
        }
    }
    $lines.Add('目录顺序不代表游戏加载顺序。实际兼容性仍需在测试世界验证。')
    ($lines | ForEach-Object { $_ -replace '[\p{Cc}\p{Cf}]','?' }) -join [Environment]::NewLine
}

if ($GameReport) {
    . (Join-Path $PSScriptRoot 'CenterReport.ps1')
    ConvertTo-CenterReport $report
}
elseif ($Summary) { Format-ReviewSummary $report }
elseif ($Json) { $report | ConvertTo-Json -Depth 8 -Compress }
else { $report }
