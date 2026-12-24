#Requires -Version 7.4
[CmdletBinding()]
param(
    [switch]$Human,
    [long]$TaskOutputWarnBytes = 1GB,
    [int]$BudgetSeconds = 60,
    [int]$TaskOutputBudgetSeconds = 20
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\Write-HealthResult.ps1')

$taskOutputTopCount = 5

function Resolve-ClaudeTempRoot {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $bases = @(
        @{ Base = $env:CLAUDE_CODE_TMPDIR; Child = 'claude'; Source = 'CLAUDE_CODE_TMPDIR/claude' }
        @{ Base = $env:TEMP; Child = 'claude'; Source = 'TEMP/claude' }
        @{ Base = $env:LOCALAPPDATA; Child = 'Temp\claude'; Source = 'LOCALAPPDATA/Temp/claude' }
    )

    $candidates = @(foreach ($b in $bases) {
            if ([string]::IsNullOrWhiteSpace($b.Base)) { continue }
            [pscustomobject]@{ Path = (Join-Path $b.Base $b.Child); Source = $b.Source }
        })

    foreach ($c in $candidates) {
        $item = Get-Item -LiteralPath $c.Path -Force -ErrorAction SilentlyContinue
        if ($item -is [System.IO.DirectoryInfo]) {
            return [pscustomobject]@{ Path = $item.FullName; Source = $c.Source; Exists = $true }
        }
    }

    if ($candidates.Count -eq 0) {
        return [pscustomobject]@{ Path = $null; Source = 'unresolved'; Exists = $false }
    }
    return [pscustomobject]@{ Path = $candidates[0].Path; Source = $candidates[0].Source; Exists = $false }
}

function Measure-SessionTree {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path,
        [Parameter(Mandatory = $true)] [object] $Stopwatch,
        [Parameter(Mandatory = $true)] [int] $BudgetSeconds
    )

    $options = [System.IO.EnumerationOptions]::new()
    $options.AttributesToSkip = [System.IO.FileAttributes]::ReparsePoint
    $options.IgnoreInaccessible = $false

    $bytes = [long]0
    $files = 0
    $unreadable = 0
    $truncated = $false

    $pending = [System.Collections.Generic.Queue[string]]::new()
    $pending.Enqueue($Path)

    while ($pending.Count -gt 0) {
        if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break }

        try {
            foreach ($e in [System.IO.DirectoryInfo]::new($pending.Dequeue()).EnumerateFileSystemInfos('*', $options)) {
                if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break }
                if ($e -is [System.IO.DirectoryInfo]) { $pending.Enqueue($e.FullName) }
                else {
                    $bytes += $e.Length
                    $files++
                }
            }
        } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
            $unreadable++
        }
        if ($truncated) { break }
    }

    return [pscustomobject]@{
        Bytes           = $bytes
        FileCount       = $files
        UnreadableCount = $unreadable
        Truncated       = $truncated
    }
}

