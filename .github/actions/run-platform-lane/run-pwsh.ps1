param()
$ErrorActionPreference = 'Stop'

$lane = $env:LANE
$planFile = if ($env:RUN_PLATFORM_LANE_PLAN_FILE) { $env:RUN_PLATFORM_LANE_PLAN_FILE } else { 'scripts/test-windows-plan.txt' }
$laneKeys = foreach ($line in Get-Content -LiteralPath $planFile) {
    $fields = -split ($line -replace '#.*')
    if ($fields.Count -ge 2 -and $fields[0] -ceq $lane) { $fields[1] }
}
$steps = ConvertFrom-Json -InputObject $env:STEPS_JSON
$dryRun = $env:RUN_PLATFORM_LANE_DRY_RUN -eq '1'

function Invoke-EnsurePester {
    if ($dryRun) {
        Write-Output 'DRY_RUN: ensure_pester'
        return
    }
    & (Join-Path $PSScriptRoot 'ensure-pester.ps1')
}

foreach ($key in $steps) {
    if ($laneKeys -cnotcontains $key) { continue }
    $path, $part = $key -split '@', 2
    switch ($path) {
        'plugins/machine-health/skills/audit/scripts/run-tests.ps1' {
            Write-Output "::group::${lane}: ${key}"
            Invoke-EnsurePester
            $partArgs = if ($part) { '-Part', $part } else { @() }
            if ($dryRun) {
                Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $path $partArgs"
            } else {
                & pwsh -NoProfile -NonInteractive -File $path @partArgs
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Write-Output '::endgroup::'
        }
        'plugins/gaming/skills/dlss5/scripts/Invoke-Dlss5Mod.ps1' {
            Write-Output "::group::${lane}: ${key}"
            if ($dryRun) {
                Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $path -Verb selftest"
            } else {
                & pwsh -NoProfile -NonInteractive -File $path -Verb selftest
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Write-Output '::endgroup::'
        }
        'plugins/kindle-dedrm/skills/manage/tests' {
            Write-Output "::group::${lane}: ${key}"
            Invoke-EnsurePester
            if ($dryRun) {
                Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $(Join-Path $PSScriptRoot 'run-kindle-pester.ps1')"
            } else {
                & pwsh -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'run-kindle-pester.ps1')
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Write-Output '::endgroup::'
        }
    }
}
