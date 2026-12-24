# Exit codes:
#   0  clean; in format mode also when PSSA_GO names no file, and the caller reports why,
#      or when a rule threw and was skipped ("NOTICE: ..." lines)
#   3  the PSScriptAnalyzer module is not installed
#   4  Invoke-Formatter or Invoke-ScriptAnalyzer threw ("PSSA_ERROR ..." lines)
#   6  the settings declare CustomRulePath (or could not be verified code-free)
#      and this settings-content state is unapproved ("PSSA_TRUST ..." line)

$mode = $args[0]
$targets = @($args | Select-Object -Skip 1)
$runDir = (Get-Location).ProviderPath

try {
    Import-Module PSScriptAnalyzer -ErrorAction Stop
} catch {
    exit 3
}

function exitTrust {
    param([string]$verdict)
    Write-Output "PSSA_TRUST $verdict"
    exit 6
}
try {
    $sd = Import-PowerShellDataFile -LiteralPath $env:PSSA_SETTINGS -ErrorAction Stop
} catch {
    $sd = $null
}
if (-not ($sd -is [hashtable])) { exitTrust UNVERIFIABLE }
$settingsDir = Split-Path -Parent $env:PSSA_SETTINGS
if ($sd.ContainsKey('CustomRulePath')) {
    $ruleFiles = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in @($sd['CustomRulePath'])) {
        if (-not ($entry -is [string]) -or [string]::IsNullOrWhiteSpace($entry)) {
            exitTrust UNVERIFIABLE
        }
        $resolvedPath = $entry
        if (-not [System.IO.Path]::IsPathRooted($resolvedPath)) {
            $resolvedPath = Join-Path $settingsDir $resolvedPath
        }
        if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) {
            $ruleFiles.Add((Convert-Path -LiteralPath $resolvedPath))
        } elseif (Test-Path -LiteralPath $resolvedPath -PathType Container) {
            foreach ($f in Get-ChildItem -LiteralPath $resolvedPath -Recurse -File -Force) {
                $ruleFiles.Add($f.FullName)
            }
        } else {
            exitTrust UNVERIFIABLE
        }
    }
    if ($ruleFiles.Count -gt 512) { exitTrust UNVERIFIABLE }
    $sq = [char]39
    $dq = [char]34
    $litPattern = "$sq([^$sq]+)$sq|$dq([^$dq]+)$dq"
    function expandKnownVars {
        param([string]$value, [string]$scriptRoot, [string]$commandPath)
        $out = [regex]::Replace(
            $value,
            "(?i)\`$(?:\{PSScriptRoot\}|PSScriptRoot(?![A-Za-z0-9_:]))",
            $scriptRoot.Replace("`$", "`$`$"))
        [regex]::Replace(
            $out,
            "(?i)\`$(?:\{PSCommandPath\}|PSCommandPath(?![A-Za-z0-9_:]))",
            $commandPath.Replace("`$", "`$`$"))
    }
    $loaders = @('Import-Module', 'ipmo', 'Add-Type', 'New-Module',
        'Import-PowerShellDataFile', 'Invoke-Command', 'Start-Job')
    $evaluators = @('Invoke-Expression', 'iex')
    $loadKinds = @(
        [System.Management.Automation.Language.UsingStatementKind]::Module,
        [System.Management.Automation.Language.UsingStatementKind]::Assembly)
    $seen = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    $allFiles = [System.Collections.Generic.List[string]]::new()
    $scanQueue = [System.Collections.Generic.Queue[string]]::new()
    foreach ($rf in $ruleFiles) {
        if ($seen.Add($rf)) { $allFiles.Add($rf); $scanQueue.Enqueue($rf) }
    }
    $scanned = 0
    while ($scanQueue.Count -gt 0) {
        $cur = $scanQueue.Dequeue()
        $scanned++
        if ($scanned -gt 256 -or $allFiles.Count -gt 512) { exitTrust UNVERIFIABLE }
        $curDir = Split-Path -Parent $cur
        try { $text = [System.IO.File]::ReadAllText($cur) } catch { exitTrust UNVERIFIABLE }
        $pending = [System.Collections.Generic.List[string]]::new()

        if ($cur -match '\.ps(m|d)?1$') {
            $perrs = $null
            $fileAst = [System.Management.Automation.Language.Parser]::ParseInput(
                $text, [ref]$null, [ref]$perrs)
            if ($null -eq $fileAst -or ($null -ne $perrs -and $perrs.Count -gt 0)) {
                exitTrust UNVERIFIABLE
            }
            $cmdAsts = $fileAst.FindAll({
                    param($n) $n -is [System.Management.Automation.Language.CommandAst]
                }, $true)
            foreach ($cmdAst in $cmdAsts) {
                $cmdName = $cmdAst.GetCommandName()
                $bareName = $cmdName
                if (-not [string]::IsNullOrEmpty($bareName)) {
                    $bareName = ($bareName -split '[\\/]')[-1]
                }
                if ($evaluators -contains $bareName) { exitTrust UNPINNABLE }
                $isLoad = $cmdAst.InvocationOperator -ne [System.Management.Automation.Language.TokenKind]::Unknown -or
                [string]::IsNullOrEmpty($cmdName) -or
                $loaders -contains $bareName
                if (-not $isLoad) { continue }
                if ($cmdAst.Parent -is [System.Management.Automation.Language.PipelineAst] -and
                    $cmdAst.Parent.PipelineElements.Count -gt 1 -and
                    -not [object]::ReferenceEquals($cmdAst.Parent.PipelineElements[0], $cmdAst)) {
                    exitTrust UNPINNABLE
                }
                foreach ($el in $cmdAst.CommandElements) {
                    if ($el -is [System.Management.Automation.Language.CommandParameterAst]) { continue }
                    if ($el -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        [void]$pending.Add($el.Value)
                        continue
                    }
                    if ($el -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { continue }
                    if ($el -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                        $target = expandKnownVars $el.Value $curDir -commandPath $cur
                        if (-not $target.Contains("`$")) {
                            [void]$pending.Add($target)
                            continue
                        }
                    }
                    exitTrust UNPINNABLE
                }
            }
            $usingAsts = $fileAst.FindAll({
                    param($n) $n -is [System.Management.Automation.Language.UsingStatementAst]
                }, $true)
            foreach ($useAst in $usingAsts) {
                if ($loadKinds -notcontains $useAst.UsingStatementKind) {
                    continue
                }
                if ($useAst.Name -is
                    [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    [void]$pending.Add($useAst.Name.Value)
                    continue
                }
                exitTrust UNPINNABLE
            }
        }
        foreach ($hit in [regex]::Matches($text, $litPattern)) {
            $lit = if ($hit.Groups[1].Success) { $hit.Groups[1].Value } else { $hit.Groups[2].Value }
            if ([string]::IsNullOrWhiteSpace($lit) -or $lit.Contains("`n")) { continue }
            [void]$pending.Add($lit)
            if ($lit.Contains("`$")) {
                $expanded = expandKnownVars $lit $curDir -commandPath $cur
                if ($expanded -ne $lit) { [void]$pending.Add($expanded) }
            }
        }
        $probed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($cand0 in $pending) {
            if ([string]::IsNullOrWhiteSpace($cand0) -or -not $probed.Add($cand0)) { continue }
            foreach ($baseDir in @($curDir, $settingsDir)) {
                $base = $cand0
                try {
                    if (-not [System.IO.Path]::IsPathRooted($base)) {
                        $base = Join-Path $baseDir $base
                    }
                } catch { continue }
                $cands = @($base)
                foreach ($ext in @('.psd1', '.psm1', '.ps1', '.dll')) {
                    $cands += "$base$ext"
                }
                try {
                    if (Test-Path -LiteralPath $base -PathType Container) {
                        $leaf = Split-Path -Leaf $base
                        foreach ($ext in @('.psd1', '.psm1')) {
                            $cands += (Join-Path $base "$leaf$ext")
                        }
                        $subs = Get-ChildItem -LiteralPath $base -Directory -Force -ErrorAction SilentlyContinue
                        foreach ($sub in $subs) {
                            foreach ($ext in @('.psd1', '.psm1')) {
                                $cands += (Join-Path $sub.FullName "$leaf$ext")
                            }
                        }
                    }
                } catch {
                    Write-Verbose "module folder $base not searched: $_"
                }
                foreach ($cand in $cands) {
                    try {
                        if (Test-Path -LiteralPath $cand -PathType Leaf) {
                            $full = Convert-Path -LiteralPath $cand
                            if ($seen.Add($full)) { $allFiles.Add($full); $scanQueue.Enqueue($full) }
                        }
                    } catch { continue }
                }
            }
        }
    }
    $manifest = [System.Text.StringBuilder]::new()
    [void]$manifest.AppendLine($env:PSSA_REPO_ROOT)
    $digestTargets = @($env:PSSA_SETTINGS) + (@($allFiles) | Sort-Object)
    foreach ($target in $digestTargets) {
        try {
            $h = (Get-FileHash -LiteralPath $target -Algorithm SHA256 -ErrorAction Stop).Hash
        } catch { exitTrust UNVERIFIABLE }
        [void]$manifest.AppendLine("$target`t$h")
    }
    if ([string]::IsNullOrEmpty($env:PSSA_STATE_BASE)) { exitTrust NOSTORE }
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            $sigBytes = $sha.ComputeHash(
                [System.Text.Encoding]::UTF8.GetBytes($manifest.ToString()))
        } finally {
            $sha.Dispose()
        }
        $signature = -join ($sigBytes | ForEach-Object { $_.ToString('x2') })
    } catch { exitTrust UNVERIFIABLE }
    $trustDir = Join-Path $env:PSSA_STATE_BASE -ChildPath 'trust-approvals' -AdditionalChildPath "pssa-$signature"
    if (-not (Test-Path -LiteralPath $trustDir -PathType Container)) {
        exitTrust "GATE pssa-$signature"
    }
}

