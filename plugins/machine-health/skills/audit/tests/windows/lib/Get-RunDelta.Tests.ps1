#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-RunDelta.ps1'

    function Build-PriorRun {
        param([string] $RunId, [hashtable] $SeverityCountsByCategory)
        $byCategory = [ordered]@{}
        foreach ($category in $SeverityCountsByCategory.Keys) {
            $byCategory[$category] = [pscustomobject]$SeverityCountsByCategory[$category]
        }
        [pscustomobject]@{ run_id = $RunId; severity_counts = [pscustomobject]$byCategory }
    }

    function Build-Count {
        param([int] $Ok = 0, [int] $Warn = 0)
        @{ OK = $Ok; WARN = $Warn; INFO = 0; CRIT = 0; UNKNOWN = 0 }
    }
}

Describe 'Get-RunDelta' -Tag 'lib' {
    It 'says "no prior runs" when history is empty' {
        $current = @{ storage = @{ OK = 1; WARN = 0 } }
        Get-RunDelta -HistoryTail @() -CurrentSeverityCounts $current | Should -Be 'no prior runs'
    }

    It 'reports "no change" when totals match' {
        $prior = Build-PriorRun -RunId '2026-04-22T00:00:00-04:00' -SeverityCountsByCategory @{
            storage = (Build-Count -Ok 1)
        }
        $current = @{ storage = (Build-Count -Ok 1) }
        Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts $current | Should -Match 'no change'
    }

    It 'reports deltas when totals change' {
        $prior = Build-PriorRun -RunId '2026-04-22T00:00:00-04:00' -SeverityCountsByCategory @{
            storage  = (Build-Count -Ok 1)
            security = (Build-Count -Ok 1)
        }
        $current = @{
            storage  = (Build-Count -Warn 1)
            security = (Build-Count -Ok 1)
        }
        $delta = Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts $current
        $delta | Should -Match 'WARN \+1'
        $delta | Should -Match 'OK -1'
    }

    It 'uses the most recent (last) history entry as baseline, not the oldest (regression)' {
        $oldest = Build-PriorRun -RunId '2026-04-20T00:00:00-04:00' -SeverityCountsByCategory @{
            storage = (Build-Count -Warn 2)
        }
        $newest = Build-PriorRun -RunId '2026-04-23T00:00:00-04:00' -SeverityCountsByCategory @{
            storage = (Build-Count -Ok 2)
        }
        $current = @{ storage = (Build-Count -Ok 2) }
        $delta = Get-RunDelta -HistoryTail @($oldest, $newest) -CurrentSeverityCounts $current
        $delta | Should -Match 'no change vs 2026-04-23'
    }

    It 'names the prior date when the run id was read back from JSON' {
        $prior = '{"run_id":"2026-04-22T12:00:00.0000000Z","severity_counts":{"storage":{"OK":1}}}' | ConvertFrom-Json
        $delta = Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts @{ storage = @{ OK = 1 } }
        $delta | Should -Match '^no change vs 2026-04-22$'
    }

    It 'names the prior run in ISO form when it has no severity counts' {
        $prior = '{"run_id":"2026-04-22T12:00:00.0000000Z"}' | ConvertFrom-Json
        $delta = Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts @{}
        $delta | Should -Be 'no comparable data in prior run 2026-04-22T12:00:00.0000000Z'
    }

    It 'discloses cadence-deferred checks so a skip-driven total drop is not read as a health delta' {
        $prior = Build-PriorRun -RunId '2026-04-22T00:00:00-04:00' -SeverityCountsByCategory @{
            security = (Build-Count -Ok 2)
        }
        $current = @{ security = (Build-Count -Ok 1) }
        $delta = Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts $current -SkippedCount 1
        $delta | Should -Match 'OK -1'
        $delta | Should -Match '1 cadence-deferred check not compared'
    }

    It 'adds no disclosure when nothing was cadence-deferred' {
        $prior = Build-PriorRun -RunId '2026-04-22T00:00:00-04:00' -SeverityCountsByCategory @{
            storage = (Build-Count -Ok 1)
        }
        $current = @{ storage = (Build-Count -Ok 1) }
        $delta = Get-RunDelta -HistoryTail @($prior) -CurrentSeverityCounts $current -SkippedCount 0
        $delta | Should -Not -Match 'cadence-deferred'
    }
}
