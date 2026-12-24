#Requires -Version 7.4

function Invoke-CheckWithTimeout {
    [CmdletBinding()]
    [OutputType([hashtable])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseUsingScopeModifierInNewRunspaces', '',
        Justification = 'false-positive: the param block binds each variable from -ArgumentList.')]
    param(
        [Parameter(Mandatory = $true)] [string] $ScriptPath,
        [int] $TimeoutSec = 90,
        [hashtable] $Arguments = @{}
    )
    $jobSw = [System.Diagnostics.Stopwatch]::StartNew()
    $job = Start-Job -ScriptBlock {
        param($ScriptToRun, $ArgMap, $ModulePath)
        $env:PSModulePath = $ModulePath
        & $ScriptToRun @ArgMap
    } -ArgumentList $ScriptPath, $Arguments, $env:PSModulePath
    $completed = Wait-Job -Job $job -Timeout $TimeoutSec
    $jobSw.Stop()
    $elapsedMs = [int]$jobSw.ElapsedMilliseconds
    if (-not $completed) {
        Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue | Out-Null
        return @{ ok = $false; reason = 'timeout'; elapsed_ms = $elapsedMs }
    }
    $outputLines = Receive-Job -Job $job -ErrorAction SilentlyContinue
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue | Out-Null
    $joined = ($outputLines | Where-Object { $_ }) -join "`n"
    if ([string]::IsNullOrWhiteSpace($joined)) {
        return @{ ok = $false; reason = 'no_output'; elapsed_ms = $elapsedMs }
    }
    try {
        $parsed = $joined | ConvertFrom-Json -ErrorAction Stop
        return @{ ok = $true; result = $parsed; elapsed_ms = $elapsedMs }
    } catch {
        return @{
            ok         = $false
            reason     = 'invalid_json'
            raw_output = $joined
            error      = $_.Exception.Message
            elapsed_ms = $elapsedMs
        }
    }
}