$settings = $env:PSSA_SETTINGS

Set-Location -LiteralPath $settingsDir

function readSource {
    param([string]$file)
    $sr = $null
    try {
        $strictUtf8 = [System.Text.UTF8Encoding]::new($false, $true)
        $detectBom = $true
        $sr = [System.IO.StreamReader]::new($file, $strictUtf8, $detectBom)
        $text = $sr.ReadToEnd()
        return @{ Text = $text; Encoding = $sr.CurrentEncoding }
    } catch [System.Text.DecoderFallbackException] {
        return $null
    } finally {
        if ($sr) { $sr.Dispose() }
    }
}

function readRanges {
    if ([string]::IsNullOrEmpty($env:PSSA_RANGES)) { return $null }
    $byFile = @{}
    foreach ($row in [System.IO.File]::ReadAllLines($env:PSSA_RANGES)) {
        $cols = $row.Split("`t")
        if ($cols.Count -lt 3) { continue }
        if (-not $byFile.ContainsKey($cols[0])) {
            $byFile[$cols[0]] = [System.Collections.Generic.List[int[]]]::new()
        }
        $byFile[$cols[0]].Add(@([int]$cols[1], [int]$cols[2]))
    }
    $byFile
}

function topLevelSpans {
    param([string]$text, [int]$lineCount)
    $perrs = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$perrs)
    if ($null -eq $ast -or ($null -ne $perrs -and $perrs.Count -gt 0)) { return , @(, @(1, $lineCount)) }
    $units = [System.Collections.Generic.List[int[]]]::new()
    if ($ast.ParamBlock) { $units.Add(@($ast.ParamBlock.Extent.StartLineNumber, $ast.ParamBlock.Extent.EndLineNumber)) }
    foreach ($block in @($ast.DynamicParamBlock, $ast.BeginBlock, $ast.ProcessBlock, $ast.EndBlock, $ast.CleanBlock)) {
        if ($null -eq $block) { continue }
        if (-not $block.Unnamed) {
            $units.Add(@($block.Extent.StartLineNumber, $block.Extent.EndLineNumber))
            continue
        }
        foreach ($st in $block.Statements) { $units.Add(@($st.Extent.StartLineNumber, $st.Extent.EndLineNumber)) }
    }
    $sorted = @($units | Sort-Object { $_[0] })
    $spans = [System.Collections.Generic.List[int[]]]::new()
    foreach ($u in $sorted) {
        if ($spans.Count -gt 0 -and $u[0] -le $spans[$spans.Count - 1][1]) {
            $last = $spans[$spans.Count - 1]
            $last[1] = [Math]::Max($last[1], $u[1])
        } else {
            $spans.Add(@($u[0], $u[1]))
        }
    }
    , $spans.ToArray()
}

