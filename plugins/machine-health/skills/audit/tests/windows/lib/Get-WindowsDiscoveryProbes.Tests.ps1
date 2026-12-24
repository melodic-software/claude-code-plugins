#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-WindowsDiscoveryProbes.ps1'
}

Describe 'Get-WindowsDiscoveryProbe' -Tag 'lib' {
    BeforeAll {
        Mock Get-Command { $null }
        Mock Get-ChildItem { @() }
        Mock Get-ScheduledTask { @() }
        Mock Get-CimInstance { @() }
    }

    It 'returns an array of probe records' {
        $probes = @(Get-WindowsDiscoveryProbe)
        $probes.Count | Should -BeGreaterOrEqual 7
    }

    It 'every record has the documented shape' {
        $probes = @(Get-WindowsDiscoveryProbe)
        foreach ($p in $probes) {
            $p.PSObject.Properties.Name | Should -Contain 'dimension'
            $p.PSObject.Properties.Name | Should -Contain 'detected'
            $p.PSObject.Properties.Name | Should -Contain 'suggested_check_id'
            $p.PSObject.Properties.Name | Should -Contain 'rationale'
            $p.PSObject.Properties.Name | Should -Contain 'straightforward'
        }
    }

    It 'reports detected=$false for absent tools' {
        $probes = @(Get-WindowsDiscoveryProbe)
        $containers = $probes | Where-Object dimension -EQ 'Container runtimes'
        $containers.detected | Should -BeFalse
    }

    It 'includes .NET, Node, Python, Container runtimes, Cert-store, Scheduled-tasks, Reliability' {
        $probes = @(Get-WindowsDiscoveryProbe)
        $dimensions = $probes | ForEach-Object dimension
        $dimensions | Should -Contain '.NET SDK'
        $dimensions | Should -Contain 'Node.js runtime'
        $dimensions | Should -Contain 'Python runtime'
        $dimensions | Should -Contain 'Container runtimes'
        $dimensions | Should -Contain 'User certificate store'
        $dimensions | Should -Contain 'Scheduled task failures'
        $dimensions | Should -Contain 'Reliability Monitor data'
    }

    It 'runs no probe whose suggested check is already in the catalog' {
        $all = @(Get-WindowsDiscoveryProbe)
        $probes = @(Get-WindowsDiscoveryProbe -ExistingCheckId @('sdk-versions', 'scheduled-tasks', 'reliability'))

        $probes.suggested_check_id | Should -Be @('container-disk-usage', 'cert-expiry')
        @(Get-WindowsDiscoveryProbe -ExistingCheckId $all.suggested_check_id).Count | Should -Be 0
        Should -Invoke Get-ScheduledTask -Times 1 -Exactly
        Should -Invoke Get-CimInstance -Times 1 -Exactly
    }
}
