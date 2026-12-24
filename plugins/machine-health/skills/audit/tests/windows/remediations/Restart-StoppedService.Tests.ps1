#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/remediations/Restart-StoppedService.ps1.

.DESCRIPTION
Pins four behaviors of the service-restart remediation:

1. Findings arrive through the -Finding parameter, as either a JSON
   string or a PSCustomObject. Reading them from
   [System.Console]::In.ReadToEnd() is unreliable under Start-Job
   isolation and certain PowerShell hosts.

2. Each target gets exactly one Start-Service attempt; already-
   running services are treated as success (idempotent).

3. Missing services produce an error result rather than throwing,
   so one bad entry doesn't break the whole remediation.

4. A service named in -ExcludedService (exact name, any case) is never
   started and gets no attempt record.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Remediation 'Restart-StoppedService'

    function Get-Service { param([string]$Name) }
    function Start-Service { param([string]$Name) }

    function Get-StoppedThenRunningMock {
        param([Parameter(Mandatory)] [int] $StoppedCalls)
        $state = @{ count = 0; stopped = $StoppedCalls }
        return {
            $state.count++
            $status = if ($state.count -le $state.stopped) { 'Stopped' } else { 'Running' }
            [pscustomobject]@{ Name = $Name; Status = $status; StartType = 'Automatic' }
        }.GetNewClosure()
    }

    function Invoke-RestartAsObject {
        param(
            [string]$ServiceName,
            [string]$FindingJson,
            $Finding
        )
        $raw = if ($ServiceName) {
            & $script:ScriptPath -ServiceName $ServiceName
        } elseif ($FindingJson) {
            & $script:ScriptPath -Finding $FindingJson
        } else {
            & $script:ScriptPath -Finding $Finding
        }
        return ConvertFrom-CheckOutput $raw
    }
}

Describe 'Restart-StoppedService -- -ServiceName parameter' -Tag 'remediation' {
    BeforeEach {
        Mock Start-Service {}
        Mock Start-Sleep {}
    }

    It 'starts a stopped service and reports success' {
        Mock Get-Service (Get-StoppedThenRunningMock -StoppedCalls 1)

        $attempts = @(Invoke-RestartAsObject -ServiceName 'Spooler')
        @($attempts).Count | Should -Be 1
        $attempts[0].succeeded | Should -BeTrue
        Should -Invoke Start-Service -Times 1
    }

    It 'reports failure when Start-Service throws' {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'BadService'; Status = 'Stopped'; StartType = 'Automatic' }
        }
        Mock Start-Service { throw 'Access denied' }

        $attempts = @(Invoke-RestartAsObject -ServiceName 'BadService')
        $attempts[0].succeeded | Should -BeFalse
        $attempts[0].error | Should -Match 'Access denied'
        $attempts[0].error_code | Should -BeNullOrEmpty
    }

    It 'reports the Win32 error code under a Start-Service failure' {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'BadService'; Status = 'Stopped'; StartType = 'Automatic' }
        }
        Mock Start-Service {
            throw [System.InvalidOperationException]::new('Cannot open service', [System.ComponentModel.Win32Exception]::new(5))
        }

        $attempts = @(Invoke-RestartAsObject -ServiceName 'BadService')
        $attempts[0].succeeded | Should -BeFalse
        $attempts[0].error_code | Should -Be 5
    }

    It 'treats already-running services as success (idempotent)' {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'AlreadyRunning'; Status = 'Running'; StartType = 'Automatic' }
        }

        $attempts = @(Invoke-RestartAsObject -ServiceName 'AlreadyRunning')
        $attempts[0].succeeded | Should -BeTrue
        Should -Invoke Start-Service -Times 0
    }

    It 'reports an error when the service does not exist' {
        Mock Get-Service { throw 'Cannot find any service with service name' }

        $attempts = @(Invoke-RestartAsObject -ServiceName 'NoSuchService')
        $attempts[0].succeeded | Should -BeFalse
        $attempts[0].error | Should -Match 'does not exist|Cannot find'
    }
}

Describe 'Restart-StoppedService -- output' -Tag 'remediation' {
    It 'reports a service that does not exist with -Human' {
        Mock Get-Service { throw 'Cannot find any service with service name' }

        $lines = & { Set-StrictMode -Version 3.0; & $script:ScriptPath -ServiceName 'NoSuchService' -Human }
        $lines[0] | Should -Be '[FAIL] restart-stopped-service NoSuchService -- before= after='
        $lines[1] | Should -Match 'does not exist'
    }

    It 'writes a JSON array for <Count> service(s)' -ForEach @(
        @{ Count = 0; Names = @(); Pattern = '^\[\]$' }
        @{ Count = 1; Names = @('svc-a'); Pattern = '^\[\{.*\}\]$' }
    ) {
        Mock Get-Service { [pscustomobject]@{ Name = $Name; Status = 'Running'; StartType = 'Automatic' } }

        $services = @($Names | ForEach-Object { @{ name = $_ } })
        & $script:ScriptPath -Finding @{ detail = @{ stopped_auto_services = $services } } | Should -Match $Pattern
    }
}

