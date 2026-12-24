#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/checks/Test-Services.ps1.

.DESCRIPTION
Pins the rubric:

1. Trigger-start services stopped are EXPECTED, not a finding. Flagging
   any Automatic service in Stopped state as WARN would produce false
   positives for modern Windows trigger-start services (dnscache,
   WSearch, gupdate, edgeupdate, MapsBroker, and many more).

2. The DelayedAutoStart + uptime-based downgrade never masks a
   concurrent plain-Auto stopped service: the bucket structure sorts
   stopped services by kind before computing severity.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Check 'Test-Services' `
        -AsObject 'Invoke-ServicesAsObject' -LibScript 'Test-ServiceTriggerStart.ps1' -MockHelpers

    function Build-MockCimService {
        param(
            [Parameter(Mandatory)] [string] $Name,
            [string] $StartMode = 'Auto',
            [bool] $DelayedAutoStart = $false
        )
        [pscustomobject]@{
            Name             = $Name
            StartMode        = $StartMode
            DelayedAutoStart = $DelayedAutoStart
        }
    }

    function Initialize-UptimeMock {
        param([int] $Minutes)
        $bootTime = (Get-Date).AddMinutes(-$Minutes)
        $mockBody = {
            [pscustomobject]@{ LastBootUpTime = $bootTime }
        }.GetNewClosure()
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' } -MockWith $mockBody
    }
}

Describe 'Test-Services -- healthy baseline' -Tag 'check' {
    BeforeAll {
        Initialize-UptimeMock -Minutes 120
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith {
            @(Build-MockCimService -Name 'W32Time' -StartMode 'Auto')
        }
        Mock Get-Service {
            @(
                Build-MockService -Name 'W32Time' -Status 'Running' -StartType 'Automatic'
                Build-MockService -Name 'Spooler' -Status 'Running' -StartType 'Automatic'
            )
        }
        Mock Test-ServiceTriggerStart { $false }
    }

    It 'emits a schema-valid CheckResult' {
        $result = Invoke-ServicesAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.id | Should -Be 'services'
    }

    It 'reports OK when no Automatic services are stopped' {
        $result = Invoke-ServicesAsObject
        $result.severity | Should -Be 'OK'
    }

    It 'leaves the startup inventory to startup-items' {
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_StartupCommand' } -MockWith { @() }
        $result = Invoke-ServicesAsObject
        Should -Invoke Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_StartupCommand' } -Times 0 -Exactly
        $result.commands -join "`n" | Should -Not -Match 'Win32_StartupCommand'
    }
}

Describe 'Test-Services -- trigger-start services' -Tag 'check' {
    It 'does not flag a stopped trigger-start service' {
        Initialize-UptimeMock -Minutes 120
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith {
            @(Build-MockCimService -Name 'dnscache' -StartMode 'Auto')
        }
        Mock Get-Service {
            @(Build-MockService -Name 'dnscache' -Status 'Stopped' -StartType 'Automatic')
        }
        Mock Test-ServiceTriggerStart { $true }

        $result = Invoke-ServicesAsObject
        $result.severity | Should -Be 'OK'
    }

    It 'still WARNs when a non-trigger-start service is stopped alongside trigger-start ones' {
        Initialize-UptimeMock -Minutes 120
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith {
            @(
                Build-MockCimService -Name 'dnscache' -StartMode 'Auto'
                Build-MockCimService -Name 'Spooler' -StartMode 'Auto'
            )
        }
        Mock Get-Service {
            @(
                Build-MockService -Name 'dnscache' -Status 'Stopped' -StartType 'Automatic'
                Build-MockService -Name 'Spooler' -Status 'Stopped' -StartType 'Automatic'
            )
        }
        Mock Test-ServiceTriggerStart {
            param($Name)
            $Name -eq 'dnscache'
        }

        $result = Invoke-ServicesAsObject
        $result.severity | Should -Be 'WARN'
        @($result.detail.stopped_auto_services).Count | Should -Be 1
        $result.detail.stopped_auto_services[0].name | Should -Be 'Spooler'
    }
}

Describe 'Test-Services -- delayed auto-start' -Tag 'check' {
    BeforeEach {
        Mock Test-ServiceTriggerStart { $false }
    }

    It '<Case>' -ForEach @(
        @{
            Case     = 'downgrades to INFO when only DelayedAutoStart services are stopped within 10 min of boot'
            Minutes  = 3
            Expected = 'INFO'
        }
        @{
            Case     = 'still WARNs when a DelayedAutoStart service is stopped well after boot'
            Minutes  = 120
            Expected = 'WARN'
        }
    ) {
        Initialize-UptimeMock -Minutes $Minutes
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith {
            @(Build-MockCimService -Name 'Sense' -DelayedAutoStart $true)
        }
        Mock Get-Service { @(Build-MockService -Name 'Sense' -Status 'Stopped') }

        $result = Invoke-ServicesAsObject
        $result.severity | Should -Be $Expected
    }

    It 'WARNs when plain-Auto + DelayedAutoStart are both stopped at boot (regression)' {
        Initialize-UptimeMock -Minutes 3
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith {
            @(
                Build-MockCimService -Name 'Sense' -StartMode 'Auto' -DelayedAutoStart $true
                Build-MockCimService -Name 'Spooler' -StartMode 'Auto' -DelayedAutoStart $false
            )
        }
        Mock Get-Service {
            @(
                Build-MockService -Name 'Sense' -Status 'Stopped' -StartType 'Automatic'
                Build-MockService -Name 'Spooler' -Status 'Stopped' -StartType 'Automatic'
            )
        }

        $result = Invoke-ServicesAsObject
        $result.severity | Should -Be 'WARN'
    }
}

Describe 'Test-Services -- failure modes' -Tag 'check' {
    BeforeEach {
        Initialize-UptimeMock -Minutes 120
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Service' } -MockWith { @() }
        Mock Test-ServiceTriggerStart { $false }
    }

    It 'emits UNKNOWN when Get-Service fails' {
        Mock Get-Service { throw 'SCM unavailable' }

        $result = Invoke-ServicesAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.severity | Should -Be 'UNKNOWN'
        $result.ran_successfully | Should -BeFalse
    }

    It 'emits UNKNOWN when Get-Service returns zero entries (catastrophic SCM/RPC failure)' {
        Mock Get-Service { @() }

        $result = Invoke-ServicesAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.severity | Should -Be 'UNKNOWN'
        $result.ran_successfully | Should -BeFalse
    }

    It 'completes enumeration when Get-Service returns partial results (WaaSMedicSvc ACL class)' {
        Mock Get-Service { @(Build-MockService -Name 'Spooler' -Status 'Stopped' -StartType 'Automatic') }

        $result = Invoke-ServicesAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.ran_successfully | Should -BeTrue
        $result.severity | Should -Be 'WARN'
    }
}
