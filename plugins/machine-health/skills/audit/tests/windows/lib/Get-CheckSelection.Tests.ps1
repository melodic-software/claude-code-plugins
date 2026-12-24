#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-CheckSelection.ps1'

    $script:Now = [datetime]::new(2026, 7, 12, 12, 0, 0, [System.DateTimeKind]::Utc)

    function Build-Check {
        param([string] $Id, [string] $Cadence)
        $o = [ordered]@{ id = $Id }
        if ($Cadence) { $o['cadence'] = $Cadence }
        [pscustomobject]$o
    }

    function Build-HistEntry {
        param([string] $RunId, [string[]] $ChecksRan)
        [pscustomobject]@{ run_id = $RunId; checks_ran = $ChecksRan }
    }

    function Select-SingleCheck {
        param([string] $LastRun, [string] $Id = 'cert-expiry', [string] $Cadence = 'monthly',
            [string] $RanId = $Id, [string] $RunMode = 'weekly')
        $checks = @(Build-Check -Id $Id -Cadence $Cadence)
        $hist = @(Build-HistEntry -RunId $LastRun -ChecksRan @($RanId))
        Get-CheckSelection -Checks $checks -RunMode $RunMode -HistoryTail $hist -Now $script:Now
    }

    function Get-DueId { param($Result) @($Result.due | ForEach-Object { $_.id }) }
}

Describe 'Get-CheckSelection -- non-weekly run modes run everything' -Tag 'lib' {
    It 'runs a recently-run monthly check on-demand' {
        $result = Select-SingleCheck -LastRun '2026-07-11T12:00:00Z' -RunMode 'on-demand'
        Get-DueId $result | Should -Contain 'cert-expiry'
        @($result.skipped).Count | Should -Be 0
    }

    It 'runs a recently-run monthly check on first-run' {
        $result = Select-SingleCheck -LastRun '2026-07-11T12:00:00Z' -RunMode 'first-run'
        Get-DueId $result | Should -Contain 'cert-expiry'
    }
}

Describe 'Get-CheckSelection -- weekly run cadence gating' -Tag 'lib' {
    It 'always runs a weekly-cadence (or cadence-absent) check' {
        $result = Select-SingleCheck -Id 'disk-space' -Cadence '' -LastRun '2026-07-11T12:00:00Z'
        Get-DueId $result | Should -Contain 'disk-space'
    }

    It 'defers a monthly check that ran within the monthly interval' {
        $result = Select-SingleCheck -LastRun '2026-07-02T12:00:00Z'
        Get-DueId $result | Should -Not -Contain 'cert-expiry'
        @($result.skipped).Count | Should -Be 1
        $result.skipped[0].id | Should -Be 'cert-expiry'
        $result.skipped[0].cadence | Should -Be 'monthly'
        $result.skipped[0].last_run | Should -Be '2026-07-02T12:00:00Z'
        $result.skipped[0].elapsed_days | Should -Be 10
    }

    It 'runs a monthly check whose last run is past the monthly interval' {
        $result = Select-SingleCheck -LastRun '2026-06-10T12:00:00Z'
        Get-DueId $result | Should -Contain 'cert-expiry'
        @($result.skipped).Count | Should -Be 0
    }

    It 'runs a monthly check with no recorded last run (safe default)' {
        $result = Select-SingleCheck -LastRun '2026-07-02T12:00:00Z' -RanId 'disk-space'
        Get-DueId $result | Should -Contain 'cert-expiry'
    }

    It 'runs a monthly check when the recorded last run is unparsable' {
        $result = Select-SingleCheck -LastRun 'not-a-timestamp'
        Get-DueId $result | Should -Contain 'cert-expiry'
    }

    It 'partitions a mixed set (weekly runs, monthly defers)' {
        $checks = @(
            Build-Check -Id 'disk-space'
            Build-Check -Id 'cert-expiry' -Cadence 'monthly'
        )
        $hist = @(Build-HistEntry -RunId '2026-07-05T12:00:00Z' -ChecksRan @('disk-space', 'cert-expiry'))
        $result = Get-CheckSelection -Checks $checks -RunMode 'weekly' -HistoryTail $hist -Now $script:Now
        Get-DueId $result | Should -Contain 'disk-space'
        Get-DueId $result | Should -Not -Contain 'cert-expiry'
    }
}
