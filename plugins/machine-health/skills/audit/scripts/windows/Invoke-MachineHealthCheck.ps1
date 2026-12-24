#Requires -Version 7.4
<#
.SYNOPSIS
machine-health orchestrator for Windows. Dispatches catalog checks, applies trend-aware
severity adjustments, runs authorized remediations, writes run state, and renders the report.

.DESCRIPTION
Requires PowerShell 7.4+ (enforced by the #Requires above; the orchestrator and checks use
7.x-only syntax). Individual checks that need a still-newer cmdlet return UNKNOWN cleanly
rather than aborting the run.

Responsibilities (per SKILL.md High-level procedure):
 1. Verify preconditions (PS version, output writable, elevation recorded).
 2. Load catalog; filter to enabled, non-deprecated entries with os: ["windows"].
 3. Load trend context from state/history.jsonl (last 8 weeks).
 4. Dispatch each check (Start-Job) under the timeout Get-CheckTimeoutSec gives it.
 5. Adjust severities based on trend when a threshold was just crossed.
 6. On non-dry runs: dispatch authorized remediations (TODO.md approvals + user-load heuristic).
 7. Write state/latest.json; append one compact line to state/history.jsonl.
 8. Render a markdown report from reference/shared/report-template.md.
 9. Return the full run snapshot as JSON on stdout (unless -Human is set).

.PARAMETER OutputBase
Root folder for reports/. Created on first run. When omitted or blank:
$env:USERPROFILE\Documents\MachineHealth, the default the audit SKILL.md's
roots block applies, for a scheduled run that cannot read the environment.

.PARAMETER StateBase
Root folder for state/ and logs/ (history, approvals, run logs). Resolution:
explicit parameter, then the CLAUDE_PLUGIN_DATA environment variable (the
per-plugin data directory that survives plugin updates), then OutputBase.

When a OneDrive variable names StateBase or one of its ancestors, the run still
dispatches the checks and writes the markdown report, adds one UNKNOWN
state-location result, and creates or writes nothing else under StateBase. The
one exemption: when OutputBase is at or under that StateBase, the report and
its reports/ folder are still written there.

.PARAMETER RunMode
weekly | on-demand | first-run. first-run forces DryRun = $true.

.PARAMETER DryRun
Skip all remediations; still produce a full report.

.PARAMETER Human
Print a human-readable summary instead of emitting the run snapshot JSON.

.PARAMETER SampleSeconds
Sampling window, in seconds, for checks that sample over time (top-processes).

.PARAMETER Scheduled
An unattended monthly run. latest.json then also carries new_finding_keys, the
FindingKeys absent from the previous latest.json (Get-NewFindingKey), and
discovery_path, <OutputBase>/reports/discovery-<runStamp>.md, the research
notes file the audit session writes; the report names that file.

.PARAMETER ElevatedResultPath
An elevated pass's result file to import through Import-ElevatedResult; the
imported check ids are listed in the snapshot's elevated_checks.

.PARAMETER ResultPath
Elevated-pass mode: run the elevation-matrix checks and write their results
into this pre-created file through Write-ElevatedResult, writing nothing
else. See reference/windows/elevation-matrix.md, "How to run elevated".

.PARAMETER ResultFileId
The file ID New-ElevatedLaunch recorded for -ResultPath.
#>
[CmdletBinding(DefaultParameterSetName = 'Standard')]
param(
    [string] $OutputBase,
    [string] $StateBase,
    [ValidateSet('weekly', 'on-demand', 'first-run')] [string] $RunMode = 'weekly',
    [Parameter(ParameterSetName = 'Standard')] [switch] $DryRun,
    [Parameter(ParameterSetName = 'Standard')] [switch] $Human,
    [Parameter(ParameterSetName = 'Standard')] [switch] $Force,
    [Parameter(ParameterSetName = 'Standard')] [switch] $Scheduled,
    [switch] $SkipBanner,
    [ValidateRange(5, 60)] [int] $SampleSeconds = 15,
    [Parameter(ParameterSetName = 'Standard')] [ValidateNotNullOrEmpty()] [string] $ElevatedResultPath,
    [Parameter(Mandatory = $true, ParameterSetName = 'ElevatedPass')] [ValidateNotNullOrEmpty()] [string] $ResultPath,
    [Parameter(Mandatory = $true, ParameterSetName = 'ElevatedPass')] [ValidateNotNullOrEmpty()] [string] $ResultFileId
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$libRoot = Join-Path $PSScriptRoot 'lib'
. (Join-Path $libRoot 'Resolve-SkillRoot.ps1')
$skillRoot = Resolve-SkillRoot
. (Join-Path $libRoot 'Write-MachineHealthLog.ps1')
. (Join-Path $libRoot 'Test-IsElevated.ps1')
. (Join-Path $libRoot 'Read-HistoryJsonl.ps1')
. (Join-Path $libRoot 'ConvertFrom-Jsonc.ps1')
. (Join-Path $libRoot 'Assert-CatalogEntry.ps1')
. (Join-Path $libRoot 'ConvertTo-InvalidCatalogEntryResult.ps1')
. (Join-Path $libRoot 'Add-TodoProposal.ps1')
. (Join-Path $libRoot 'Invoke-AllowlistedWeb.ps1')
. (Join-Path $libRoot 'Get-ElevationMatrix.ps1')
. (Join-Path $libRoot 'Write-ElevationBanner.ps1')
. (Join-Path $libRoot 'Format-CheckLabel.ps1')
. (Join-Path $libRoot 'Get-NonElevatedCoverage.ps1')
. (Join-Path $libRoot 'ConvertTo-TopMetrics.ps1')
. (Join-Path $libRoot 'Invoke-TrendAnalysis.ps1')
. (Join-Path $libRoot 'Get-RunDelta.ps1')
. (Join-Path $libRoot 'Invoke-Discovery.ps1')
. (Join-Path $libRoot 'Get-WindowsDiscoveryProbes.ps1')
. (Join-Path $libRoot 'ConvertTo-AppendixMarkdown.ps1')
. (Join-Path $libRoot 'ConvertTo-DetailMarkdown.ps1')
. (Join-Path $libRoot 'Invoke-FindingCorrelation.ps1')
. (Join-Path $libRoot 'Merge-RemediationFailure.ps1')
. (Join-Path $libRoot 'Get-RepeatedRestart.ps1')
. (Join-Path $libRoot 'Invoke-CustomCheckClamp.ps1')
. (Join-Path $libRoot 'Merge-CatalogOverlay.ps1')
. (Join-Path $libRoot 'Get-CheckSelection.ps1')
. (Join-Path $libRoot 'Get-CheckArgument.ps1')
. (Join-Path $libRoot 'Get-MutedFindingKey.ps1')
. (Join-Path $libRoot 'Invoke-CheckWithTimeout.ps1')
. (Join-Path $libRoot 'Enter-RunLock.ps1')
. (Join-Path $libRoot 'Assert-StateBaseLocation.ps1')
. (Join-Path $libRoot 'New-RunSnapshot.ps1')
. (Join-Path $libRoot 'Import-ElevatedResult.ps1')
. (Join-Path $libRoot 'Get-RanCheckId.ps1')
. (Join-Path $libRoot 'New-UnknownCheckResult.ps1')
. (Join-Path $libRoot 'Publish-CheckupView.ps1')

function Write-StderrBanner {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)] [string[]] $Line)

    [Console]::Error.WriteLine('')
    foreach ($l in $Line) { [Console]::Error.WriteLine($l) }
    [Console]::Error.WriteLine('')
}

