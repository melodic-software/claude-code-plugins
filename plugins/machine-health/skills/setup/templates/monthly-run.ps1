#Requires -Version 7.4
<#
.SYNOPSIS
Monthly machine-health checkup for the Task Scheduler fallback: runs the audit
in print mode and records whether it really ran.

.DESCRIPTION
/machine-health:setup copies this file to <StateBase>/scheduler/monthly-run.ps1
and creates the task that runs it. It refuses to run from any folder not named
scheduler, so the copy in the plugin install never runs. <StateBase> is the
parent of that folder, and the run starts there.

The audit runs in auto mode so it can research new findings on the web
(https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode),
bounded by <StateBase>/scheduler/scheduled-settings.json (permissions.deny rules
covering custom check script writes, catalog overlay writes, approval/mute edits,
and elevated-pass commands), which the wrapper passes with --settings. If
scheduled-settings.json is missing, the wrapper refuses to start (fail closed).

The run counts as ok only when all of these hold: claude exits 0 within the
timeout, its JSON result has is_error false, the result's first line is the
short report's fixed first line naming latest.json's run_id, and that run_id
is later than this wrapper's start. An exit code alone is not trusted: print
mode can exit 0 without running the skill.

Writes, under <StateBase>/logs/: monthly-run-<runStamp>.status.json with
{ ok, exit_code, is_error, marker_found, latest_newer, timed_out, capped,
streams_incomplete, duration_ms, effort, model, cli_version }, written whole
under a temporary name and then renamed, plus whatever the run printed to stdout
(.stdout.json) and stderr (.stderr.log, which opens with the claude executable
the wrapper resolved).
streams_incomplete is true when a process the run left behind still held its
output open after the wait below. setup check reports the newest status file.
Exits 0 when ok, 1 otherwise, 2 when misplaced.

.PARAMETER ClaudeCommand
The claude executable, optionally followed by leading arguments. Tests pass a
shim here.

.PARAMETER TimeoutSeconds
How long the run may take before its process tree is stopped.

.PARAMETER StreamWaitSeconds
How long to keep reading output after the run exits or is stopped.

.PARAMETER Effort
Optional effort level to pass to claude via --effort (low, medium, high, xhigh,
or max). When omitted or empty, --effort is not passed and claude uses its
default or CLAUDE_CODE_EFFORT_LEVEL. When CLAUDE_CODE_EFFORT_LEVEL is set in
the run environment, it takes precedence over --effort in claude and in
status-file telemetry.
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()] [string[]] $ClaudeCommand = @('claude'),
    [ValidateRange(1, 86400)] [int] $TimeoutSeconds = 5400,
    [ValidateRange(1, 600)] [int] $StreamWaitSeconds = 30,
    [ValidateSet('', 'low', 'medium', 'high', 'xhigh', 'max')] [string] $Effort = ''
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

if ((Split-Path -Leaf $PSScriptRoot) -cne 'scheduler') {
    Write-Error ('monthly-run.ps1 runs only from <StateBase>/scheduler/, where /machine-health:setup copies it; ' +
        "found in '$PSScriptRoot'.") -ErrorAction Continue
    exit 2
}

$stateBase = Split-Path -Parent $PSScriptRoot
$logsDir = Join-Path $stateBase 'logs'
$settingsPath = Join-Path $PSScriptRoot 'scheduled-settings.json'
$marker = 'machine-health checkup '
$effortValue = if ([string]::IsNullOrEmpty($Effort)) { '' } else { $Effort.ToLowerInvariant() }
$auditArgs = @('-p', '/machine-health:audit on-demand --scheduled', '--permission-mode', 'auto', '--output-format',
    'json')
if ($effortValue) { $auditArgs += @('--effort', $effortValue) }

$start = [DateTimeOffset]::Now
$runStamp = $start.UtcDateTime.ToString('yyyy-MM-ddTHHmmssfffZ', [Globalization.CultureInfo]::InvariantCulture)
New-Item -ItemType Directory -Force -Path $logsDir | Out-Null
$logPrefix = Join-Path $logsDir "monthly-run-$runStamp"

function Get-JsonString {
    param($Node)
    if ($Node -is [System.Text.Json.Nodes.JsonValue] -and $Node.GetValueKind() -eq 'String') {
        $Node.GetValue[string]()
    } else {
        $null
    }
}

