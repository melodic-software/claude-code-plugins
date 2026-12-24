#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

<#
.SYNOPSIS
Tests for scripts/windows/lib/Get-BackupSignal.ps1. Event ids and the version
id shape come from the lib docblock and check-catalog.md section 27; the error ids are
the ones Get-WinEvent raised on a host with no Backup events and no such log.
wbadmin fixtures hold identifier-shaped lines only, never label text.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-BackupSignal.ps1'

    function Build-WinEventError {
        param([string] $Id)
        [System.Management.Automation.ErrorRecord]::new([Exception]::new('none'),
            "$Id,Microsoft.PowerShell.Commands.GetWinEventCommand", 'ObjectNotFound', $null)
    }

    function Build-BackupEvent {
        param([int] $Id, [datetime] $Time, [string] $BackupTime = $null)
        $data = $BackupTime ? '<Data Name="BackupTime">' + $BackupTime + '</Data>' : ''
        $xml = "<Event><EventData>$data</EventData></Event>"
        $record = [pscustomobject]@{ Id = $Id; TimeCreated = $Time }
        $record | Add-Member -MemberType ScriptMethod -Name ToXml -Value ([scriptblock]::Create("'$xml'"))
        return $record
    }

    function Get-Source {
        param($Sources, [string] $Name)
        return @($Sources | Where-Object { $_.Source -eq $Name })[0]
    }
}