function changedUnits {
    param($spans, $ranges, [int]$lineCount)
    $sorted = @($ranges | Sort-Object { $_[0] })
    $units = [System.Collections.Generic.List[hashtable]]::new()
    $from = 0
    foreach ($span in $spans) {
        $s = $span[0]
        $e = [Math]::Min($span[1], $lineCount)
        while ($from -lt $sorted.Count -and $sorted[$from][1] -lt $s) { $from++ }
        if ($from -ge $sorted.Count) { break }
        $r = $sorted[$from]
        if ($r[0] -gt $e) { continue }
        if ($units.Count -gt 0) {
            $last = $units[$units.Count - 1]
            if ($r[0] -le $last.Start -and $r[1] -ge $e) {
                $last.End = $e
                continue
            }
        }
        $inside = [System.Collections.Generic.List[int[]]]::new()
        for ($i = $from; $i -lt $sorted.Count -and $sorted[$i][0] -le $e; $i++) {
            if ($sorted[$i][1] -ge $s) { $inside.Insert(0, $sorted[$i]) }
        }
        $units.Add(@{ Start = $s; End = $e; Ranges = $inside; Text = ''; Clean = $false })
    }
    , $units
}

function markClean {
    param($units)
    $calls = 0
    foreach ($u in $units) { $calls += $u.Ranges.Count }
    if ($calls -lt 2) { return }
    $mark = '#psf-' + [guid]::NewGuid().ToString('N')
    $joined = [System.Text.StringBuilder]::new()
    foreach ($u in $units) {
        [void]$joined.Append("$mark`n").Append($u.Text)
        if (-not $u.Text.EndsWith("`n")) { [void]$joined.Append("`n") }
    }
    $perrs = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($joined.ToString(), [ref]$null, [ref]$perrs)
    if ($perrs.Count -gt 0) { return }
    try {
        $out = Invoke-Formatter -ScriptDefinition $joined.ToString() -Settings $settings
    } catch {
        return
    }
    $parts = [regex]::Split($out, "(?m)^$mark\r?\n")
    if ($parts.Count -ne $units.Count + 1) { return }
    for ($i = 0; $i -lt $units.Count; $i++) {
        $units[$i].Clean = $parts[$i + 1].TrimEnd("`r", "`n") -ceq $units[$i].Text.TrimEnd("`r", "`n")
    }
}