function Resolve-TelemetryEffort {
    param([string] $Explicit)
    if (-not [string]::IsNullOrWhiteSpace($env:CLAUDE_CODE_EFFORT_LEVEL)) {
        return $env:CLAUDE_CODE_EFFORT_LEVEL.Trim()
    }
    if (-not [string]::IsNullOrEmpty($Explicit)) { return $Explicit }
    return 'unset'
}

function Get-ClaudeCliVersion {
    param([string] $ExePath, [string[]] $LeadArgs, [string] $WorkingDir)
    $vp = $null
    try {
        $vpsi = [System.Diagnostics.ProcessStartInfo]::new($ExePath)
        foreach ($a in $LeadArgs) { $vpsi.ArgumentList.Add($a) }
        $vpsi.ArgumentList.Add('--version')
        $vpsi.WorkingDirectory = $WorkingDir
        $vpsi.UseShellExecute = $false
        $vpsi.RedirectStandardOutput = $true
        $vpsi.RedirectStandardError = $true
        $vpsi.StandardOutputEncoding = $vpsi.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
        $vp = [System.Diagnostics.Process]::Start($vpsi)
        $outTask = $vp.StandardOutput.ReadToEndAsync()
        $errTask = $vp.StandardError.ReadToEndAsync()
        if ($vp.WaitForExit(5000)) {
            [void][System.Threading.Tasks.Task]::WaitAll(@($outTask, $errTask), 1000)
            if ($vp.ExitCode -eq 0 -and $outTask.IsCompletedSuccessfully) {
                $firstLine = ($outTask.Result -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                        Select-Object -First 1)
                if ($firstLine) { return $firstLine.Trim() }
            }
        } else {
            $vp.Kill($true)
        }
    } catch {
        return $null
    } finally {
        if ($vp) { $vp.Dispose() }
    }
    return $null
}

$status = [ordered]@{
    ok                 = $false
    exit_code          = $null
    is_error           = $null
    marker_found       = $false
    latest_newer       = $false
    timed_out          = $false
    capped             = $false
    streams_incomplete = $false
    duration_ms        = $null
    effort             = Resolve-TelemetryEffort -Explicit $effortValue
    model              = $null
    cli_version        = $null
}
$text = @{ out = [System.Text.StringBuilder]::new(); err = [System.Text.StringBuilder]::new() }
$pending = @{}
$process = $null
try {
    if (-not (Test-Path -LiteralPath $settingsPath -PathType Leaf)) {
        throw ("scheduled-settings.json is missing beside monthly-run.ps1 ('$settingsPath'), so the scheduled " +
            'write boundary cannot be enforced and the run did not start; refresh with /machine-health:setup ' +
            'schedule or check')
    }
    $exe = Get-Command -Name $ClaudeCommand[0] -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $lead = @($ClaudeCommand | Select-Object -Skip 1)
    $allArgs = $lead + @('--settings', $settingsPath) + $auditArgs
    $viaCmd = $exe.Source -match '\.(cmd|bat)$'
    [void]$text.err.AppendLine('monthly-run: claude is ' +
        "$($exe.Source)$($viaCmd ? ', a batch file that cmd.exe runs' : '')")
    if ($viaCmd -and @($allArgs -match '[%&|<>^"]').Count) {
        throw 'an argument holds a character cmd.exe would rewrite (% & | < > ^ ")'
    }
    $status.cli_version = Get-ClaudeCliVersion -ExePath $exe.Source -LeadArgs $lead -WorkingDir $stateBase
    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe.Source)
    foreach ($a in $allArgs) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = $stateBase
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $psi.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
    $startedAtUtc = [DateTime]::UtcNow
    $deadlineAtUtc = $startedAtUtc.AddSeconds($TimeoutSeconds)
    $psi.Environment['MACHINE_HEALTH_STARTED_AT_UTC'] = $startedAtUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $psi.Environment['MACHINE_HEALTH_DEADLINE_UTC'] = $deadlineAtUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $psi.Environment['MACHINE_HEALTH_TIMEOUT_SECONDS'] = [string]$TimeoutSeconds
    $runClock = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $process = [System.Diagnostics.Process]::Start($psi)

        $readers = @{ out = $process.StandardOutput; err = $process.StandardError }
        $buffers = @{ out = [char[]]::new(4096); err = [char[]]::new(4096) }
        foreach ($k in $readers.Keys) { $pending[$k] = $readers[$k].ReadAsync($buffers[$k], 0, $buffers[$k].Length) }
        $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
        $drainBy = $null
        while ($true) {
            $now = [DateTime]::UtcNow
            if ($null -eq $drainBy -and -not $process.HasExited -and $now -ge $deadline) {
                $status.timed_out = $true
                $status.capped = $true
                $process.Kill($true)
            }
            if ($null -eq $drainBy -and ($status.timed_out -or $process.HasExited)) {
                $drainBy = $now.AddSeconds($StreamWaitSeconds)
            }
            $late = $null -ne $drainBy -and $now -ge $drainBy
            if ($pending.Count -eq 0) {
                if ($process.HasExited -or $late) { break }
                [void]$process.WaitForExit(200)
                continue
            }
            if ($late) { $status.streams_incomplete = $true; break }
            $keys = @($pending.Keys)
            $done = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]@(foreach ($k in $keys) {
                        $pending[$k]
                    }), 200)
            if ($done -lt 0) { continue }
            $k = $keys[$done]
            $read = $pending[$k].GetAwaiter().GetResult()
            if ($read -eq 0) {
                $pending.Remove($k)
            } else {
                [void]$text[$k].Append($buffers[$k], 0, $read)
                $pending[$k] = $readers[$k].ReadAsync($buffers[$k], 0, $buffers[$k].Length)
            }
        }
    } finally {
        $runClock.Stop()
        if ($process) { $status.duration_ms = [long]$runClock.ElapsedMilliseconds }
    }
    if (-not $status.timed_out) { $status.exit_code = $process.ExitCode }
} catch {
    [void]$text.err.Append("monthly-run: $($_.Exception.Message)")
}
$stdout = $text.out.ToString()