Describe 'Get-BackupSignal' -Tag 'lib' {
    BeforeEach {
        Mock Get-WinEvent { throw (Build-WinEventError 'NoMatchingEventsFound') } -ParameterFilter { $FilterHashtable }
        Mock Get-WinEvent { [pscustomobject]@{ RecordCount = 0 } } -ParameterFilter { $ListLog }
        Mock Invoke-NativeCommand { throw 'wbadmin must not run unelevated' }
        Mock Get-CimInstance { throw 'restore points must not be read unelevated' }
        Mock Test-Path { $false }
        Mock Get-ChildItem { @() }
        Mock Get-ItemProperty { throw 'policy key not expected' }
        Mock Get-ItemProperty {
            [pscustomobject]@{ Desktop = '%USERPROFILE%\Desktop'; Personal = '%USERPROFILE%\Documents' }
        } -ParameterFilter { $LiteralPath -like '*User Shell Folders' }
        $script:SavedRoots = @{}
        foreach ($name in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {
            $script:SavedRoots[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, $null)
        }
        [Environment]::SetEnvironmentVariable('OneDrive', 'X:\Profile\OneDrive')
    }

    AfterEach {
        foreach ($name in $script:SavedRoots.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:SavedRoots[$name])
        }
    }

    Context 'system-image' {
        It 'returns system-image unknown when the Backup channel has no events' {
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'system-image'
            $s.State | Should -Be 'unknown'
            $s.Signal | Should -Be 'backup-event'
            $s.Basis | Should -Match 'no Backup events'
            $s.Count | Should -BeNullOrEmpty
            Should -Invoke Invoke-NativeCommand -Times 0
        }

        It 'is present with the newest event 4 BackupTime as last success' {
            Mock Get-WinEvent {
                (Build-BackupEvent -Id 4 -Time ([datetime]'2026-10-01T10:00:00Z') `
                    -BackupTime '2026-10-01T09:58:00.000Z')
                (Build-BackupEvent -Id 5 -Time ([datetime]'2026-10-08T10:00:00Z'))
            } -ParameterFilter { $FilterHashtable }
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'system-image'
            $s.State | Should -Be 'present'
            $s.LastSuccess | Should -Be '2026-10-01T09:58:00.0000000Z'
            $s.LastResultEvent | Should -Be 5
        }

        It 'is absent when the channel holds only failed runs' {
            Mock Get-WinEvent {
                Build-BackupEvent -Id 9 -Time ([datetime]'2026-10-08T10:00:00Z')
            } -ParameterFilter { $FilterHashtable }
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'system-image'
            $s.State | Should -Be 'absent'
            $s.LastSuccess | Should -BeNullOrEmpty
            $s.LastResultEvent | Should -Be 9
        }

        It 'is unknown, not absent, when the channel read fails' {
            Mock Get-WinEvent { throw (Build-WinEventError 'AccessDenied') } -ParameterFilter { $FilterHashtable }
            (Get-Source (Get-BackupSignal -Elevated $false) 'system-image').State | Should -Be 'unknown'
        }

        It 'counts wbadmin version ids when elevated and the channel is empty' {
            Mock Invoke-NativeCommand {
                [pscustomobject]@{ status = 'Ok'; exit_code = 0; output = "01/06/2022-09:02`n02/03/2022-09:02`nx" }
            } -ParameterFilter { $Name -eq 'wbadmin' }
            Mock Get-CimInstance { @() }
            $s = Get-Source (Get-BackupSignal -Elevated $true) 'system-image'
            $s.State | Should -Be 'present'
            $s.Signal | Should -Be 'wbadmin-count'
            $s.Count | Should -Be 2
            Should -Invoke Invoke-NativeCommand -Times 1 -ParameterFilter {
                @($ArgumentList).Count -eq 2 -and $ArgumentList[0] -eq 'get' -and $ArgumentList[1] -eq 'versions'
            }
        }

        It 'is present from wbadmin versions even when the channel holds only failed runs' {
            Mock Get-WinEvent {
                Build-BackupEvent -Id 9 -Time ([datetime]'2026-10-08T10:00:00Z')
            } -ParameterFilter { $FilterHashtable }
            Mock Invoke-NativeCommand {
                [pscustomobject]@{ status = 'Ok'; exit_code = 0; output = '01/06/2022-09:02' }
            } -ParameterFilter { $Name -eq 'wbadmin' }
            Mock Get-CimInstance { @() }
            $s = Get-Source (Get-BackupSignal -Elevated $true) 'system-image'
            $s.State | Should -Be 'present'
            $s.Signal | Should -Be 'wbadmin-count'
            $s.LastResultEvent | Should -Be 9
            $s.Count | Should -Be 1
        }

        It 'stays unknown when elevated wbadmin exits -2 with no identifier' {
            Mock Invoke-NativeCommand {
                [pscustomobject]@{ status = 'NonZero'; exit_code = -2; output = 'text' }
            } -ParameterFilter { $Name -eq 'wbadmin' }
            Mock Get-CimInstance { @() }
            $s = Get-Source (Get-BackupSignal -Elevated $true) 'system-image'
            $s.State | Should -Be 'unknown'
            $s.Count | Should -Be 0
        }
    }

    Context 'restore-points' {
        It 'needs admin unelevated and is never read' {
            (Get-Source (Get-BackupSignal -Elevated $false) 'restore-points').State | Should -Be 'needs-admin'
            Should -Invoke Get-CimInstance -Times 0
        }

        It 'is present with its count when elevated and two restore points exist' {
            Mock Invoke-NativeCommand { [pscustomobject]@{ status = 'Absent'; exit_code = $null; output = '' } }
            Mock Get-CimInstance { [pscustomobject]@{ SequenceNumber = 1 }; [pscustomobject]@{ SequenceNumber = 2 } }
            $s = Get-Source (Get-BackupSignal -Elevated $true) 'restore-points'
            $s.State | Should -Be 'present'
            $s.Count | Should -Be 2
        }

        It 'does not count a text value as a restore point' {
            Mock Invoke-NativeCommand { [pscustomobject]@{ status = 'Absent'; exit_code = $null; output = '' } }
            Mock Get-CimInstance { 'ERR: Access denied' }
            (Get-Source (Get-BackupSignal -Elevated $true) 'restore-points').State | Should -Be 'unknown'
        }

        It 'is absent when elevated and none exist' {
            Mock Invoke-NativeCommand { [pscustomobject]@{ status = 'Absent'; exit_code = $null; output = '' } }
            Mock Get-CimInstance { }
            (Get-Source (Get-BackupSignal -Elevated $true) 'restore-points').State | Should -Be 'absent'
        }
    }

    Context 'file-history, windows-backup, onedrive-kfm' {
        It 'reports absent for every user-scope source on a machine with none' {
            $sources = Get-BackupSignal -Elevated $false
            foreach ($name in 'file-history', 'windows-backup', 'onedrive-kfm') {
                (Get-Source $sources $name).State | Should -Be 'absent' -Because $name
            }
        }

        It 'reads File History as present when a configuration file exists' {
            Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like '*FileHistory*' }
            Mock Get-ChildItem { [pscustomobject]@{ Name = 'Config1.xml' } }
            (Get-Source (Get-BackupSignal -Elevated $false) 'file-history').State | Should -Be 'present'
        }

        It 'reads Windows Backup as present from its log record count' {
            Mock Get-WinEvent { [pscustomobject]@{ RecordCount = 53 } } -ParameterFilter { $ListLog }
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'windows-backup'
            $s.State | Should -Be 'present'
            $s.Count | Should -Be 53
        }

        It 'reads Windows Backup as absent when its log does not exist' {
            Mock Get-WinEvent { throw (Build-WinEventError 'NoMatchingLogsFound') } -ParameterFilter { $ListLog }
            (Get-Source (Get-BackupSignal -Elevated $false) 'windows-backup').State | Should -Be 'absent'
        }

        It 'reads OneDrive folder backup as present when Documents resolves under the OneDrive root' {
            Mock Get-ItemProperty {
                [pscustomobject]@{ Desktop = '%USERPROFILE%\Desktop'; Personal = '%OneDrive%\Documents' }
            } -ParameterFilter { $LiteralPath -like '*User Shell Folders' }
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'onedrive-kfm'
            $s.State | Should -Be 'present'
            $s.Signal | Should -Be 'known-folder-redirect'
            $s.Basis | Should -Match 'Personal'
        }

        It 'does not count a folder that only shares the OneDrive root''s name prefix' {
            Mock Get-ItemProperty {
                [pscustomobject]@{ Desktop = 'X:\Profile\OneDriveOld\Desktop' }
            } -ParameterFilter { $LiteralPath -like '*User Shell Folders' }
            (Get-Source (Get-BackupSignal -Elevated $false) 'onedrive-kfm').State | Should -Be 'absent'
        }

        It 'is unknown when the shell folders cannot be read and no policy moves folders' {
            Mock Get-ItemProperty { throw 'denied' } -ParameterFilter { $LiteralPath -like '*User Shell Folders' }
            (Get-Source (Get-BackupSignal -Elevated $false) 'onedrive-kfm').State | Should -Be 'unknown'
        }

        It 'reads a Known Folder Move policy as <Expected> for <Case>' -ForEach @(
            @{
                Case     = 'a tenant id with no folder selection'
                Values   = @{ KFMSilentOptIn = 'tenant' }
                Expected = 'present'
            }
            @{
                Case     = 'a tenant id selecting Desktop'
                Values   = @{ KFMSilentOptIn = 'tenant'; KFMSilentOptInDesktop = 1; KFMSilentOptInDocuments = 0 }
                Expected = 'present'
            }
            @{
                Case     = 'a tenant id with every folder value 0'
                Values   = @{ KFMSilentOptIn = 'tenant'; KFMSilentOptInDesktop = 0; KFMSilentOptInWithNotification = 1 }
                Expected = 'absent'
            }
            @{
                Case     = 'notification and prompt values without a tenant id'
                Values   = @{ KFMSilentOptInWithNotification = 1; KFMOptInWithWizard = 'tenant' }
                Expected = 'absent'
            }
            @{ Case = 'a block-opt-in value'; Values = @{ KFMBlockOptIn = 1 }; Expected = 'absent' }
        ) {
            $policy = [pscustomobject]$Values
            Mock Test-Path { $true } -ParameterFilter { $LiteralPath -eq 'HKLM:\SOFTWARE\Policies\Microsoft\OneDrive' }
            Mock Get-ItemProperty { $policy } -ParameterFilter {
                $LiteralPath -eq 'HKLM:\SOFTWARE\Policies\Microsoft\OneDrive'
            }
            $s = Get-Source (Get-BackupSignal -Elevated $false) 'onedrive-kfm'
            $s.State | Should -Be $Expected
            if ($Expected -eq 'present') { $s.Signal | Should -Be 'policy-key' }
        }
    }
}
