#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/checks/Test-Drivers.ps1.

.DESCRIPTION
Pins the rubric:

1. IsSigned=false is not a WARN trigger. It produces false
   positives on modern Windows 10/11 -- cross-signed, attestation-
   signed, and user-mode drivers routinely report false. Secure Boot
   already blocks genuinely-unsigned kernel drivers from loading, so
   IsSigned=false in WMI is a noise signal.

2. New real signals:
   - pnputil /enum-drivers SignerName empty: the driver store has no
     recorded signer (the authoritative "unsigned" condition).
   - CodeIntegrity event log 3001/3004 within 7 days: Windows kernel
     rejected image loads due to signature violations. Events under the
     active Defender platform folder are excluded; a survivor is WARN, and
     only a repeat across runs (Invoke-TrendAnalysis) reaches CRIT.

3. Age signal stays at INFO (drivers >3 years old are a weak signal --
   many OEM drivers are very old but still correct).

## Testing architecture note

Pester mocks of dot-sourced user functions (Get-DriverStoreInventory,
Get-PnpProblemDevice, Test-IsElevated) do NOT propagate through
`& $scriptPath` script invocation -- the call operator launches the
script in a scope where the mock isn't visible (Pester issue #515,
confirmed by maintainer nohwnd). The check script exposes
Invoke-DriversCheck and uses a `$MyInvocation.InvocationName -eq '.'`
guard so tests can dot-source it and call the function directly, with
mocks applying in the test scope.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Check 'Test-Drivers' -MockHelpers

    . $script:ScriptPath

    function Invoke-DriversAsObject {
        return Invoke-DriversCheck -PassThru
    }

    function Build-DriverStoreRecord {
        param(
            [string] $PublishedName = 'oem1.inf',
            [string] $OriginalName = 'device.inf',
            [string] $ProviderName = 'Intel',
            [string] $ClassName = 'System',
            [string] $DriverVersion = '1.0.0.0',
            [string] $SignerName = 'Microsoft Windows Hardware Compatibility Publisher',
            [string] $Date = '01/01/2024'
        )
        [pscustomobject]@{
            PublishedName = $PublishedName
            OriginalName  = $OriginalName
            ProviderName  = $ProviderName
            ClassName     = $ClassName
            DriverVersion = $DriverVersion
            SignerName    = $SignerName
            Date          = $Date
        }
    }

    function Build-ImageHashEvent {
        param([string] $Message)
        Build-MockEventLogRecord -ProviderName 'Microsoft-Windows-CodeIntegrity' -Id 3004 `
            -TimeCreated (Get-Date).AddHours(-2) -LevelDisplayName 'Error' -Message $Message
    }

    function Initialize-DriverBaselineMock {
        Mock Get-DriverStoreInventory { @(Build-DriverStoreRecord -SignerName 'Microsoft') }
        Mock Get-WinEvent { @() }
        Mock Test-IsElevated { $true }
        Mock Get-PnpProblemDevice { @() }
        Mock Get-Module { $null }
        Mock Get-GpuDriverInfo { @() }
        Mock Get-VendorUpdateCli { @() }
    }
}

Describe 'Test-Drivers -- healthy baseline' -Tag 'check' {
    BeforeAll {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            $nic = Build-MockDriver -DeviceName 'Intel(R) NIC' -DriverVersion '12.0.0.0' `
                -DriverDate (Get-Date).AddYears(-1) -IsSigned $true
            $gpu = Build-MockDriver -DeviceName 'NVIDIA GPU' -DriverVersion '550.0.0.0' `
                -DriverDate (Get-Date).AddMonths(-3) -IsSigned $true
            @($nic, $gpu)
        }
        Mock Get-DriverStoreInventory {
            @(
                Build-DriverStoreRecord -PublishedName 'oem1.inf'
                Build-DriverStoreRecord -PublishedName 'oem2.inf'
            )
        }
    }

    It 'emits a schema-valid CheckResult' {
        $result = Invoke-DriversAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.id | Should -Be 'drivers'
    }

    It 'reports OK when all drivers are signed and no CodeIntegrity events fired' {
        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'OK'
    }
}

Describe 'Test-Drivers -- IsSigned=false is no longer a WARN trigger' -Tag 'check' {
    BeforeAll {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            $nic = Build-MockDriver -DeviceName 'Intel(R) NIC' -DriverVersion '12.0.0.0' `
                -DriverDate (Get-Date).AddYears(-1) -IsSigned $false
            $gpu = Build-MockDriver -DeviceName 'NVIDIA GPU' -DriverVersion '550.0.0.0' `
                -DriverDate (Get-Date).AddMonths(-3) -IsSigned $false
            @($nic, $gpu)
        }
        Mock Get-DriverStoreInventory {
            @(
                (Build-DriverStoreRecord -PublishedName 'oem1.inf' `
                    -SignerName 'Microsoft Windows Hardware Compatibility Publisher')
                (Build-DriverStoreRecord -PublishedName 'oem2.inf' -SignerName 'NVIDIA Corporation')
            )
        }
    }

    It 'does not flag WMI IsSigned=false as a finding' {
        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'OK'
    }
}

