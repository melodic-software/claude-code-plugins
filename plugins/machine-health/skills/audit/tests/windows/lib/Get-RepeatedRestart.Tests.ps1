#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-RepeatedRestart.ps1' -MockHelpers
}

Describe 'Get-RepeatedRestart' -Tag 'lib' {
    It 'returns <Expected> after runs <History>' -ForEach @(
        @{
            History  = @('{"restarted_services":["svc-a"]}', '{"restarted_services":["svc-a","svc-b"]}')
            Expected = @('svc-a')
        }
        @{
            History  = @(
                '{"restarted_services":["svc-a"]}', '{"restarted_services":["svc-a"]}', '{"restarted_services":[]}'
            )
            Expected = @()
        }
        @{ History = @('{"run_id":"old"}', '{"restarted_services":["svc-a"]}'); Expected = @() }
        @{ History = @('{"restarted_services":["svc-a"]}'); Expected = @() }
    ) {
        $tail = @($History | ConvertFrom-Json)
        @(Get-RepeatedRestart -HistoryTail $tail -Restarted @('svc-a', 'svc-b')) | Should -Be $Expected
    }
}
