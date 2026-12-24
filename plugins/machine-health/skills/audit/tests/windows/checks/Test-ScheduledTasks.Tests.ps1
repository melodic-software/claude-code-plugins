#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Check 'Test-ScheduledTasks' `
        -AsObject 'Invoke-ScheduledTasksAsObject'

    . $script:ScriptPath
}

Describe 'Test-ScheduledTasks -- baseline' -Tag 'check' {
    It 'emits a schema-valid CheckResult when Get-ScheduledTask returns no tasks' {
        Mock Get-ScheduledTask { @() }
        $result = Invoke-ScheduledTasksAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.id | Should -Be 'scheduled-tasks'
        $result.severity | Should -Be 'OK'
        $result.detail.failed_count | Should -Be 0
    }

    It 'emits UNKNOWN when Get-ScheduledTask throws' {
        Mock Get-ScheduledTask { throw 'Access denied' }
        $result = Invoke-ScheduledTasksAsObject
        $result.severity | Should -Be 'UNKNOWN'
        $result.ran_successfully | Should -BeFalse
    }
}

Describe 'Test-IsNeverRunScheduledTask -- helper' -Tag 'check' {
    It 'returns $true for $null TaskInfo (defensive)' {
        Test-IsNeverRunScheduledTask -TaskInfo $null | Should -BeTrue
    }

    It '<Case>' -ForEach @(
        @{
            Case     = 'returns $true when LastTaskResult = 267011 (SCHED_S_TASK_HAS_NOT_RUN)'
            Result   = 267011
            LastRun  = (Get-Date).AddHours(-1)
            Expected = $true
        }
        @{
            Case     = 'returns $true when LastRunTime = Win32 sentinel 1999-11-30'
            Result   = 1
            LastRun  = [datetime]'1999-11-30 00:00:00'
            Expected = $true
        }
        @{
            Case     = 'returns $true when LastRunTime = alternate sentinel 1899-12-30'
            Result   = 1
            LastRun  = [datetime]'1899-12-30 00:00:00'
            Expected = $true
        }
        @{ Case = 'returns $true when LastRunTime is $null'; Result = 1; LastRun = $null; Expected = $true }
        @{
            Case     = 'returns $false for a real recent failure (post-2000 LastRunTime, non-267011 result)'
            Result   = 1
            LastRun  = (Get-Date).AddHours(-1)
            Expected = $false
        }
        @{
            Case     = 'returns $false for SCHED_S_TASK_TERMINATED (267014) with real LastRunTime'
            Result   = 267014
            LastRun  = (Get-Date).AddDays(-2)
            Expected = $false
        }
    ) {
        $info = [pscustomobject]@{ LastTaskResult = $Result; LastRunTime = $LastRun }
        Test-IsNeverRunScheduledTask -TaskInfo $info | Should -Be $Expected
    }
}
