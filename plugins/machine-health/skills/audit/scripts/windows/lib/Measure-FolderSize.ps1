#Requires -Version 7.4

if (-not ('MachineHealth.FolderSizeNative' -as [type])) {
    Add-Type -Namespace 'MachineHealth' -Name 'FolderSizeNative' -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern uint GetCompressedFileSizeW(string lpFileName, out uint lpFileSizeHigh);
'@
}

$script:PlaceholderSkipMask = [System.Enum]::ToObject([System.IO.FileAttributes], 0x441000)

$script:CloudAttributeMask = [System.Enum]::ToObject([System.IO.FileAttributes], 0x5C0000)

function New-ScanBudget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'false-positive: builds and returns an object, changes no system state.')]
    param(
        [Parameter(Mandatory = $true)] [ValidateRange('NonNegative')] [long] $Milliseconds
    )

    return [pscustomobject]@{
        Clock   = [System.Diagnostics.Stopwatch]::StartNew()
        LimitMs = $Milliseconds
    }
}

function Test-ScanBudgetSpent {
    [OutputType([bool])]
    param([Parameter(Mandatory = $true)] [pscustomobject] $Context)
    $elapsed = $Context.Budget.Clock.ElapsedMilliseconds
    return ($elapsed -ge $Context.Budget.LimitMs) -or ($elapsed -ge $Context.DeadlineMs)
}