Describe 'Restart-StoppedService -- -Finding parameter contract' -Tag 'remediation' {
    BeforeEach {
        Mock Start-Service {}
        Mock Start-Sleep {}
    }

    It 'accepts a finding as JSON string and targets each stopped service' {
        Mock Get-Service (Get-StoppedThenRunningMock -StoppedCalls 2)

        $finding = @{
            id     = 'services'
            detail = @{
                stopped_auto_services = @(
                    @{ name = 'svc-a' }
                    @{ name = 'svc-b' }
                )
            }
        } | ConvertTo-Json -Depth 5

        $attempts = @(Invoke-RestartAsObject -FindingJson $finding)
        @($attempts).Count | Should -Be 2
        $attempts.target | Sort-Object | Should -Be @('svc-a', 'svc-b')
    }

    It 'accepts a finding as a PSCustomObject directly' {
        Mock Get-Service (Get-StoppedThenRunningMock -StoppedCalls 1)

        $finding = [pscustomobject]@{
            id     = 'services'
            detail = [pscustomobject]@{
                stopped_auto_services = @([pscustomobject]@{ name = 'svc-object' })
            }
        }

        $attempts = @(Invoke-RestartAsObject -Finding $finding)
        @($attempts).Count | Should -Be 1
        $attempts[0].target | Should -Be 'svc-object'
    }

    It 'produces zero attempts when the finding has no stopped services' {
        Mock Get-Service {}

        $finding = @{ id = 'services'; detail = @{ stopped_auto_services = @() } } |
            ConvertTo-Json -Depth 5

        $attempts = @(Invoke-RestartAsObject -FindingJson $finding)
        @($attempts).Count | Should -Be 0
    }

    It 'handles malformed finding JSON gracefully (empty attempts)' {
        Mock Get-Service {}

        $attempts = @(Invoke-RestartAsObject -FindingJson 'not valid json')
        @($attempts).Count | Should -Be 0
    }

    It 'handles structurally-malformed finding (empty object) under strict mode' {
        Mock Get-Service {}

        $attempts = @(Invoke-RestartAsObject -FindingJson '{}')
        @($attempts).Count | Should -Be 0
    }

    It 'handles finding missing stopped_auto_services under strict mode' {
        Mock Get-Service {}

        $attempts = @(Invoke-RestartAsObject -FindingJson '{"detail":{"other":1}}')
        @($attempts).Count | Should -Be 0
    }
}

Describe 'Restart-StoppedService -- service_exclusions' -Tag 'remediation' {
    BeforeEach {
        Mock Start-Service {}
        Mock Start-Sleep {}
        Mock Get-Service {
            [pscustomobject]@{ Name = $Name; Status = 'Stopped'; StartType = 'Automatic' }
        }
        $script:Finding = @{
            id     = 'services'
            detail = @{ stopped_auto_services = @(@{ name = 'Spooler' }, @{ name = 'svc-b' }) }
        } | ConvertTo-Json -Depth 5
    }

    It 'never starts an excluded stopped service and still starts the others' {
        $raw = & $script:ScriptPath -Finding $script:Finding -ExcludedService @('spooler')
        $attempts = @(ConvertFrom-CheckOutput $raw)

        Should -Invoke Start-Service -Times 0 -ParameterFilter { $Name -eq 'Spooler' }
        Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'svc-b' }
        @($attempts.target) | Should -Be @('svc-b')
    }

    It 'reports each skipped service on the information stream' {
        $null = & $script:ScriptPath -Finding $script:Finding -ExcludedService @('Spooler') `
            -InformationVariable info

        @($info | ForEach-Object { "$_" }) | Should -Be @('skipped Spooler (service_exclusions)')
    }

    It 'does not treat a partial name as a match' {
        $raw = & $script:ScriptPath -Finding $script:Finding -ExcludedService @('Spool')
        $attempts = @(ConvertFrom-CheckOutput $raw)

        Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'Spooler' }
        @($attempts.target) | Sort-Object | Should -Be @('Spooler', 'svc-b')
    }
}