# outside-limit: Invoke-Formatter's own rule order, and its range end column never shrinks between rules:
# https://github.com/PowerShell/PSScriptAnalyzer/blob/1.25.0/Engine/Formatter.cs#L38-L71
$formatRules = @(
    'PSPlaceCloseBrace', 'PSPlaceOpenBrace', 'PSUseConsistentWhitespace', 'PSUseConsistentIndentation',
    'PSAlignAssignmentStatement', 'PSUseCorrectCasing', 'PSAvoidUsingCmdletAliases',
    'PSAvoidUsingDoubleQuotesForConstantString', 'PSAvoidSemicolonsAsLineTerminators',
    'PSAvoidExclaimOperator', 'PSAvoidTrailingWhitespace'
)
$repeatRules = @('PSUseConsistentWhitespace', 'PSAvoidUsingCmdletAliases', 'PSAvoidExclaimOperator')

function formatLines {
    param([string]$text, [int]$first, [int]$last, $with)
    $lines = [regex]::Split($text, '\r?\n')
    $last = [Math]::Min($last, $lines.Count)
    Invoke-Formatter -ScriptDefinition $text -Settings $with -Range @($first, 1, $last, ($lines[$last - 1].Length + 1))
}

function lastLineLength {
    param([string]$text, [int]$last)
    $lines = [regex]::Split($text, '\r?\n')
    if ($last -lt 1 -or $last -gt $lines.Count) { return -1 }
    $lines[$last - 1].Length
}

$stuckRules = [System.Collections.Generic.SortedSet[string]]::new()

function isStuckRule {
    param($err)
    $err.Exception -is [System.InvalidOperationException] -and $err.FullyQualifiedErrorId -like 'FIX_ERROR,*'
}