function Invoke-CatalogCheck {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)] $Entry,
        [Parameter(Mandatory = $true)] [string] $ScriptPath,
        [Parameter(Mandatory = $true)] [hashtable] $Arguments,
        [double] $ElapsedSec = 0
    )

    $timeoutSec = Get-CheckTimeoutSec -Arguments $Arguments -ElapsedSec $ElapsedSec
    $dispatch = if ($timeoutSec -gt 0) {
        Invoke-CheckWithTimeout -ScriptPath $ScriptPath -TimeoutSec $timeoutSec -Arguments $Arguments
    } else {
        @{ ok = $false; reason = 'timeout'; elapsed_ms = 0 }
    }
    if (-not $dispatch.ok) {
        $dispatch.result = New-UnknownCheckResult -Entry $Entry `
            -Summary "Check did not produce a valid result ($($dispatch.reason))." `
            -ErrorReason $dispatch.reason -DurationMs ([int]$dispatch.elapsed_ms)
    }
    return $dispatch
}

$runStart = Get-Date
$runId = $runStart.ToString('o')
$runDate = $runStart.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
$runStamp = $runStart.ToUniversalTime().ToString('yyyy-MM-ddTHHmmssfffZ', [Globalization.CultureInfo]::InvariantCulture)
$hostname = [System.Net.Dns]::GetHostName()
$effectiveDry = $DryRun.IsPresent -or ($RunMode -eq 'first-run')
$elevated = Test-IsElevated

if ([string]::IsNullOrWhiteSpace($OutputBase)) { $OutputBase = Join-Path $env:USERPROFILE 'Documents\MachineHealth' }
$OutputBase = [System.IO.Path]::GetFullPath($OutputBase)
if ([string]::IsNullOrWhiteSpace($StateBase)) {
    $StateBase = if (-not [string]::IsNullOrWhiteSpace($env:CLAUDE_PLUGIN_DATA)) {
        $env:CLAUDE_PLUGIN_DATA
    } else {
        $OutputBase
    }
}
$StateBase = [System.IO.Path]::GetFullPath($StateBase)
$reportsDir = Join-Path $OutputBase 'reports'
$stateDir = Join-Path $StateBase 'state'
$logsDir = Join-Path $StateBase 'logs'