$runId = $null
try {
    $stream = [System.IO.File]::Open((Join-Path $stateBase 'state/latest.json'), 'Open', 'Read',
        [System.IO.FileShare]'ReadWrite, Delete')
    try { $latestText = [System.IO.StreamReader]::new($stream).ReadToEnd() } finally { $stream.Dispose() }
    $runId = Get-JsonString ([System.Text.Json.Nodes.JsonNode]::Parse($latestText)['run_id'])
    $status.latest_newer = $null -ne $runId -and
    [DateTimeOffset]::Parse($runId, [Globalization.CultureInfo]::InvariantCulture) -gt $start
} catch {
    [void]$text.err.Append("`nmonthly-run: latest.json run_id unreadable: $($_.Exception.Message)")
}

try {
    $reply = [System.Text.Json.Nodes.JsonNode]::Parse($stdout)
    if ($reply -is [System.Text.Json.Nodes.JsonObject]) {
        $isError = $reply['is_error']
        if ($isError -is [System.Text.Json.Nodes.JsonValue] -and $isError.GetValueKind() -in 'True', 'False') {
            $status.is_error = $isError.GetValue[bool]()
        }
        $result = Get-JsonString $reply['result']
        if ($null -ne $result -and $null -ne $runId) {
            $firstLine = ($result -split "`n", 2)[0].TrimEnd("`r")
            $status.marker_found = [regex]::IsMatch($firstLine,
                '^' + [regex]::Escape($marker) + '\S+ ' + [regex]::Escape($runId) + '\z')
        }
        if ($reply['modelUsage'] -is [System.Text.Json.Nodes.JsonObject]) {
            $modelKeys = @($reply['modelUsage'].GetEnumerator() | ForEach-Object { $_.Key } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object)
            if ($modelKeys.Count -gt 0) {
                $status.model = $modelKeys -join ','
            }
        }
    }
} catch {
    [void]$text.err.Append("`nmonthly-run: stdout is not the JSON result: $($_.Exception.Message)")
}
if ($null -eq $status.model -and -not [string]::IsNullOrWhiteSpace($env:ANTHROPIC_MODEL)) {
    $status.model = $env:ANTHROPIC_MODEL.Trim()
}

$status.ok = $status.exit_code -eq 0 -and $status.is_error -eq $false -and $status.marker_found -and
$status.latest_newer

[System.IO.File]::WriteAllText("$logPrefix.stdout.json", $stdout)
[System.IO.File]::WriteAllText("$logPrefix.stderr.log", $text.err.ToString())
[System.IO.File]::WriteAllText("$logPrefix.status.json.tmp", ($status | ConvertTo-Json))
[System.IO.File]::Move("$logPrefix.status.json.tmp", "$logPrefix.status.json")
if ($process -and $pending.Count -eq 0) { $process.Dispose() }
exit ($status.ok ? 0 : 1)
