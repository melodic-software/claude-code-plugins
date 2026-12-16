param()
$ErrorActionPreference = 'Stop'

$lane = $env:LANE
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
    $pair = "${lane}:${key}"
    switch ($pair) {
        'test-windows-rename-2:plugins/machine-health/skills/audit/scripts/run-tests.ps1' {
            Write-Output "::group::${lane}: ${key}"
            Invoke-EnsurePester
            if ($dryRun) {
                Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $key"
            } else {
                & pwsh -NoProfile -NonInteractive -File $key
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Write-Output '::endgroup::'
        }
        'test-windows-lib:plugins/gaming/skills/dlss5/scripts/Invoke-Dlss5Mod.ps1' {
            Write-Output "::group::${lane}: ${key}"
            if ($dryRun) {
                Write-Output "DRY_RUN: pwsh -NoProfile -NonInteractive -File $key -Verb selftest"
            } else {
                & pwsh -NoProfile -NonInteractive -File $key -Verb selftest
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Write-Output '::endgroup::'
        }
        'test-windows-lib:plugins/kindle-dedrm/skills/manage/tests' {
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