Describe 'Test-Drivers -- pnputil SignerName signal' -Tag 'check' {
    It 'WARNs when a driver has an empty SignerName in pnputil output' {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            @(Build-MockDriver -DeviceName 'Dodgy driver' -IsSigned $true)
        }
        Mock Get-DriverStoreInventory {
            @(
                Build-DriverStoreRecord -PublishedName 'oem-ok.inf' -SignerName 'Microsoft'
                Build-DriverStoreRecord -PublishedName 'oem-sketchy.inf' -SignerName ''
            )
        }

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'WARN'
        $result.detail.unsigned_in_store_count | Should -Be 1
    }
}

Describe 'Test-Drivers -- CodeIntegrity events' -Tag 'check' {
    It 'WARNs, not CRITs, when one run sees a CodeIntegrity 3001 in the last 7 days' {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            @(Build-MockDriver -DeviceName 'Any device')
        }
        $e = Build-MockEventLogRecord `
            -ProviderName 'Microsoft-Windows-CodeIntegrity' `
            -Id 3001 `
            -TimeCreated (Get-Date).AddDays(-1) `
            -LevelDisplayName 'Error' `
            -Message 'Code integrity determined that a file did not meet security requirements.'
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'WARN'
        $result.detail.code_integrity_event_count | Should -Be 1
        $result.detail.code_integrity_newest_event_unix | Should -BeOfType [long]
    }

    It 'ignores CodeIntegrity events older than 7 days' {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            @(Build-MockDriver -DeviceName 'Any device')
        }
        $e = Build-MockEventLogRecord `
            -ProviderName 'Microsoft-Windows-CodeIntegrity' `
            -Id 3001 `
            -TimeCreated (Get-Date).AddDays(-30) `
            -LevelDisplayName 'Error'
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'OK'
    }
}

Describe 'Test-Drivers -- Defender platform-folder exclusion' -Tag 'check' {
    BeforeAll {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            @(Build-MockDriver -DeviceName 'Any device')
        }
        Mock Get-ActiveDefenderPlatformVersion { '4.18.25010.11-0' }
    }

    It 'excludes an event whose only image is under the active platform folder' {
        $image = ('\Device\HarddiskVolume3\ProgramData\Microsoft\Windows ' +
            'Defender\Platform\4.18.25010.11-0\DefenderSessionHelper.exe')
        $e = Build-ImageHashEvent `
            -Message ("Windows is unable to verify the image integrity of the file $image because file hash could " +
            'not be found on the system.')
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'OK'
        $result.detail.code_integrity_event_count | Should -Be 0
        $result.detail.code_integrity_platform_excluded_count | Should -Be 1
        $result.summary | Should -Match 'excluded'
    }

    It 'keeps an event under an older platform folder' {
        $image = 'C:\ProgramData\Microsoft\Windows Defender\Platform\4.18.24090.11-0\MpSvc.dll'
        $e = Build-ImageHashEvent `
            -Message ("Windows is unable to verify the image integrity of the file $image because file hash could " +
            'not be found on the system.')
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'WARN'
        $result.detail.code_integrity_event_count | Should -Be 1
    }

    It 'keeps an event where a platform process loads an image from elsewhere' {
        $proc = '\Device\HarddiskVolume3\ProgramData\Microsoft\Windows Defender\Platform\4.18.25010.11-0\MsMpEng.exe'
        $dll = '\Device\HarddiskVolume3\Users\u\AppData\Local\Temp\x.dll'
        $e = Build-ImageHashEvent `
            -Message ("Code Integrity determined that a process ($proc) attempted to load $dll that did not meet " +
            'the signing requirements.')
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'WARN'
        $result.detail.code_integrity_event_count | Should -Be 1
        $result.detail.code_integrity_platform_excluded_count | Should -Be 0
    }

    It 'excludes nothing when the active platform version is unreadable' {
        Mock Get-ActiveDefenderPlatformVersion { $null }
        $image = 'C:\ProgramData\Microsoft\Windows Defender\Platform\4.18.25010.11-0\X.exe'
        $e = Build-ImageHashEvent -Message "file $image"
        Mock Get-WinEvent { @($e) }.GetNewClosure()

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'WARN'
        $result.detail.code_integrity_event_count | Should -Be 1
    }
}

Describe 'Test-Drivers -- old-driver age signal' -Tag 'check' {
    It 'INFOs when a driver is older than 3 years' {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            @(
                Build-MockDriver -DeviceName 'Old RAID' -DriverDate (Get-Date).AddYears(-5) -IsSigned $true
                Build-MockDriver -DeviceName 'Recent NIC' -DriverDate (Get-Date).AddMonths(-3) -IsSigned $true
            )
        }

        $result = Invoke-DriversAsObject
        $result.severity | Should -Be 'INFO'
        $result.detail.old_signed_count | Should -Be 1
    }
}

Describe 'Test-Drivers -- failure modes' -Tag 'check' {
    It 'emits UNKNOWN when Get-CimInstance fails' {
        Initialize-DriverBaselineMock
        # spellchecker:ignore-next-line
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_PnPSignedDriver' } -MockWith {
            throw 'WMI provider failure'
        }
        Mock Get-DriverStoreInventory { @() }

        $result = Invoke-DriversAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.severity | Should -Be 'UNKNOWN'
        $result.ran_successfully | Should -BeFalse
    }
}