function formatRange {
    param([string]$text, [int]$first, [int]$last)
    $caughtStuck = $null
    try {
        $out = formatLines $text $first -last $last -with $settings
        $outLast = $last + [regex]::Matches($out, '\n').Count - [regex]::Matches($text, '\n').Count
        if ((lastLineLength $out $outLast) -le (lastLineLength $text $last)) { return $out }
    } catch [System.ArgumentException] { if ($_.Exception.ParamName -ne 'range') { throw } }
    catch [System.InvalidOperationException] {
        if (-not (isStuckRule $_)) { throw }
        $caughtStuck = $_
    }
    $ranRule = $false
    $stuckHere = $false
    foreach ($rule in $formatRules) {
        if (-not $sd['Rules'] -or -not $sd['Rules'].ContainsKey($rule)) { continue }
        $ranRule = $true
        for ($pass = 0; $pass -lt 20; $pass++) {
            $length = lastLineLength $text $last
            $only = @{ IncludeRules = @($rule); Rules = @{ $rule = $sd['Rules'][$rule] } }
            try { $out = formatLines $text $first -last $last -with $only }
            catch [System.InvalidOperationException] {
                if (-not (isStuckRule $_)) { throw }
                [void]$stuckRules.Add($rule)
                $stuckHere = $true
                break
            }
            $last += [regex]::Matches($out, '\n').Count - [regex]::Matches($text, '\n').Count
            $text = $out
            if ($rule -notin $repeatRules -or (lastLineLength $text $last) -le $length) { break }
        }
    }
    $hasUnlistedRules = $sd.ContainsKey('IncludeRules') -or
    ($sd.ContainsKey('IncludeDefaultRules') -and $sd['IncludeDefaultRules'])
    if ($null -ne $caughtStuck -and (-not $ranRule -or (-not $stuckHere -and $hasUnlistedRules))) {
        throw $caughtStuck
    }
    $text
}

function formatRanges {
    param([string]$text, $ranges)
    $lines = [System.Collections.Generic.List[string]]::new([regex]::Split($text, "(?<=`n)"))
    if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') { $lines.RemoveAt($lines.Count - 1) }
    if ($lines.Count -eq 0) { return $text }
    $units = changedUnits (topLevelSpans $text $lines.Count) $ranges -lineCount $lines.Count
    foreach ($u in $units) { $u.Text = -join $lines.GetRange($u.Start - 1, $u.End - $u.Start + 1) }
    markClean $units
    for ($i = $units.Count - 1; $i -ge 0; $i--) {
        if ($units[$i].Clean) { continue }
        $s = $units[$i].Start
        $e = $units[$i].End
        $snippet = $units[$i].Text
        $out = $snippet
        foreach ($r in $units[$i].Ranges) {
            $first = [Math]::Max($r[0], $s) - $s + 1
            $last = [Math]::Min($r[1], $e) - $s + 1
            $out = formatRange $out $first -last $last
        }
        if ($out -ceq $snippet) { continue }
        $eol = [regex]::Match($snippet, '\r?\n$').Value
        if ($eol -and -not $out.EndsWith("`n")) { $out += $eol }
        $lines.RemoveRange($s - 1, $e - $s + 1)
        $lines.Insert($s - 1, $out)
    }
    -join $lines
}

function narrowNativePath {
    param($files)
    if ([string]::IsNullOrEmpty($env:PSSA_RANGES) -or $sd.ContainsKey('CustomRulePath')) { return }
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($t in $files) {
        $src = readSource $t.File
        if ($null -eq $src) { continue }
        foreach ($text in $src.Text, $src.Text.Replace('`', '')) {
            $names.UnionWith([string[]]@([regex]::Matches($text, '[\w.+-]+').Value))
        }
    }
    $native = Join-Path (Split-Path -Parent $env:PSSA_RANGES) "native-$PID"
    [void][System.IO.Directory]::CreateDirectory($native)
    foreach ($dir in $env:PATH.Split([System.IO.Path]::PathSeparator)) {
        if (-not [System.IO.Directory]::Exists($dir)) { continue }
        foreach ($file in [System.IO.Directory]::EnumerateFiles($dir)) {
            $leaf = [System.IO.Path]::GetFileName($file)
            $bare = $leaf -replace '^Get-', ''
            if (-not $names.Contains($leaf) -and -not $names.Contains($bare) -and
                -not $names.Contains([System.IO.Path]::GetFileNameWithoutExtension($leaf)) -and
                -not $names.Contains([System.IO.Path]::GetFileNameWithoutExtension($bare))) { continue }
            $stub = Join-Path $native $leaf
            if ([System.IO.File]::Exists($stub) -or -not [System.IO.File]::Exists($file)) { continue }
            [System.IO.File]::WriteAllText($stub, '')
            if (-not $IsWindows) {
                [System.IO.File]::SetUnixFileMode($stub, [System.IO.File]::GetUnixFileMode($file) -band 0x1FF)
            }
        }
    }
    $env:PATH = $native
}