function Test-PathUnder {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path,
        [Parameter(Mandatory = $true)] [string] $Parent
    )
    $p = $Path.TrimEnd('\', '/')
    $q = $Parent.TrimEnd('\', '/')
    return $p.Equals($q, [System.StringComparison]::OrdinalIgnoreCase) -or
    $p.StartsWith($q + '\', [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-CloudSyncPrefix {
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    $prefixes = foreach ($name in @('OneDrive', 'OneDriveConsumer', 'OneDriveCommercial')) {
        $value = [System.Environment]::GetEnvironmentVariable($name)
        if ([string]::IsNullOrWhiteSpace($value)) { continue }
        [System.IO.Path]::GetFullPath($value)
    }
    return [string[]]@($prefixes | Select-Object -Unique)
}

function Test-CloudSyncRoot {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path,
        [Parameter(Mandatory = $true)] [System.IO.FileAttributes] $Attributes,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [string[]] $Prefix
    )

    foreach ($p in $Prefix) {
        if (Test-PathUnder -Path $Path -Parent $p) { return $true }
    }
    return (($Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) -and
    (($Attributes -band $script:CloudAttributeMask) -ne 0)
}

function Get-AllocatedSize {
    [CmdletBinding()]
    [OutputType([long])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path
    )

    $target = ($Path.Length -ge 260 -and -not $Path.StartsWith('\\')) ? "\\?\$Path" : $Path
    $high = [uint32]0
    $low = [MachineHealth.FolderSizeNative]::GetCompressedFileSizeW($target, [ref]$high)
    if ($low -eq [uint32]::MaxValue -and [System.Runtime.InteropServices.Marshal]::GetLastPInvokeError() -ne 0) {
        return $null
    }
    return ([long]$high -shl 32) -bor [long]$low
}

function Test-FolderDescent {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [System.IO.DirectoryInfo] $Entry,
        [Parameter(Mandatory = $true)] [pscustomobject] $Context,
        [bool] $Record = $true
    )

    $attributes = $Entry.Attributes
    if (Test-CloudSyncRoot -Path $Entry.FullName -Attributes $attributes -Prefix $Context.Prefix) {
        if ($Record -and -not $Context.SyncRoots.Contains($Entry.FullName)) {
            $Context.SyncRoots[$Entry.FullName] = $Context.CurrentRoot
        }
        return $false
    }
    if ((($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) -or
        (($attributes -band $script:PlaceholderSkipMask) -ne 0)) {
        if ($Record) { $Context.SkippedReparse++ }
        return $false
    }
    return $true
}

function Invoke-FolderWalk {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [System.IO.DirectoryInfo] $Directory,
        [Parameter(Mandatory = $true)] [pscustomobject] $Context,
        [ValidateSet('Logical', 'Allocated')] [string] $Mode = 'Logical'
    )

    $logical = $Mode -eq 'Logical'
    $bytes = [long]0
    $files = 0
    $complete = $true
    $failed = $false
    $stack = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    $stack.Push($Directory)
    $clock = $Context.Budget.Clock
    $stopAt = [math]::Min($Context.Budget.LimitMs, $Context.DeadlineMs)

    while ($stack.Count -gt 0) {
        if ($clock.ElapsedMilliseconds -ge $stopAt) { $complete = $false; break }
        $dir = $stack.Pop()
        try {
            foreach ($entry in $dir.EnumerateFileSystemInfos('*', $Context.Options)) {
                if ($clock.ElapsedMilliseconds -ge $stopAt) { $complete = $false; break }
                if ($entry -is [System.IO.DirectoryInfo]) {
                    if (Test-FolderDescent -Entry $entry -Context $Context -Record $logical) { $stack.Push($entry) }
                    continue
                }
                if (($entry.Attributes -band $script:PlaceholderSkipMask) -ne 0) { continue }
                $files++
                if ($logical) {
                    $bytes += $entry.Length
                } elseif (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
                    $size = Get-AllocatedSize -Path $entry.FullName
                    if ($null -eq $size) { $failed = $true } else { $bytes += $size }
                }
            }
        } catch [System.UnauthorizedAccessException], [System.IO.IOException], [System.Security.SecurityException] {
            if ($logical) { $Context.Inaccessible++ } else { $failed = $true }
        }
    }

    return [pscustomobject]@{
        Bytes     = ($logical -or ($complete -and -not $failed)) ? $bytes : $null
        FileCount = $files
        Complete  = $complete
    }
}

function Measure-FolderSize {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyString()] [string[]] $Root,
        [Parameter(Mandatory = $true)] [ValidateRange(1, 1000)] [int] $Top,
        [Parameter(Mandatory = $true)] [ValidateRange('NonNegative')] [int] $AllocatedFileCap,
        [Parameter(Mandatory = $true)] [pscustomobject] $Budget
    )

    $options = [System.IO.EnumerationOptions]::new()
    $options.RecurseSubdirectories = $false
    $options.IgnoreInaccessible = $false
    $options.ReturnSpecialDirectories = $false
    $options.AttributesToSkip = [System.IO.FileAttributes]::None

    $context = [pscustomobject]@{
        Options        = $options
        Budget         = $Budget
        DeadlineMs     = [long]::MaxValue
        Prefix         = [string[]]@(Get-CloudSyncPrefix)
        CurrentRoot    = $null
        SyncRoots      = [System.Collections.Specialized.OrderedDictionary]::new(
            [System.StringComparer]::OrdinalIgnoreCase)
        SkippedReparse = 0
        Inaccessible   = 0
    }

    $roots = [System.Collections.Generic.List[pscustomobject]]::new()
    $folders = [System.Collections.Generic.List[pscustomobject]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $pending = [System.Collections.Generic.List[pscustomobject]]::new()
    $scanComplete = $true

    foreach ($raw in $Root) {
        if ([string]::IsNullOrWhiteSpace($raw)) { continue }
        $path = [System.IO.Path]::GetFullPath($raw)
        if ($path.Length -gt 3) { $path = $path.TrimEnd('\', '/') }
        if (-not $seen.Add($path)) { continue }
        $info = [System.IO.DirectoryInfo]::new($path)
        $record = [pscustomobject]@{
            input         = $raw
            path          = $path
            status        = 'scanned'
            logical_bytes = $null
            file_count    = $null
            complete      = $true
        }
        $roots.Add($record)
        $context.CurrentRoot = $record

        if (-not $info.Exists) {
            $record.status = 'absent'
            continue
        }
        $underSyncRoot = $false
        for ($a = $info.Parent; $null -ne $a; $a = $a.Parent) {
            if (Test-CloudSyncRoot -Path $a.FullName -Attributes $a.Attributes -Prefix $context.Prefix) {
                $underSyncRoot = $true
                break
            }
        }
        if ($underSyncRoot) {
            if (-not $context.SyncRoots.Contains($path)) { $context.SyncRoots[$path] = $record }
            $record.status = 'cloud-sync-root'
            continue
        }
        if (-not (Test-FolderDescent -Entry $info -Context $context)) {
            $record.status = $context.SyncRoots.Contains($path) ? 'cloud-sync-root' : 'reparse'
            continue
        }

        $record.logical_bytes = [long]0
        $record.file_count = 0
        $children = [System.Collections.Generic.List[System.IO.DirectoryInfo]]::new()
        try {
            foreach ($entry in $info.EnumerateFileSystemInfos('*', $options)) {
                if (Test-ScanBudgetSpent $context) { $record.complete = $false; break }
                if ($entry -is [System.IO.DirectoryInfo]) {
                    if (Test-FolderDescent -Entry $entry -Context $context) { $children.Add($entry) }
                    continue
                }
                if (($entry.Attributes -band $script:PlaceholderSkipMask) -ne 0) { continue }
                $record.logical_bytes += $entry.Length
                $record.file_count++
            }
        } catch [System.UnauthorizedAccessException], [System.IO.IOException], [System.Security.SecurityException] {
            $context.Inaccessible++
            $record.status = 'inaccessible'
        }
        $pending.Add([pscustomobject]@{ Record = $record; Children = $children })
    }

    for ($i = 0; $i -lt $pending.Count; $i++) {
        $p = $pending[$i]
        $elapsed = $Budget.Clock.ElapsedMilliseconds
        $context.DeadlineMs = $elapsed + [math]::Max(0, ($Budget.LimitMs - $elapsed)) / ($pending.Count - $i + 1)
        $context.CurrentRoot = $p.Record
        $sized = @(foreach ($child in $p.Children) {
                $walk = Invoke-FolderWalk -Directory $child -Context $context
                $p.Record.logical_bytes += $walk.Bytes
                $p.Record.file_count += $walk.FileCount
                if (-not $walk.Complete) { $p.Record.complete = $false }
                [pscustomobject]@{
                    input           = $p.Record.input
                    root            = $p.Record.path
                    path            = $child.FullName
                    logical_bytes   = $walk.Bytes
                    allocated_bytes = $null
                    file_count      = $walk.FileCount
                    complete        = $walk.Complete
                    skip_reason     = $null
                }
            })
        $ranked = @($sized | Sort-Object -Property @{ Expression = 'logical_bytes'; Descending = $true }, path)
        foreach ($f in @($ranked | Select-Object -First $Top)) { $folders.Add($f) }

        if (-not $p.Record.complete) { $scanComplete = $false }
    }

    $context.DeadlineMs = [long]::MaxValue
    $allocatedComplete = $true
    foreach ($f in $folders) {
        if ((Test-ScanBudgetSpent $context) -or -not $f.complete -or $f.file_count -gt $AllocatedFileCap) {
            $allocatedComplete = $false
            continue
        }
        $walk = Invoke-FolderWalk -Directory ([System.IO.DirectoryInfo]::new($f.path)) -Context $context `
            -Mode 'Allocated'
        $f.allocated_bytes = $walk.Bytes
        if ($null -eq $walk.Bytes) { $allocatedComplete = $false }
    }

    foreach ($syncPath in @($context.SyncRoots.Keys)) {
        $owner = $context.SyncRoots[$syncPath]
        $folders.Add([pscustomobject]@{
                input           = $owner.input
                root            = $owner.path
                path            = $syncPath
                logical_bytes   = $null
                allocated_bytes = $null
                file_count      = $null
                complete        = $null
                skip_reason     = 'cloud-sync-root'
            })
    }

    return [pscustomobject]@{
        roots                = @($roots)
        folders              = @($folders)
        scan_complete        = $scanComplete
        allocated_complete   = $allocatedComplete
        inaccessible_count   = $context.Inaccessible
        skipped_reparse_dirs = $context.SkippedReparse
        skipped_sync_roots   = $context.SyncRoots.Count
    }
}
