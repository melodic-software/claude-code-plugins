#Requires -Version 7.4

$script:ProcessSampleCounter = [pscustomobject]@{
    Paths          = [ordered]@{
        CpuTotalPct          = '\Processor(_Total)\% Processor Time'
        ProcessorQueueLength = '\System\Processor Queue Length'
        CommittedPct         = '\Memory\% Committed Bytes In Use'
        AvailableMb          = '\Memory\Available MBytes'
        DiskReadSec          = '\PhysicalDisk(_Total)\Avg. Disk sec/Read'
        DiskWriteSec         = '\PhysicalDisk(_Total)\Avg. Disk sec/Write'
    }
    SampleInterval = 1
}

function Get-ProcessSample {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [int] $SampleSeconds
    )

    $counterPaths = $script:ProcessSampleCounter.Paths
    $first = Get-ProcessSnapshot -CpuOnly
    $startedAt = Get-Date
    $sets = @(Get-Counter -Counter @($counterPaths.Values) -SampleInterval $script:ProcessSampleCounter.SampleInterval `
            -MaxSamples $SampleSeconds -ErrorAction SilentlyContinue)
    $remainingMs = [int]($SampleSeconds * 1000 - ((Get-Date) - $startedAt).TotalMilliseconds)
    if ($remainingMs -gt 0) { Start-Sleep -Milliseconds $remainingMs }
    $second = Get-ProcessSnapshot

    $interval = ((Get-Date) - $startedAt).TotalSeconds
    $system = try {
        Get-CimInstance -ClassName Win32_ComputerSystem -Property NumberOfLogicalProcessors, TotalPhysicalMemory `
            -ErrorAction Stop
    } catch {
        $null
    }
    $logicalCpus = $system ? [int]$system.NumberOfLogicalProcessors : [Environment]::ProcessorCount
    $before = @{}
    foreach ($p in $first) { $before[$p.JoinKey] = $p }

    $processes = foreach ($p in $second) {
        $cpuPct = $null
        if ($null -ne $p.CpuSeconds) {
            $start = $before.ContainsKey($p.JoinKey) ? $before[$p.JoinKey].CpuSeconds : 0.0
            if ($null -ne $start) {
                $cpuPct = [math]::Round(($p.CpuSeconds - $start) / ($interval * $logicalCpus) * 100, 1)
            }
        }
        [pscustomobject]@{
            Name            = $p.Name
            Id              = $p.Id
            CpuPct          = $cpuPct
            WorkingSetBytes = $p.WorkingSetBytes
            PrivateBytes    = $p.PrivateBytes
            Path            = $p.Path
            PathState       = $p.PathState
        }
    }

    $series = @{}
    foreach ($name in $counterPaths.Keys) { $series[$name] = [System.Collections.Generic.List[double]]::new() }
    foreach ($set in $sets) {
        foreach ($s in @($set.CounterSamples)) {
            if ($s.Status -ne 0) { continue }
            foreach ($name in $counterPaths.Keys) {
                if ($s.Path.EndsWith($counterPaths[$name], [StringComparison]::OrdinalIgnoreCase)) {
                    $series[$name].Add([double]$s.CookedValue)
                }
            }
        }
    }
    $average = {
        param($values)
        if ($values.Count -eq 0) { return $null }
        [math]::Round(($values | Measure-Object -Average).Average, 2)
    }

    $diskMs = [System.Collections.Generic.List[double]]::new()
    $pairs = [math]::Min($series.DiskReadSec.Count, $series.DiskWriteSec.Count)
    for ($i = 0; $i -lt $pairs; $i++) {
        $diskMs.Add([math]::Max($series.DiskReadSec[$i], $series.DiskWriteSec[$i]) * 1000)
    }
    $diskLatency = $null
    if ($diskMs.Count -gt 0) {
        $sorted = @($diskMs | Sort-Object)
        $mid = [int][math]::Floor($sorted.Count / 2)
        $median = ($sorted.Count % 2) ? $sorted[$mid] : ($sorted[$mid - 1] + $sorted[$mid]) / 2
        $diskLatency = [math]::Round($median, 1)
    }

    $totalMb = $system ? [math]::Round($system.TotalPhysicalMemory / 1MB) : $null

    $counters = [pscustomobject]@{
        CpuTotalPct          = & $average $series.CpuTotalPct
        ProcessorQueueLength = & $average $series.ProcessorQueueLength
        CommittedPct         = & $average $series.CommittedPct
        AvailableMb          = & $average $series.AvailableMb
        TotalPhysicalMb      = $totalMb
        DiskLatencyMs        = $diskLatency
    }
    $unread = @($counters.PSObject.Properties | Where-Object { $null -eq $_.Value })

    return [pscustomobject]@{
        IntervalSeconds = [math]::Round($interval, 2)
        LogicalCpus     = $logicalCpus
        Processes       = @($processes)
        Counters        = $counters
        ReadState       = $unread.Count -eq 0 ? 'ok' : 'error'
    }
}

function Get-ProcessSnapshot {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([switch] $CpuOnly)

    foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
        if ($p.Id -eq 0) { continue }
        $cpu = try { $p.TotalProcessorTime.TotalSeconds } catch { $null }
        $start = try { $p.StartTime.ToUniversalTime().Ticks } catch { $null }
        $joinKey = "$($p.Id)|$($p.ProcessName)|$start"
        if ($CpuOnly) {
            [pscustomobject]@{ JoinKey = $joinKey; CpuSeconds = $cpu }
            continue
        }
        $path = $p.Path
        $pathState = if ($path) { 'ok' } elseif ($p.Id -le 4) { 'absent' } else { 'denied' }
        [pscustomobject]@{
            Name            = $p.ProcessName
            Id              = $p.Id
            JoinKey         = $joinKey
            CpuSeconds      = $cpu
            WorkingSetBytes = [long]$p.WorkingSet64
            PrivateBytes    = [long]$p.PrivateMemorySize64
            Path            = $path ? $path : $null
            PathState       = $pathState
        }
    }
}