function formatFile {
    param([string]$file)
    $src = readSource $file
    if ($null -eq $src) { return }
    $addEol = $true
    if ($null -eq $rangesByFile) {
        $formatted = Invoke-Formatter -ScriptDefinition $src.Text -Settings $settings
    } else {
        $rel = [System.IO.Path]::GetRelativePath($env:PSSA_REPO_ROOT, $file).Replace('\', '/')
        if (-not $rangesByFile.ContainsKey($rel)) { return }
        $ranges = $rangesByFile[$rel]
        $formatted = formatRanges $src.Text $ranges
        if (-not $src.Text.EndsWith("`n")) {
            $last = ([regex]::Matches($src.Text, "`n")).Count + 1
            $addEol = @($ranges | Where-Object { $_[0] -le $last -and $_[1] -ge $last }).Count -gt 0
        }
    }
    $changedEvenInCaseOnly = $formatted -cne $src.Text
    if ($changedEvenInCaseOnly) {
        if ($addEol -and -not $formatted.EndsWith("`n")) {
            $formatted += "`n"
        }
        [System.IO.File]::WriteAllText($file, $formatted, $src.Encoding)
    }
}

function analysisPasses {
    param([string]$text)
    if (-not $text.Contains('Export-ModuleMember', [System.StringComparison]::OrdinalIgnoreCase)) {
        return @{ Settings = $settings }
    }
    $exportReadersUnsafeInParallel = 'PSReservedCmdletChar', 'PSProvideCommentHelp'
    @{ Settings = $settings; ExcludeRule = $exportReadersUnsafeInParallel }
    foreach ($rule in $exportReadersUnsafeInParallel) {
        if (-not $sd['IncludeRules'] -or ($sd['IncludeRules'] | Where-Object { $rule -like $_ })) {
            $alone = $sd.Clone()
            $alone['IncludeRules'] = @($rule)
            @{ Settings = $alone }
        }
    }
}

function lintFile {
    param([string]$file, [string]$rel)
    $source = readSource $file
    if ($null -eq $source) { return }
    $pathNotWildcard = [System.Management.Automation.WildcardPattern]::Escape($file)
    $records = foreach ($pass in analysisPasses $source.Text) {
        Invoke-ScriptAnalyzer -Path $pathNotWildcard @pass -ErrorVariable failures -ErrorAction SilentlyContinue
        if ($failures) { throw $failures[0] }
    }
    $records | ForEach-Object {
        $text = ($_.Message -replace '\s+', ' ').Trim()
        "${rel}:$($_.Line): [$($_.Severity)] $($_.RuleName): $text"
    } | Select-Object -Unique
}

function errorLine {
    param([string]$rel, $err)
    $oneLine = ($err.Exception.Message -replace '\s+', ' ').Trim()
    "PSSA_ERROR ${rel}: $oneLine"
}

$files = [System.Collections.Generic.List[object]]::new()
foreach ($rel in $targets) {
    if ([string]::IsNullOrWhiteSpace($rel)) { continue }
    $file = $rel
    if (-not [System.IO.Path]::IsPathRooted($file)) { $file = Join-Path $runDir $rel }
    $files.Add(@{ Rel = $rel; File = $file })
}

if ($mode -eq 'format') {
    if ($env:PSSA_GO) {
        $null = [Console]::In.ReadLine()
        if (-not (Test-Path -LiteralPath $env:PSSA_GO -PathType Leaf)) { exit 0 }
    }
    $env:PSModulePath = Join-Path $PSHOME 'Modules'
    $rangesByFile = readRanges
    try { narrowNativePath $files } catch { Write-Verbose "PATH left as it is: $_" }
    $formatFailed = $false
    foreach ($t in $files) {
        try {
            $stuckRules.Clear()
            formatFile $t.File
            foreach ($rule in $stuckRules) {
                $notice = "NOTICE: $($t.Rel): PSScriptAnalyzer failed on $rule for lines this commit adds, " +
                'so that rule did not finish there.'
                Write-Output $notice
            }
        } catch {
            Write-Output (errorLine $t.Rel $_)
            $formatFailed = $true
        }
    }
    if ($formatFailed) { exit 4 }
    exit 0
}

$lintLines = [System.Collections.Generic.List[string]]::new()
$lintFailed = $false
foreach ($t in $files) {
    try {
        foreach ($line in @(lintFile $t.File $t.Rel)) { $lintLines.Add($line) }
    } catch {
        $lintLines.Add((errorLine $t.Rel $_))
        $lintFailed = $true
    }
}
$lintLines
if ($lintFailed) { exit 4 }
if ($lintLines.Count -gt 0) { exit 1 }
exit 0