function Measure-TempRootTree {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Root,
        [Parameter(Mandatory = $true)] [object] $Stopwatch,
        [Parameter(Mandatory = $true)] [int] $BudgetSeconds,
        [Parameter(Mandatory = $true)] [datetime] $Now
    )

    $options = [System.IO.EnumerationOptions]::new()
    $options.AttributesToSkip = [System.IO.FileAttributes]::None
    $options.IgnoreInaccessible = $false

    $totalBytes = [long]0
    $fileCount = 0
    $projectCount = 0
    $sessionCount = 0
    $largestSessionBytes = [long]0
    $oldestAgeDays = 0
    $unreadable = 0
    $truncated = $false

    try {
        :walk foreach ($p in [System.IO.DirectoryInfo]::new($Root).EnumerateDirectories('*', $options)) {
            if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break }
            $projectCount++

            try {
                foreach ($s in $p.EnumerateDirectories('*', $options)) {
                    if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break walk }

                    $sessionCount++
                    $ageDays = [int][math]::Floor(($Now - $s.CreationTime).TotalDays)
                    if ($ageDays -gt $oldestAgeDays) { $oldestAgeDays = $ageDays }

                    $measured = Measure-SessionTree -Path $s.FullName -Stopwatch $Stopwatch `
                        -BudgetSeconds $BudgetSeconds
                    $unreadable += $measured.UnreadableCount
                    $totalBytes += $measured.Bytes
                    $fileCount += $measured.FileCount
                    if ($measured.Bytes -gt $largestSessionBytes) {
                        $largestSessionBytes = $measured.Bytes
                    }
                    if ($measured.Truncated) { $truncated = $true; break walk }
                }
            } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
                $unreadable++
            }
        }
    } catch [System.IO.IOException], [System.UnauthorizedAccessException] {
        $unreadable++
    }

    return [pscustomobject]@{
        Bytes               = $totalBytes
        FileCount           = $fileCount
        ProjectKeyCount     = $projectCount
        SessionCount        = $sessionCount
        LargestSessionBytes = $largestSessionBytes
        OldestAgeDays       = $oldestAgeDays
        UnreadableCount     = $unreadable
        Truncated           = $truncated
    }
}

function Find-LargestTaskOutput {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Root,
        [Parameter(Mandatory = $true)] [object] $Stopwatch,
        [Parameter(Mandatory = $true)] [int] $BudgetSeconds,
        [Parameter(Mandatory = $true)] [int] $Top,
        [Parameter(Mandatory = $true)] [long] $WarnBytes
    )

    $reparse = [System.IO.FileAttributes]::ReparsePoint
    $options = [System.IO.EnumerationOptions]::new()
    $options.AttributesToSkip = $reparse

    $largest = [System.Collections.Generic.List[pscustomobject]]::new()
    $count = 0
    $overCount = 0
    $truncated = $false

    :listing foreach ($p in [System.IO.DirectoryInfo]::new($Root).EnumerateDirectories('*', $options)) {
        if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break }
        try {
            foreach ($s in $p.EnumerateDirectories('*', $options)) {
                if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break listing }

                $tasksDir = [System.IO.DirectoryInfo]::new([System.IO.Path]::Join($s.FullName, 'tasks'))
                if (-not $tasksDir.Exists -or ($tasksDir.Attributes -band $reparse)) { continue }
                try {
                    foreach ($f in $tasksDir.EnumerateFiles('*.output', $options)) {
                        if ($Stopwatch.Elapsed.TotalSeconds -ge $BudgetSeconds) { $truncated = $true; break listing }
                        if ($f.Extension -ne '.output') { continue }

                        $count++
                        if ($f.Length -ge $WarnBytes) { $overCount++ }
                        if ($largest.Count -ge $Top -and $f.Length -le $largest[$largest.Count - 1].bytes) { continue }
                        $at = 0
                        while ($at -lt $largest.Count -and $largest[$at].bytes -ge $f.Length) { $at++ }
                        $largest.Insert($at, [pscustomobject]@{
                                path           = $f.FullName
                                bytes          = [long]$f.Length
                                gb             = [math]::Round($f.Length / 1GB, 2)
                                last_write_utc = $f.LastWriteTimeUtc.ToString('o')
                                session_dir    = $s.FullName
                            })
                        if ($largest.Count -gt $Top) { $largest.RemoveAt($Top) }
                    }
                } catch [System.IO.IOException] {
                    continue
                }
            }
        } catch [System.IO.IOException] {
            continue
        }
    }

    return [pscustomobject]@{
        Count     = $count
        OverCount = $overCount
        Largest   = @($largest)
        Truncated = $truncated
    }
}

function Format-TaskOutputFinding {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $Largest,
        [Parameter(Mandatory = $true)] [int] $OverCount,
        [Parameter(Mandatory = $true)] [string] $Root,
        [Parameter(Mandatory = $true)] [int] $MaxLength
    )

    if ($OverCount -eq 0 -or $Largest.Count -eq 0) { return $null }
    $top = $Largest[0]
    $names = @(
        $top.path
        [System.IO.Path]::GetRelativePath($Root, $top.path)
        [System.IO.Path]::GetFileName($top.path)
    )
    $more = if ($OverCount -gt 1) { "; $($OverCount - 1) more over the threshold" } else { '' }
    foreach ($name in $names) {
        $text = "Task output $name is $($top.gb) GB, last write " +
        "$($top.last_write_utc.Substring(0, 10))$more."
        if ($text.Length -le $MaxLength) { return $text }
    }
    return "Task output of $($top.gb) GB in detail.largest_task_outputs."
}

$id = 'claude-temp-root'
$category = 'storage'
$commands = @(
    ('$root = if ($env:CLAUDE_CODE_TMPDIR) { Join-Path $env:CLAUDE_CODE_TMPDIR ''claude'' } else { Join-Path ' +
    '$env:TEMP ''claude'' }')
    'Get-ChildItem -LiteralPath $root -Recurse -File -Force | Measure-Object -Property Length -Sum'
    ('Get-ChildItem -LiteralPath $root -Directory -Force | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName ' +
    '-Directory -Force } | Measure-Object')
    ('Get-ChildItem -Path (Join-Path $root ''*\*\tasks\*.output'') -File -Force | Sort-Object Length -Descending | ' +
    'Select-Object -First 5 FullName, Length, LastWriteTimeUtc')
)

$checkBody = {
    param([long]$TaskOutputWarnBytes, [int]$BudgetSeconds, [int]$TaskOutputBudgetSeconds)

    $root = Resolve-ClaudeTempRoot

    if (-not $root.Exists) {
        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity 'OK' -Summary 'Claude Code temp root not present.' -Commands $commands `
            -Detail @{
            root_path               = $root.Path
            root_source             = $root.Source
            root_exists             = $false
            total_bytes             = 0
            total_gb                = [double]0
            file_count              = 0
            session_dir_count       = 0
            project_key_count       = 0
            largest_session_gb      = [double]0
            oldest_session_age_days = 0
            unreadable_dir_count    = 0
            scan_truncated          = $false
            task_output_count       = 0
            task_output_over_count  = 0
            largest_task_outputs    = @()
            largest_task_output_gb  = [double]0
            task_output_truncated   = $false
            remediation_route       = 'disk-hygiene:clean'
        } `
            -NeedsAdmin $false -RanSuccessfully $true
    } else {
        $now = Get-Date

        $taskOutputs = Find-LargestTaskOutput -Root $root.Path -Stopwatch $sw `
            -BudgetSeconds $taskOutputBudgetSeconds -Top $taskOutputTopCount -WarnBytes $TaskOutputWarnBytes
        $largestTaskOutputs = @($taskOutputs.Largest)
        $largestTaskBytes = if ($largestTaskOutputs.Count -gt 0) { $largestTaskOutputs[0].bytes } else { [long]0 }
        $taskOutputOver = $taskOutputs.OverCount -gt 0
        $summaryCap = 240

        $walk = Measure-TempRootTree -Root $root.Path -Stopwatch $sw -BudgetSeconds $budgetSeconds -Now $now
        $sessionCount = $walk.SessionCount
        $oldestAgeDays = $walk.OldestAgeDays
        $unreadable = $walk.UnreadableCount
        $truncated = $walk.Truncated
        $totalGb = [math]::Round($walk.Bytes / 1GB, 2)

        $detail = @{
            root_path               = $root.Path
            root_source             = $root.Source
            root_exists             = $true
            total_bytes             = $walk.Bytes
            total_gb                = $totalGb
            file_count              = $walk.FileCount
            session_dir_count       = $sessionCount
            project_key_count       = $walk.ProjectKeyCount
            largest_session_gb      = [math]::Round($walk.LargestSessionBytes / 1GB, 2)
            oldest_session_age_days = $oldestAgeDays
            unreadable_dir_count    = $unreadable
            scan_truncated          = $truncated
            task_output_count       = $taskOutputs.Count
            task_output_over_count  = $taskOutputs.OverCount
            largest_task_outputs    = $largestTaskOutputs
            largest_task_output_gb  = [math]::Round($largestTaskBytes / 1GB, 2)
            task_output_truncated   = $taskOutputs.Truncated
            remediation_route       = 'disk-hygiene:clean'
        }

        if ($truncated -or $unreadable -gt 0 -or $taskOutputs.Truncated) {
            $reason = if ($truncated) {
                "Walk budget of ${budgetSeconds}s exceeded after $sessionCount " +
                'session directories; figures are a partial undercount.'
            } elseif ($unreadable -gt 0) {
                "$unreadable path(s) could not be read; figures are a partial " +
                'undercount, so no threshold verdict is possible.'
            } else {
                "Task-output listing budget of ${taskOutputBudgetSeconds}s exceeded after " +
                "$($taskOutputs.Count) outputs; no per-file verdict is possible."
            }
            $outcome = @{ RanSuccessfully = $false; ErrorMessage = $reason }
            $severity = 'UNKNOWN'
            $summary = "Claude Code temp-root scan incomplete; measured at least $totalGb GB " +
            "across $sessionCount session dirs."
            $tail = if ($taskOutputs.Truncated) {
                ' Task-output listing partial.'
            } elseif ($taskOutputOver) {
                ' Task-output listing complete.'
            } else { '' }
        } else {
            $outcome = @{ RanSuccessfully = $true }
            $severity = if ($totalGb -ge 5 -or $oldestAgeDays -ge 14 -or $taskOutputOver) {
                'WARN'
            } elseif ($totalGb -ge 1) {
                'INFO'
            } else { 'OK' }

            $summary = "Claude Code temp root $totalGb GB across $sessionCount session dirs " +
            "($($walk.FileCount) files); oldest $oldestAgeDays d."
            $tail = if ($severity -eq 'WARN') { ' Route removal to disk-hygiene:clean.' } else { '' }
        }

        if ($taskOutputOver) {
            $finding = Format-TaskOutputFinding -Largest $largestTaskOutputs `
                -OverCount $taskOutputs.OverCount -Root $root.Path `
                -MaxLength ($summaryCap - $summary.Length - $tail.Length - 1)
            $summary += " $finding"
        }
        $summary += $tail

        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity $severity -Summary $summary -Commands $commands -Detail $detail `
            -NeedsAdmin $false @outcome
    }
}
$bodyArgument = @{
    TaskOutputWarnBytes     = $TaskOutputWarnBytes
    BudgetSeconds           = $BudgetSeconds
    TaskOutputBudgetSeconds = $TaskOutputBudgetSeconds
}
. (Join-Path $PSScriptRoot '..\lib\Invoke-HealthCheckEnvelope.ps1') -Id $id -Category $category `
    -Commands $commands -FailureSummary 'Claude Code temp-root check failed.' -Human:$Human `
    -CheckBody $checkBody -BodyArgument $bodyArgument
