#Requires -Version 7.4
<#
.SYNOPSIS
Writes the monthly wrapper and its scheduled-settings.json deny boundary into
<StateBase>/scheduler/, and tells whether existing copies are current.

.DESCRIPTION
setup's schedule step writes both copies with Install-MonthlyRun, and its check
step compares them with Test-MonthlyRunCurrent: a plugin update that changes
either template leaves the installed copy stale until check refreshes it or
schedule runs again. Each copy is written through Write-StateFile, so an
interrupted write leaves the old copy or the new one, never a partial file.
#>

Set-StrictMode -Version 3.0

$script:MonthlyRunTemplate = Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/monthly-run.ps1'
$script:ScheduledSettingsTemplate = Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/scheduled-settings.json'
. (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'audit/scripts/windows/lib/Write-StateFile.ps1')

function Install-MonthlyRun {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $StateBase
    )

    $dir = (New-Item -ItemType Directory -Force -Path (Join-Path $StateBase 'scheduler')).FullName
    $wrapper = Join-Path $dir 'monthly-run.ps1'
    $settings = Join-Path $dir 'scheduled-settings.json'
    $wrapperText = [System.IO.File]::ReadAllText($script:MonthlyRunTemplate)
    $settingsText = [System.IO.File]::ReadAllText($script:ScheduledSettingsTemplate)
    $null = Write-StateFile -Path $wrapper -Update { $wrapperText }.GetNewClosure()
    $null = Write-StateFile -Path $settings -Update { $settingsText }.GetNewClosure()
    [pscustomobject]@{ WrapperPath = $wrapper; SettingsPath = $settings }
}

function Test-MonthlyRunCurrent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $StateBase
    )

    $wrapper = Join-Path $StateBase 'scheduler/monthly-run.ps1'
    $settings = Join-Path $StateBase 'scheduler/scheduled-settings.json'
    $wrapperMatches = (Test-Path -LiteralPath $wrapper -PathType Leaf) -and
        [System.IO.File]::ReadAllText($wrapper) -ceq [System.IO.File]::ReadAllText($script:MonthlyRunTemplate)
    $settingsMatches = (Test-Path -LiteralPath $settings -PathType Leaf) -and
        [System.IO.File]::ReadAllText($settings) -ceq [System.IO.File]::ReadAllText($script:ScheduledSettingsTemplate)
    [pscustomobject]@{
        WrapperCurrent  = $wrapperMatches -and $settingsMatches
        SettingsCurrent = $settingsMatches
    }
}
