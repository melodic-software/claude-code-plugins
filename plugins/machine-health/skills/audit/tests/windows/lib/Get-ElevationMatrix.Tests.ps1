#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-ElevationMatrix.ps1'
}

Describe 'Get-ElevationMatrix' -Tag 'lib' {
    It 'returns at least one entry' {
        (Get-ElevationMatrix).Count | Should -BeGreaterThan 0
    }

    It 'every entry has Feature/CheckId/AdminRequired/Fields/Reason' {
        foreach ($entry in Get-ElevationMatrix) {
            $entry.PSObject.Properties['Feature'] | Should -Not -BeNullOrEmpty
            $entry.PSObject.Properties['CheckId'] | Should -Not -BeNullOrEmpty
            $entry.PSObject.Properties['AdminRequired'] | Should -Not -BeNullOrEmpty
            $entry.PSObject.Properties['Fields'] | Should -Not -BeNullOrEmpty
            $entry.PSObject.Properties['Reason'] | Should -Not -BeNullOrEmpty
        }
    }

    It 'every entry AdminRequired is $true (non-admin entries are not tracked here)' {
        foreach ($entry in Get-ElevationMatrix) {
            $entry.AdminRequired | Should -BeTrue
        }
    }

    It 'includes defender-exclusions (admin-gated for Get-MpPreference)' {
        $entry = Get-ElevationMatrix | Where-Object { $_.CheckId -eq 'defender-exclusions' }
        $entry | Should -Not -BeNullOrEmpty
        $entry.AdminRequired | Should -BeTrue
        $entry.Fields | Should -Contain 'unexpected_path_count'
    }

    It 'names the fields <CheckId> fills only when elevated' -ForEach @(
        @{ CheckId = 'disk-space'; Fields = @('temperature_c', 'wear_pct', 'read_errors_total', 'write_errors_total') }
        @{ CheckId = 'startup-items'; Fields = @('tasks_complete') }
        @{ CheckId = 'app-last-use'; Fields = @('prefetch_state', 'bam_state') }
        @{ CheckId = 'backup-status'; Fields = @('restore_points', 'system_image') }
        @{ CheckId = 'network-listeners'; Fields = @('unresolved_count') }
    ) {
        $entry = Get-ElevationMatrix | Where-Object { $_.CheckId -eq $CheckId }
        @($entry).Count | Should -Be 1
        $entry.Fields | Should -Be $Fields
    }
}
