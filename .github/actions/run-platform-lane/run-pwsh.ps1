param()
$ErrorActionPreference = 'Stop'

$lane = $env:LANE
$planFile = $env:RUN_PLATFORM_LANE_PLAN_FILE
if (-not $planFile) { $planFile = 'scripts/test-windows-plan.txt' }
$laneKeys = foreach ($line in Get-Content -LiteralPath $planFile) {
    $fields = -split ($line -replace '#.*')
    if ($fields.Count -ge 2 -and $fields[0] -ceq $lane) { $fields[1] }
}
$steps = ConvertFrom-Json -InputObject $env:STEPS_JSON
$dryRun = $env:RUN_PLATFORM_LANE_DRY_RUN -eq '1'
$assembledRoot = $null
if (-not $dryRun -and (Test-Path -LiteralPath '.dist/test-root/plugins')) {
    $assembledRoot = '.dist/test-root'
}

function Resolve-PluginPath {
    param([string]$Path)
    if ($assembledRoot -and $Path.StartsWith('plugins/')) {
        return "$assembledRoot/$Path"
    }
    return $Path
}

function Invoke-EnsurePester {
    if ($dryRun) {
        Write-Output 'DRY_RUN: ensure_pester'
        return
    }
    & (Join-Path $PSScriptRoot 'ensure-pester.ps1')
}

function Invoke-PwshStep {
    param([string]$Key, [string]$File, [string[]]$Arguments, [switch]$NeedsPester)
    Write-Output "::group::${lane}: ${Key}"
    if ($NeedsPester) { Invoke-EnsurePester }
    if ($dryRun) {
        $shown = if ($PSBoundParameters.ContainsKey('Arguments')) { "$File $Arguments" } else { $File }
        Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $shown"
    } else {
        & pwsh -NoProfile -NonInteractive -File $File @Arguments
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    Write-Output '::endgroup::'
}

foreach ($key in $steps) {
    if ($laneKeys -cnotcontains $key) { continue }
    $path, $part = $key -split '@', 2
    switch ($path) {
        'plugins/machine-health/skills/audit/scripts/run-tests.ps1' {
            $partArgs = if ($part) { '-Part', $part } else { @() }
            Invoke-PwshStep $key (Resolve-PluginPath $path) -Arguments $partArgs -NeedsPester
        }
        'plugins/gaming/skills/dlss5/scripts/Invoke-Dlss5Mod.ps1' {
            Invoke-PwshStep $key (Resolve-PluginPath $path) -Arguments '-Verb', 'selftest'
        }
        'plugins/kindle-dedrm/skills/manage/tests' {
            Invoke-PwshStep $key (Join-Path $PSScriptRoot 'run-kindle-pester.ps1') -NeedsPester
        }
    }
}
