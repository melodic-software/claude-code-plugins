#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Assert-CheckResult.ps1')

function New-HealthResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'false-positive: builds an object in memory; custom checks call it by this name.')]
    param(
        [Parameter(Mandatory = $true)] [string] $Id,
        [Parameter(Mandatory = $true)] [string] $Category,
        [Parameter(Mandatory = $true)] [ValidateSet('windows', 'macos', 'linux')] [string] $Os,
        [Parameter(Mandatory = $true)] [ValidateSet('OK', 'INFO', 'WARN', 'CRIT', 'UNKNOWN')] [string] $Severity,
        [Parameter(Mandatory = $true)] [string] $Summary,
        [hashtable] $Detail,
        [string[]] $Commands,
        [bool] $NeedsAdmin = $false,
        [bool] $RanSuccessfully = $true,
        [int] $DurationMs = 0,
        [hashtable] $Trend,
        [string] $Notes,
        [string] $ErrorMessage,
        [string[]] $AdminFields
    )

    $commandsNormalized = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $Commands) { $commandsNormalized.AddRange($Commands) }
    $detailNormalized = $Detail ?? @{}
    if ($Summary.Length -gt 240) { $Summary = $Summary.Substring(0, 237) + '...' }

    if ($AdminFields) {
        $detailNormalized['admin_fields'] = @($AdminFields)
    }

    $ordered = [ordered]@{
        id               = $Id
        category         = $Category
        os               = $Os
        ran_at           = (Get-Date).ToString('o')
        severity         = $Severity
        summary          = $Summary
        detail           = $detailNormalized
        commands         = $commandsNormalized
        needs_admin      = $NeedsAdmin
        ran_successfully = $RanSuccessfully
        duration_ms      = $DurationMs
        trend            = $Trend
        notes            = $Notes
        error            = $ErrorMessage
    }
    return [pscustomobject]$ordered
}

function ConvertTo-HealthFailureResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Id,
        [Parameter(Mandatory = $true)] [string] $Category,
        [Parameter(Mandatory = $true)] [string] $Summary,
        [Parameter(Mandatory = $true)] [System.Management.Automation.ErrorRecord] $ErrorRecord,
        [string[]] $Commands,
        [bool] $NeedsAdmin = $false,
        [string[]] $AdminFields
    )

    return New-HealthResult -Id $Id -Category $Category -Os 'windows' `
        -Severity 'UNKNOWN' -Summary $Summary -Commands $Commands `
        -NeedsAdmin $NeedsAdmin -RanSuccessfully $false `
        -ErrorMessage $ErrorRecord.Exception.Message `
        -AdminFields $AdminFields
}

Set-Alias -Name New-HealthFailureResult -Value ConvertTo-HealthFailureResult `
    -Description 'Earlier name, still called by custom checks copied from a shipped check.'

function Complete-HealthCheck {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] $Result,
        [Parameter(Mandatory = $true)] [System.Diagnostics.Stopwatch] $Stopwatch,
        [switch] $Human
    )

    $Stopwatch.Stop()
    $Result.duration_ms = [int]$Stopwatch.ElapsedMilliseconds
    $Result | Write-HealthResult -Human:$Human
}

function Write-HealthResult {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)] $Result,
        [switch] $Human
    )
    process {
        [void](Assert-CheckResult $Result -Because 'Write-HealthResult emit')

        if ($Human) {
            Write-Output "[$($Result.severity)] $($Result.id) - $($Result.summary)"
            if ($Result.notes) { Write-Output "  note: $($Result.notes)" }
            if ($Result.error) { Write-Output "  error: $($Result.error)" }
        } else {
            Write-Output ($Result | ConvertTo-Json -Depth 10 -Compress)
        }
    }
}