if ($PSCmdlet.ParameterSetName -eq 'ElevatedPass') {
    . (Join-Path $libRoot 'Write-ElevatedResult.ps1')
    $passLog = [System.Collections.Generic.List[string]]::new()
    $passResults = [System.Collections.Generic.List[object]]::new()
    function Add-PassLog {
        param([string] $Line)
        $passLog.Add("$((Get-Date).ToString('o')) $Line")
    }
    if (-not (Test-FileIdFormat $ResultFileId)) {
        [Console]::Error.WriteLine("[machine-health] elevated pass wrote no result: '$ResultFileId' is not a file ID.")
        exit 1
    }
    try {
        $shippedCatalog = ConvertFrom-Jsonc -InputText (
            Get-Content -LiteralPath (Join-Path $skillRoot 'catalog\checks.jsonc') -Raw -ErrorAction Stop)
        $shippedChecks = @($shippedCatalog.checks | Where-Object { $_ -and $_.PSObject.Properties['id'] })
        $effectiveChecks = $shippedChecks
        $overlayPath = Join-Path $StateBase 'catalog\checks.local.jsonc'
        if (Test-Path -LiteralPath $overlayPath) {
            try {
                $overlay = ConvertFrom-Jsonc -InputText (Get-Content -LiteralPath $overlayPath -Raw -ErrorAction Stop)
                $effectiveChecks = @(Merge-CatalogOverlay -BaseChecks $shippedChecks -Overlay $overlay)
            } catch {
                Add-PassLog "catalog_overlay_failed $($_.Exception.Message)"
            }
        }
        $matrixIds = @(Get-ElevationMatrix | ForEach-Object { [string]$_.CheckId } | Select-Object -Unique)
        $skillRootFull = [System.IO.Path]::GetFullPath($skillRoot).TrimEnd('\')
        $muteState = Get-MuteState -StateDir $stateDir
        foreach ($entry in $shippedChecks) {
            $id = [string]$entry.id
            if ($id -notin $matrixIds) { continue }
            $effective = $effectiveChecks | Where-Object { $_.PSObject.Properties['id'] -and [string]$_.id -ceq $id } |
                Select-Object -First 1
            try {
                [void](Assert-CatalogEntry $entry -Because 'shipped catalog')
            } catch {
                Add-PassLog "check_skipped id=$id reason=invalid_entry"
                continue
            }
            if (-not ($effective -and ($effective.os -contains 'windows') -and $effective.enabled -and
                    -not $effective.deprecated)) {
                Add-PassLog "check_skipped id=$id reason=disabled"
                continue
            }
            $scriptPath = [System.IO.Path]::GetFullPath((Join-Path $skillRootFull $entry.script))
            if (-not $scriptPath.StartsWith("$skillRootFull\", [StringComparison]::OrdinalIgnoreCase) -or
                -not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
                $passResults.Add((New-UnknownCheckResult -Entry $entry -Summary "Script not found: $($entry.script)" `
                            -ErrorReason 'script_missing'))
                Add-PassLog "check_skipped id=$id reason=script_missing"
                continue
            }
            $checkArgs = Get-CheckArgument -CheckId $id -ScriptPath $scriptPath `
                -MutedKeys (Get-MutedFindingKey -State $muteState -CheckId $id) -SampleSeconds $SampleSeconds
            $dispatch = Invoke-CatalogCheck -Entry $entry -ScriptPath $scriptPath -Arguments $checkArgs
            $passResults.Add($dispatch.result)
            if ($dispatch.ok) {
                Add-PassLog "check_ok id=$id severity=$($dispatch.result.severity) elapsed_ms=$($dispatch.elapsed_ms)"
            } else {
                Add-PassLog "check_failed id=$id reason=$($dispatch.reason)"
            }
        }
        Write-ElevatedResult -Path $ResultPath -FileId $ResultFileId -Results $passResults.ToArray() `
            -Log $passLog.ToArray() -Elevated $elevated
    } catch {
        [Console]::Error.WriteLine("[machine-health] elevated pass wrote no result: $($_.Exception.Message)")
        exit 1
    }
    [Console]::Error.WriteLine("[machine-health] elevated pass wrote $($passResults.Count) results to '$ResultPath'.")
    exit 0
}

. (Join-Path $libRoot 'Get-ApprovalState.ps1')

$osVersion = try { (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).Version } catch { 'unknown' }

$guardWarnings = @()
$stateLocation = Assert-StateBaseLocation -Path $StateBase -WarningVariable +guardWarnings `
    -WarningAction SilentlyContinue
$outputLocation = Assert-StateBaseLocation -Path $OutputBase -WarningVariable +guardWarnings `
    -WarningAction SilentlyContinue
$stateWritable = -not $stateLocation.Synced
foreach ($w in $guardWarnings) { [Console]::Error.WriteLine("[machine-health] WARNING: $w") }
if (-not $stateWritable) {
    Write-StderrBanner -Line ("[machine-health] WARNING: the state folder '$StateBase' is under a cloud sync root " +
        "($($stateLocation.Rule): '$($stateLocation.Folder)'). Running the checks and the report only; " +
        'nothing is written under it. Move the plugin data folder out of the synced folder.')
}
if ($outputLocation.Synced) {
    Write-StderrBanner -Line ("[machine-health] WARNING: the report folder '$OutputBase' is under a cloud sync root " +
        "($($outputLocation.Rule): '$($outputLocation.Folder)'); reports will sync.")
}

function Initialize-Directory {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)] [string[]] $Path)

    foreach ($d in $Path) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
}

if ($stateWritable) { Initialize-Directory -Path @($StateBase, $stateDir) }

$runLock = $null
if ($stateWritable) {
    $runLock = Enter-RunLock -StateDir $stateDir -Name 'run' -TimeoutSeconds 2
    if ($null -eq $runLock) {
        $lockPath = Join-Path $stateDir 'run.lock'
        $lockResult = New-UnknownCheckResult `
            -Entry ([pscustomobject]@{ id = 'run-lock'; category = 'config'; needs_admin = $false }) `
            -Summary "Another machine-health run holds '$lockPath'; this run did nothing." -ErrorReason 'run_locked'
        [Console]::Error.WriteLine("[machine-health] $($lockResult.summary)")
        if ($Human) {
            Write-Output "machine-health: UNKNOWN run-lock - $($lockResult.summary)"
        } else {
            New-RunSnapshot -RunId $runId -HostName $hostname -OsVersion $osVersion -Elevated $elevated `
                -RunMode $RunMode -DryRun $effectiveDry -Checks @($lockResult) | ConvertTo-Json -Depth 20
        }
        exit 0
    }
}

$logDefaultKeys = @('Write-MachineHealthLog:LogPath', 'Write-MachineHealthLog:ToStderr')
$savedLogDefaults = @{}
foreach ($k in $logDefaultKeys) {
    if ($PSDefaultParameterValues.ContainsKey($k)) { $savedLogDefaults[$k] = $PSDefaultParameterValues[$k] }
}

try {
    Initialize-Directory -Path @($OutputBase, $reportsDir)
    if ($stateWritable) {
        Initialize-Directory -Path $logsDir
        $runLog = Join-Path $logsDir "run-$runDate.log"
        $remedLog = Join-Path $logsDir "remediation-$runDate.log"
        $PSDefaultParameterValues['Write-MachineHealthLog:LogPath'] = $runLog
    } else {
        $runLog = $null
        $remedLog = $null
        $PSDefaultParameterValues['Write-MachineHealthLog:ToStderr'] = $true
    }

    Write-MachineHealthLog ("run_start run_id=$runId mode=$RunMode dry_run=$($DryRun.IsPresent) " +
        "output_base=$OutputBase state_base=$StateBase state_writable=$stateWritable")

    $seedKevPath = Join-Path $skillRoot 'catalog\cisa-kev.json'
    if (Test-Path -LiteralPath $seedKevPath) {
        try {
            $seedSize = (Get-Item -LiteralPath $seedKevPath).Length
            if ($seedSize -gt 4096) {
                $msg = ("catalog/cisa-kev.json is $seedSize bytes (the shipped stub should be <1KB). " +
                    'Restore the stub from source control, or reinstall/update the plugin.')
                Write-MachineHealthLog "kev_seed_contaminated size=$seedSize mode=$RunMode"
                Write-StderrBanner -Line "[machine-health] WARNING: machine-specific state leaked: $msg"
                if ($RunMode -ne 'first-run') {
                    Write-Output "[machine-health] FATAL: $msg"
                    exit 2
                }
            }
        } catch {
            Write-MachineHealthLog "kev_seed_size_check_failed $($_.Exception.Message)"
        }
    }

    if ($effectiveDry -and -not $DryRun.IsPresent) {
        Write-MachineHealthLog 'dry_run forced by RunMode=first-run'
    }

    function Test-UserLoad {
        try {
            Add-Type -Namespace MH -Name UserLoadInterop -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)]
public struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
[DllImport("user32.dll")] public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
[DllImport("kernel32.dll")] public static extern uint GetTickCount();
'@
            $lii = New-Object MH.UserLoadInterop+LASTINPUTINFO
            $lii.cbSize = [System.Runtime.InteropServices.Marshal]::SizeOf($lii)
            if ([MH.UserLoadInterop]::GetLastInputInfo([ref]$lii)) {
                $idleMs = [MH.UserLoadInterop]::GetTickCount() - $lii.dwTime
                return ($idleMs -lt 60000)
            }
        } catch {
            Write-Verbose "Test-UserLoad: user32 interop failed. $($_.Exception.Message)"
        }
        return $false
    }

    $userLoaded = Test-UserLoad
    if ($userLoaded) {
        if ($Force.IsPresent) {
            Write-MachineHealthLog 'user_load_detected force_override_engaged'
            $userLoaded = $false
        } else {
            Write-MachineHealthLog 'user_load_detected deferring_remediations'
        }
    }

    $catalogPath = Join-Path $skillRoot 'catalog\checks.jsonc'
    try {
        $catalog = ConvertFrom-Jsonc -InputText (Get-Content -LiteralPath $catalogPath -Raw -ErrorAction Stop)
        if ($null -eq $catalog -or -not $catalog.PSObject.Properties['checks']) {
            throw "Catalog missing 'checks' array."
        }
        Write-MachineHealthLog "catalog_loaded entries=$(@($catalog.checks).Count)"
    } catch {
        Write-MachineHealthLog "catalog_load_failed $($_.Exception.Message)"
        $catalog = [pscustomobject]@{ checks = @() }
    }
    $shippedIds = @($catalog.checks | Where-Object { $_ -and $_.PSObject.Properties['id'] } |
            ForEach-Object { [string]$_.id })
    $customIds = @()

    $overlayPath = Join-Path $StateBase 'catalog\checks.local.jsonc'
    if (Test-Path -LiteralPath $overlayPath) {
        try {
            $overlay = ConvertFrom-Jsonc -InputText (Get-Content -LiteralPath $overlayPath -Raw -ErrorAction Stop)
            $mergedChecks = @(Merge-CatalogOverlay -BaseChecks @($catalog.checks) -Overlay $overlay)
            $catalog = [pscustomobject]@{ checks = $mergedChecks }
            $customIds = @($mergedChecks |
                    Where-Object { $_ -and $_.PSObject.Properties['id'] -and $shippedIds -notcontains [string]$_.id } |
                    ForEach-Object { [string]$_.id })
            Write-MachineHealthLog ("catalog_overlay_merged path=$overlayPath entries=$($mergedChecks.Count) " +
                "custom=$($customIds.Count)")
        } catch {
            Write-MachineHealthLog "catalog_overlay_failed $($_.Exception.Message)"
        }
    }

    $validatedChecks = [System.Collections.Generic.List[object]]::new()
    $invalidCatalogResults = [System.Collections.Generic.List[object]]::new()
    $occupiedResultIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($seedEntry in @($catalog.checks)) {
        if ($null -eq $seedEntry -or -not $seedEntry.PSObject.Properties['id']) { continue }
        $seedId = [string]$seedEntry.id
        if ($seedId -cmatch '^[a-z][a-z0-9-]*[a-z0-9]$') {
            [void]$occupiedResultIds.Add($seedId)
        }
    }
    $entryIndex = 0
    foreach ($entry in @($catalog.checks)) {
        try {
            [void](Assert-CatalogEntry $entry -Because $catalogPath)
            $validatedChecks.Add($entry)
        } catch {
            Write-MachineHealthLog "catalog_entry_invalid skip $($_.Exception.Message)"
            $invalidResult = ConvertTo-InvalidCatalogEntryResult `
                -Entry $entry `
                -Index $entryIndex `
                -ErrorMessage $_.Exception.Message `
                -OccupiedIds @($occupiedResultIds)
            $invalidCatalogResults.Add($invalidResult)
            [void]$occupiedResultIds.Add([string]$invalidResult.id)
        }
        $entryIndex++
    }

    $windowsChecks = @($validatedChecks | Where-Object {
            ($_.os -contains 'windows') -and ($_.enabled) -and (-not $_.deprecated)
        })

    try {
        Write-ElevationBanner `
            -Elevated $elevated `
            -HostName $hostname `
            -UserName ("$env:USERDOMAIN\$env:USERNAME") `
            -Matrix @(Get-ElevationMatrix) `
            -NonElevatedCoverage @(Get-NonElevatedCoverage -Catalog $windowsChecks -CustomIds $customIds) `
            -Quiet:$SkipBanner
    } catch {
        Write-MachineHealthLog "banner_render_failed $($_.Exception.Message)"
    }

    $historyDepth = 100
    $historyPath = Join-Path $stateDir 'history.jsonl'
    $historyTail = @(Read-HistoryJsonl -Path $historyPath -Tail $historyDepth)
    $historyRecent = @($historyTail | Select-Object -Last 8)

    $selection = Get-CheckSelection -Checks $windowsChecks -RunMode $RunMode -HistoryTail $historyTail -Now $runStart
    foreach ($sk in @($selection.skipped)) {
        Write-MachineHealthLog ("check_skipped id=$($sk.id) reason=cadence cadence=$($sk.cadence) " +
            "last_run=$($sk.last_run) elapsed_days=$($sk.elapsed_days)")
    }
    $windowsChecks = @($selection.due)

    $batteryReportPath = if ($stateWritable) { Join-Path $logsDir "battery-report-$runStamp.html" } else { $null }

    $checkResults = [System.Collections.Generic.List[object]]::new()
    $checkResults.AddRange($invalidCatalogResults)
    if (-not $stateWritable) {
        $checkResults.Add((New-UnknownCheckResult `
                    -Entry ([pscustomobject]@{ id = 'state-location'; category = 'config'; needs_admin = $false }) `
                    -Summary ("State folder '$StateBase' is under a cloud sync root ($($stateLocation.Rule): " +
                    "'$($stateLocation.Folder)'); no state was written and no remediation ran.") `
                    -ErrorReason 'state_under_sync_root'))
    }
    $muteState = Get-MuteState -StateDir $stateDir
    $checkClock = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($entry in $windowsChecks) {
        $scriptPath = Join-Path $skillRoot $entry.script
        if (-not (Test-Path -LiteralPath $scriptPath)) {
            $stateScriptPath = Join-Path $StateBase $entry.script
            if (Test-Path -LiteralPath $stateScriptPath) { $scriptPath = $stateScriptPath }
        }
        if (-not (Test-Path -LiteralPath $scriptPath)) {
            $checkResults.Add((New-UnknownCheckResult -Entry $entry `
                        -Summary "Script not found: $($entry.script)" `
                        -ErrorReason 'script_missing'))
            Write-MachineHealthLog "check_skipped id=$($entry.id) reason=script_missing path=$scriptPath"
            continue
        }

        $muted = Get-MutedFindingKey -State $muteState -CheckId $entry.id
        $checkArgs = Get-CheckArgument -CheckId $entry.id -ScriptPath $scriptPath -RunLog $runLog `
            -BatteryReportPath $batteryReportPath -MutedKeys $muted -SampleSeconds $SampleSeconds
        Write-MachineHealthLog "check_dispatch id=$($entry.id) script=$($entry.script)"
        $dispatch = Invoke-CatalogCheck -Entry $entry -ScriptPath $scriptPath -Arguments $checkArgs `
            -ElapsedSec $checkClock.Elapsed.TotalSeconds
        $checkResults.Add($dispatch.result)
        if (-not $dispatch.ok) {
            Write-MachineHealthLog ("check_failed id=$($entry.id) reason=$($dispatch.reason) " +
                "elapsed_ms=$($dispatch.elapsed_ms)")
        } else {
            Write-MachineHealthLog ("check_ok id=$($entry.id) severity=$($dispatch.result.severity) " +
                "elapsed_ms=$($dispatch.elapsed_ms)")
        }
    }

    $elevatedChecks = @()
    if ($ElevatedResultPath) {
        $import = Import-ElevatedResult -Path $ElevatedResultPath -CheckResults $checkResults.ToArray() `
            -RunStart $runStart
        $checkResults = [System.Collections.Generic.List[object]]::new([object[]]$import.Results)
        $elevatedChecks = @($import.ElevatedChecks)
        $importOutcome = if ($import.Rejected) {
            "rejected reason=$($import.Rejected)"
        } else {
            "imported checks=$($elevatedChecks -join ',')"
        }
        Write-MachineHealthLog "elevated_result path=$ElevatedResultPath $importOutcome"
        foreach ($line in $import.Log) { Write-MachineHealthLog "elevated: $line" }
    }

    $ranCheckIds = @(Get-RanCheckId -CheckResults $checkResults.ToArray() `
            -DispatchedIds @($windowsChecks | ForEach-Object { [string]$_.id }) -ImportedIds $elevatedChecks)

    try {
        $checkResults = @(Invoke-TrendAnalysis -CheckResults $checkResults -HistoryTail $historyRecent)
    } catch {
        Write-MachineHealthLog "trend_analysis_failed $($_.Exception.Message)"
    }

    try {
        $checkResults = @(Invoke-FindingCorrelation -CheckResults $checkResults)
    } catch {
        Write-MachineHealthLog "correlation_failed $($_.Exception.Message)"
    }

    $approvalState = if ($stateWritable) {
        Get-ApprovalState -StateDir $stateDir -LogPath $runLog
    } else {
        Get-DefaultApprovalState
    }

    try {
        $checkResults = @(Invoke-CustomCheckClamp -CheckResults $checkResults -CustomIds $customIds `
                -HistoryTail $historyTail -ReviewedIds @(Get-ReviewedCheckId -State $approvalState))
    } catch {
        Write-MachineHealthLog "custom_clamp_failed $($_.Exception.Message)"
    }

    $remediationAttempts = [System.Collections.Generic.List[object]]::new()
    $skipReason = if ($effectiveDry) {
        'dry_run'
    } elseif ($userLoaded) {
        'user_load'
    } elseif (-not $stateWritable) {
        'state_location'
    } else {
        $null
    }
    $remediationsEnabled = $null -eq $skipReason
    $unapproved = [System.Collections.Generic.List[string]]::new()

    $todoPath = Get-TodoPath -StateBase $StateBase
    $queuedTodoTitles = [System.Collections.Generic.List[string]]::new()

    function Invoke-Remediation {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)] [string] $Script,
            [Parameter(Mandatory = $false)] [string] $FindingJson,
            [hashtable] $ExtraArgs = @{}
        )

        $scriptPath = Join-Path $PSScriptRoot $Script
        if (-not (Test-Path -LiteralPath $scriptPath)) { return $null }
        try {
            $remArgs = $ExtraArgs.Clone()
            if ($FindingJson) { $remArgs['Finding'] = $FindingJson }
            $out = & $scriptPath @remArgs -InformationVariable remInfo
            foreach ($line in @($remInfo)) {
                Write-MachineHealthLog "remediation_info script=$Script $line"
            }
            $joined = ($out | Where-Object { $_ }) -join "`n"
            return $joined | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-MachineHealthLog "remediation_error script=$Script $($_.Exception.Message)"
            return $null
        }
    }

    if ($remediationsEnabled) {
        $servicesFinding = $checkResults | Where-Object id -EQ 'services' | Select-Object -First 1
        $restartApproved = Test-ApprovalGranted -State $approvalState -RemediationId 'restart-stopped-service'
        if ($servicesFinding -and $servicesFinding.severity -eq 'WARN' -and $restartApproved) {
            $findingJson = $servicesFinding | ConvertTo-Json -Depth 10 -Compress
            $exclusions = @(Get-ServiceExclusion -State $approvalState)
            $out = Invoke-Remediation -Script 'remediations\Restart-StoppedService.ps1' -FindingJson $findingJson `
                -ExtraArgs @{ ExcludedService = $exclusions }
            if ($out) {
                foreach ($att in @($out)) {
                    $remediationAttempts.Add($att)
                    Add-Content -LiteralPath $remedLog -Value ($att | ConvertTo-Json -Depth 10 -Compress) -Encoding utf8
                }
            }
        } elseif ($servicesFinding -and $servicesFinding.severity -eq 'WARN') {
            $unapproved.Add('restart-stopped-service')
        }

        $diskFinding = $checkResults | Where-Object id -EQ 'disk-space' | Select-Object -First 1
        $volumes = Get-SnapshotField (Get-SnapshotField $diskFinding 'detail') 'volumes'
        $lowVolumes = @($volumes | Where-Object { (Get-SnapshotField $_ 'severity') -in @('WARN', 'CRIT') })
        $lowSpace = $diskFinding -and $diskFinding.severity -in @('WARN', 'CRIT') -and $lowVolumes.Count -gt 0
        $clearApproved = Test-ApprovalGranted -State $approvalState -RemediationId 'clear-temp-files'
        if ($lowSpace -and $clearApproved) {
            $out = Invoke-Remediation -Script 'remediations\Clear-TempFiles.ps1'
            if ($out) {
                $remediationAttempts.Add($out)
                Add-Content -LiteralPath $remedLog `
                    -Value ($out | ConvertTo-Json -Depth 10 -Compress) -Encoding utf8
            }
        } elseif ($lowSpace) {
            $unapproved.Add('clear-temp-files')
        }
        if ($unapproved.Count -gt 0) {
            Write-MachineHealthLog "remediations_skipped reason=not_approved ids=$($unapproved -join ',')"
        }
    } else {
        Write-MachineHealthLog "remediations_skipped reason=$skipReason"
    }

    Merge-RemediationFailure -CheckResults $checkResults -Attempts @($remediationAttempts) -Elevated $elevated

    $restartedServices = @($remediationAttempts |
            Where-Object { $_.id -eq 'restart-stopped-service' -and $_.succeeded } |
            ForEach-Object target)
    foreach ($name in @(Get-RepeatedRestart -HistoryTail $historyTail -Restarted $restartedServices)) {
        Write-MachineHealthLog "remediation_repeated id=restart-stopped-service target=$name consecutive_runs=3"
        $proposalTitle = "Investigate service $name, restarted in 3 consecutive runs"
        $proposal = ("The audit restarted $name in this run and in the two runs before it. " +
            'Find out why the service keeps stopping.')
        try {
            if (Add-TodoProposal -TodoPath $todoPath -Title $proposalTitle -Body $proposal) {
                $queuedTodoTitles.Add($proposalTitle)
            }
        } catch {
            Write-MachineHealthLog "remediation_repeated_proposal_failed $($_.Exception.Message)"
        }
    }

    $discoveredChecks = @()
    try {
        $probes = @(Get-WindowsDiscoveryProbe -ExistingCheckId @($validatedChecks | ForEach-Object id))
        $discoveredChecks = @(Invoke-Discovery -Catalog $validatedChecks -ProbeResults $probes -MaxProposals 3)
    } catch {
        Write-MachineHealthLog "discovery_failed $($_.Exception.Message)"
    }

    if ($RunMode -eq 'first-run' -and $stateWritable) {
        try {
            $hasWingetModule = $null -ne (Get-Module -ListAvailable Microsoft.WinGet.Client `
                    -ErrorAction SilentlyContinue)
            if (-not $hasWingetModule) {
                $proposalTitle = 'First-run proposal: install Microsoft.WinGet.Client module'
                $proposal = @'
The winget-upgrades check prefers the official Microsoft.WinGet.Client
PowerShell module (v1.12+) for authoritative, localization-safe upgrade
data. The text-parse fallback is fragile on non-English Windows. To
upgrade coverage:

    Install-Module Microsoft.WinGet.Client -Scope CurrentUser -Force

This is a proposal only. Per SKILL.md, the skill never auto-installs
modules. Harmless to ignore.
'@
                if (Add-TodoProposal -TodoPath $todoPath -Title $proposalTitle -Body $proposal) {
                    $queuedTodoTitles.Add($proposalTitle)
                }
                Write-StderrBanner -Line @(
                    '[machine-health] First-run proposal: install Microsoft.WinGet.Client'
                    '[machine-health] for authoritative winget data.'
                    "[machine-health] See: $todoPath"
                )
                Write-MachineHealthLog "first_run_proposed_winget_client_module todo_path=$todoPath"
            }
        } catch {
            Write-MachineHealthLog "first_run_proposal_failed $($_.Exception.Message)"
        }
    }

    $severityCounts = @{}
    $totalBySeverity = @{ OK = 0; INFO = 0; WARN = 0; CRIT = 0; UNKNOWN = 0 }
    foreach ($r in $checkResults) {
        $cat = $r.category
        if (-not $severityCounts.ContainsKey($cat)) {
            $severityCounts[$cat] = @{ OK = 0; INFO = 0; WARN = 0; CRIT = 0; UNKNOWN = 0 }
        }
        $severityCounts[$cat][$r.severity]++
        $totalBySeverity[$r.severity]++
    }

    $succeededCount = @($remediationAttempts | Where-Object succeeded).Count
    $remediationCounts = @{
        attempted = $remediationAttempts.Count
        succeeded = $succeededCount
        failed    = $remediationAttempts.Count - $succeededCount
    }

    $runEnd = Get-Date
    $durationSeconds = [math]::Round(($runEnd - $runStart).TotalSeconds, 1)

    $urlsCalled = @()
    if ($runLog) {
        try {
            $runStartOffset = [DateTimeOffset]::Parse($runId)
            $urlsCalled = @(Read-EgressLog -LogPath $runLog |
                    Where-Object {
                        $parsed = [DateTimeOffset]::MinValue
                        if ([DateTimeOffset]::TryParse($_.timestamp, [ref]$parsed)) {
                            $parsed -ge $runStartOffset
                        } else {
                            Write-MachineHealthLog "urls_called_unparsable_timestamp $($_.timestamp)"
                            $false
                        }
                    } |
                    ForEach-Object { $_.uri } |
                    Sort-Object -Unique)
        } catch {
            Write-MachineHealthLog "urls_called_parse_failed $($_.Exception.Message)"
        }
    }

    $reportPath = Join-Path $reportsDir "health-$runStamp.md"
    $latestPath = Join-Path $stateDir 'latest.json'
    $discovery = @{}
    if ($Scheduled) {
        $discovery = @{
            NewFindingKeys = @(Get-NewFindingKey -PreviousPath $latestPath -Checks @($checkResults))
            DiscoveryPath  = Join-Path $reportsDir "discovery-$runStamp.md"
        }
    }
    $snapshot = New-RunSnapshot @discovery -RunId $runId -HostName $hostname -OsVersion $osVersion -Elevated $elevated `
        -RunMode $RunMode -DryRun $effectiveDry -Checks @($checkResults) -Remediations @($remediationAttempts) `
        -DiscoveredChecks @($discoveredChecks) -UrlsCalled @($urlsCalled) -DurationSeconds $durationSeconds `
        -RunStamp $runStamp -ReportPath $reportPath `
        -PagePath (Get-CheckupViewPath -StateBase $StateBase -RunStamp $runStamp) `
        -CadenceDeferredCount @($selection.skipped).Count
    if ($ElevatedResultPath) { $snapshot['elevated_checks'] = $elevatedChecks }

    if ($stateWritable) {
        $snapshot | ConvertTo-Json -Depth 20 | Out-File -LiteralPath $latestPath -Encoding utf8 -Force
        Write-MachineHealthLog "wrote_latest_json path=$latestPath"
    }

    $topMetrics = ConvertTo-TopMetric -CheckResults $checkResults
    $checkSeverities = [ordered]@{}
    foreach ($r in $checkResults) {
        if ($ranCheckIds -contains $r.id) { $checkSeverities[$r.id] = $r.severity }
    }

    $historyLine = [ordered]@{
        run_id             = $runId
        hostname           = $hostname
        os                 = 'windows'
        elevated           = $elevated
        severity_counts    = $severityCounts
        remediation_counts = $remediationCounts
        restarted_services = $restartedServices
        duration_seconds   = $durationSeconds
        checks_ran         = @($ranCheckIds)
        check_severities   = $checkSeverities
        top_metrics        = $topMetrics
    }
    $historyJson = $historyLine | ConvertTo-Json -Depth 10 -Compress
    if ($stateWritable) {
        Add-Content -LiteralPath $historyPath -Value $historyJson -Encoding utf8
        Write-MachineHealthLog "appended_history path=$historyPath"
    }

    $oneLine = ("$($totalBySeverity.CRIT) CRIT, $($totalBySeverity.WARN) WARN, " +
        "$($totalBySeverity.INFO) INFO, $($totalBySeverity.OK) OK, " +
        "$($totalBySeverity.UNKNOWN) UNKNOWN")

    function Format-Finding {
        [CmdletBinding()]
        [OutputType([string])]
        param([Parameter(Mandatory = $true)] $Result)

        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("#### $(Format-CheckLabel -Id $Result.id -CustomIds $customIds) - $($Result.summary)")
        $lines.Add('')
        $lines.Add("**Severity:** $($Result.severity)")
        $lines.Add('')
        $hasHistory = $Result.PSObject.Properties['trend'] -and $Result.trend -and $Result.trend.last_run
        if ($Result.severity -in @('WARN', 'CRIT') -and -not $hasHistory) {
            $lines.Add('_No trend history for this check; single reading._')
            $lines.Add('')
        }
        if ($Result.notes) {
            $lines.Add("_Note: $($Result.notes)_")
            $lines.Add('')
        }
        $detailTable = ConvertTo-DetailMarkdown -Detail $Result.detail
        if ($detailTable) {
            $lines.Add($detailTable)
            $lines.Add('')
        }
        if ($Result.commands -and $Result.commands.Count -gt 0) {
            $lines.Add('**Reproduce:**')
            $lines.Add('')
            $lines.Add('```powershell')
            foreach ($c in $Result.commands) { $lines.Add($c) }
            $lines.Add('```')
            $lines.Add('')
        }
        return ($lines -join "`n")
    }

    function Format-Section {
        [CmdletBinding()]
        [OutputType([string])]
        param([Parameter(Mandatory = $true)] [string] $Severity)

        $items = @($checkResults | Where-Object { $_.severity -eq $Severity })
        if ($items.Count -eq 0) { return '_No findings at this severity._' }
        return (($items | ForEach-Object { Format-Finding -Result $_ }) -join "`n`n")
    }

    $okList = @($checkResults |
            Where-Object { $_.severity -eq 'OK' } |
            ForEach-Object { "- **$(Format-CheckLabel -Id $_.id -CustomIds $customIds)** - $($_.summary)" }) -join "`n"
    if (-not $okList) { $okList = '_none_' }

    $glanceRows = @($checkResults | ForEach-Object {
            ("| $($_.category) | $(Format-CheckLabel -Id $_.id -CustomIds $customIds) | **$($_.severity)** | " +
            "$($_.summary) | $(Format-TrendCell -Result $_) |")
        }) -join "`n"
    $glanceTable = @"
| Category | Check | Severity | Summary | Trend |
|---|---|---|---|---|
$glanceRows
"@

    $remediationsSection = if ($remediationAttempts.Count -eq 0) {
        if (-not $remediationsEnabled) {
            $reason = @{
                dry_run        = 'dry-run mode'
                user_load      = 'user load detected'
                state_location = 'state folder under a cloud sync root'
            }[$skipReason]
            "_No remediations attempted ($reason)._"
        } elseif ($unapproved.Count -gt 0) {
            "_No remediations attempted (not approved: $($unapproved -join ', '))._"
        } else {
            '_No remediation conditions met this run._'
        }
    } else {
        $lines = @($remediationAttempts | ForEach-Object {
                $mark = if ($_.succeeded) { 'OK' } else { 'FAIL' }
                "- **$mark** $($_.id) - $($_.target)"
            })
        if ($unapproved.Count -gt 0) { $lines += "`n_Not attempted (not approved: $($unapproved -join ', '))._" }
        $lines -join "`n"
    }

    $discoverySection = Get-DiscoveryMarkdown -Proposals $discoveredChecks
    if ($Scheduled -and $stateWritable) {
        $discoverySection += "`n`nResearch notes on this run's new findings: ``$($discovery.DiscoveryPath)``"
    }
    $openQuestions = Get-OpenQuestionsMarkdown -QueuedTitle $queuedTodoTitles.ToArray() -TodoPath $todoPath

    $appendixSection = try {
        ConvertTo-AppendixMarkdown -CheckResults $checkResults
    } catch {
        Write-MachineHealthLog "appendix_render_failed $($_.Exception.Message)"
        '_Appendix render failed; see run log._'
    }

    $deltaLine = try {
        Get-RunDelta -HistoryTail $historyTail -CurrentSeverityCounts $severityCounts `
            -SkippedCount $snapshot.cadence_deferred_count
    } catch {
        Write-MachineHealthLog "delta_compute_failed $($_.Exception.Message)"
        'see state/history.jsonl for comparison'
    }

    function Get-ReportTemplate {
        [CmdletBinding()]
        [OutputType([string])]
        param([Parameter(Mandatory = $true)] [string] $TemplatePath)

        if (-not (Test-Path -LiteralPath $TemplatePath)) {
            return "# Machine health -- {{hostname}}`n`n{{severity_counts_oneline}}"
        }

        $raw = Get-Content -LiteralPath $TemplatePath -Raw

        $match = [regex]::Match($raw, '(?ms)^```markdown\s*\r?\n(.*?)\r?\n```\s*$')
        return $match.Success ? $match.Groups[1].Value : $raw
    }

    $report = Get-ReportTemplate -TemplatePath (Join-Path $skillRoot 'reference\shared\report-template.md')
    $durationHuman = if ($durationSeconds -lt 60) {
        "$([int]$durationSeconds)s"
    } else {
        "$([int]($durationSeconds / 60))m $([int]($durationSeconds % 60))s"
    }

    $elevationCoverage = try {
        Get-ElevationCoverageMarkdown -Elevated $elevated -Matrix (Get-ElevationMatrix)
    } catch {
        Write-MachineHealthLog "elevation_coverage_failed $($_.Exception.Message)"
        '_Elevation coverage not rendered._'
    }

    $elevatedLabel = $elevated ? 'yes' : "no - $(@(Get-ElevationMatrix).Count) admin-gated capabilities skipped"

    $replacements = @{
        '{{hostname}}'                 = $hostname
        '{{os}}'                       = 'windows'
        '{{os_version}}'               = $osVersion
        '{{run_id}}'                   = $runId
        '{{run_id_date}}'              = $runDate
        '{{run_duration_seconds}}'     = $durationHuman
        '{{elevated}}'                 = $elevatedLabel
        '{{elevation_coverage}}'       = $elevationCoverage
        '{{severity_counts_oneline}}'  = $oneLine
        '{{delta_vs_prior_oneline}}'   = $deltaLine
        '{{at_a_glance_table}}'        = $glanceTable
        '{{crit_findings}}'            = Format-Section 'CRIT'
        '{{warn_findings}}'            = Format-Section 'WARN'
        '{{info_findings}}'            = Format-Section 'INFO'
        '{{unknown_checks}}'           = Format-Section 'UNKNOWN'
        '{{ok_count}}'                 = [string]$totalBySeverity.OK
        '{{ok_checks_collapsed}}'      = $okList
        '{{remediations_section}}'     = $remediationsSection
        '{{discovery_section}}'        = $discoverySection
        '{{open_questions}}'           = $openQuestions
        '{{appendix}}'                 = $appendixSection
    }
    foreach ($k in $replacements.Keys) {
        $report = $report.Replace($k, [string]$replacements[$k])
    }

    $report | Out-File -LiteralPath $reportPath -Encoding utf8 -Force
    Write-MachineHealthLog "wrote_report path=$reportPath"

    $pagePath = Publish-CheckupView -StateWritable $stateWritable -StateBase $StateBase -LatestPath $latestPath `
        -RunStamp $runStamp -ReportPath $reportPath
    Write-MachineHealthLog "run_end run_id=$runId duration_seconds=$durationSeconds"

    if ($Human) {
        Write-Output "machine-health report: $reportPath"
        Write-Output "  severity: $oneLine"
        Write-Output "  duration: $durationHuman"
        Write-Output ($stateWritable ? "  snapshot: $latestPath" : ('  snapshot: not written (state folder under a ' +
                'cloud sync root)'))
        if ($pagePath) { Write-Output "  page: $pagePath" }
    } else {
        $snapshot | ConvertTo-Json -Depth 20
    }
} finally {
    if ($runLock) { $runLock.Dispose() }
    foreach ($k in $logDefaultKeys) {
        if ($savedLogDefaults.ContainsKey($k)) {
            $PSDefaultParameterValues[$k] = $savedLogDefaults[$k]
        } else {
            $PSDefaultParameterValues.Remove($k)
        }
    }
}
