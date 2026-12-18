#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/lib/Get-WingetLockedPackage.ps1: which winget
packages a pin or a version lock holds.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-WingetLockedPackage.ps1'

    # https://github.com/microsoft/winget-cli/blob/master/src/AppInstallerCLICore/Workflows/PinFlow.cpp (ReportPins)
    $script:PinTable = @(
        'Name                     Id                     Version  Source  Pin type  Pinned version'
        '-------------------------------------------------------------------------------------------'
        'Docker Desktop           Docker.DockerDesktop   4.50.0   winget  Pinning'
        'PowerShell               Microsoft.PowerShell   7.7.1.0  winget  Gating    7.7.*'
    ) -join "`r`n"

    function New-NativeResult {
        param([string] $Status = 'Ok', [string] $Output = '', $ExitCode = 0, [string] $ErrorText = $null)
        [pscustomobject]@{ status = $Status; source = 'winget'; exit_code = $ExitCode; output = $Output; error = $ErrorText }
    }
}

Describe 'ConvertFrom-WingetPinListOutput' -Tag 'lib' {
    It 'reads every pin id, its type and a Gating pin''s range from the pin table' {
        $parsed = ConvertFrom-WingetPinListOutput -Lines ($script:PinTable -split '[\r\n]+')
        $parsed.error | Should -BeNullOrEmpty
        @($parsed.pins).id | Should -Be @('Docker.DockerDesktop', 'Microsoft.PowerShell')
        @($parsed.pins).type | Should -Be @('Pinning', 'Gating')
        $parsed.pins[0].gate | Should -BeNullOrEmpty
        $parsed.pins[1].gate | Should -Be '7.7.*'
    }

    It 'returns no pins and no error for the no-pins message' {
        $parsed = ConvertFrom-WingetPinListOutput -Lines @('There are no pins configured.')
        @($parsed.pins).Count | Should -Be 0
        $parsed.error | Should -BeNullOrEmpty
    }

    It 'reports an error when pin rows print under a header it does not recognize' {
        $parsed = ConvertFrom-WingetPinListOutput -Lines @(
            'Nom             ID                     Version  Source  Type'
            'Docker Desktop  Docker.DockerDesktop   4.50.0   winget  Pinning'
        )
        @($parsed.pins).Count | Should -Be 0
        $parsed.error | Should -Match 'header not recognized'
    }

    It 'reports an id winget truncated instead of reading it' {
        $parsed = ConvertFrom-WingetPinListOutput -Lines @(
            'Name           Id             Version  Source  Pin type'
            '---------------------------------------------------------'
            "Visual Studio  Microsoft.Vis$([char]0x2026) 17.0     winget  Pinning"
        )
        @($parsed.pins).Count | Should -Be 0
        $parsed.error | Should -Match 'truncated'
    }
}

Describe 'Test-InGatedRange' -Tag 'lib' {
    It '<version> in gate <gate>: <expected>' -ForEach @(
        @{ version = '7.7.2'; gate = '7.7.*'; expected = $true }
        @{ version = '7.8.0'; gate = '7.7.*'; expected = $false }
        @{ version = '7.7.1'; gate = '7.7.1.0'; expected = $true }
        @{ version = '7.7.2'; gate = '7.7.1'; expected = $false }
    ) {
        Test-InGatedRange -Version $version -Gate $gate | Should -Be $expected
    }
}

Describe 'Test-AtOrPastLock' -Tag 'lib' {
    It 'holds <installed> against lock <lock>: <expected>' -ForEach @(
        @{ installed = '7.7.1.0'; lock = '7.7.1.0'; expected = $true }
        @{ installed = '7.7.1.0'; lock = '7.7.1'; expected = $true }
        @{ installed = '9.1'; lock = '9.1.0'; expected = $true }
        @{ installed = '0.66.3'; lock = '0.66.2'; expected = $true }
        @{ installed = '2.105.0'; lock = '2.106.1'; expected = $false }
        @{ installed = '1.0.0-beta'; lock = '1.0.0-beta'; expected = $true }
        @{ installed = 'Unknown'; lock = '1.0'; expected = $false }
        @{ installed = ''; lock = '1.0'; expected = $false }
        @{ installed = '1.0.0.99999999999'; lock = '1.0'; expected = $false }
    ) {
        Test-AtOrPastLock -Installed $installed -Lock $lock | Should -Be $expected
    }
}

Describe 'Get-WingetLockedPackage' -Tag 'lib' {
    It 'holds every pinned id with no lock version, and lists pins with separate argv entries' {
        Mock Invoke-NativeCommand { New-NativeResult -Output $script:PinTable } -ParameterFilter { $Name -eq 'winget' }

        $state = Get-WingetLockedPackage -LockFile @()
        $state.errors.Count | Should -Be 0
        $state.locked['docker.dockerdesktop'].basis | Should -Be 'winget pin (Pinning)'
        $state.locked['docker.dockerdesktop'].lock | Should -BeNullOrEmpty
        $state.locked['microsoft.powershell'].gate | Should -Be '7.7.*'
        $state.locked['microsoft.powershell'].basis | Should -Be 'winget pin (Gating 7.7.*)'
        Should -Invoke Invoke-NativeCommand -Times 1 -ParameterFilter {
            $Name -eq 'winget' -and $ArgumentList[0] -eq 'pin' -and $ArgumentList[1] -eq 'list'
        }
    }

    It 'reads locked rows from each outcome file that exists and skips the missing one' {
        Mock Invoke-NativeCommand { New-NativeResult -Output 'There are no pins configured.' }
        $file = Join-Path $TestDrive 'user-packages.json'
        Set-Content -LiteralPath $file -Value (@{
                schema   = 1
                packages = @(
                    @{ id = 'MikeFarah.yq'; lock = '4.54.3'; installed = '4.54.3'; outcome = 'at-lock' }
                    @{ id = 'Microsoft.Teams'; lock = $null; installed = '25.1'; outcome = 'skipped' }
                )
            } | ConvertTo-Json -Depth 4)

        $state = Get-WingetLockedPackage -LockFile @($file, (Join-Path $TestDrive 'absent.json'))
        $state.errors.Count | Should -Be 0
        $state.locked['mikefarah.yq'].lock | Should -Be '4.54.3'
        $state.locked['mikefarah.yq'].basis | Should -Be 'lock 4.54.3 in user-packages.json'
        $state.locked.ContainsKey('microsoft.teams') | Should -BeFalse
    }

    It 'keeps a file lock alongside a Gating pin on the same id' {
        Mock Invoke-NativeCommand { New-NativeResult -Output $script:PinTable } -ParameterFilter { $Name -eq 'winget' }
        $file = Join-Path $TestDrive 'gated-packages.json'
        Set-Content -LiteralPath $file -Value (@{
                packages = @(@{ id = 'Microsoft.PowerShell'; lock = '7.7.1' })
            } | ConvertTo-Json -Depth 4)

        $state = Get-WingetLockedPackage -LockFile @($file)
        $entry = $state.locked['microsoft.powershell']
        $entry.gate | Should -Be '7.7.*'
        $entry.basis | Should -Be 'winget pin (Gating 7.7.*)'
        $entry.lock | Should -Be '7.7.1'
        $entry.lock_basis | Should -Be 'lock 7.7.1 in gated-packages.json'
    }

    It 'names an unreadable outcome file and a failed pin list in errors' {
        Mock Invoke-NativeCommand { New-NativeResult -Status 'NonZero' -ExitCode 5 }
        $file = Join-Path $TestDrive 'machine-packages.json'
        Set-Content -LiteralPath $file -Value '{ not json'

        $state = Get-WingetLockedPackage -LockFile @($file)
        $state.locked.Count | Should -Be 0
        $state.errors | Should -HaveCount 2
        $state.errors[0] | Should -Match 'winget pin list failed: exit code 5'
        $state.errors[1] | Should -Match '^machine-packages\.json unreadable'
    }

    It 'treats an absent winget as no pins, not an error' {
        Mock Invoke-NativeCommand { New-NativeResult -Status 'Absent' -ExitCode $null }

        $state = Get-WingetLockedPackage -LockFile @()
        $state.errors.Count | Should -Be 0
        $state.locked.Count | Should -Be 0
    }
}

Describe 'Get-WingetLockBasis' -Tag 'lib' {
    BeforeAll {
        $script:Locked = @{
            'docker.dockerdesktop' = @{ basis = 'winget pin (Pinning)'; lock = $null; gate = $null }
            'microsoft.powershell' = @{ basis = 'winget pin (Gating 7.7.*)'; lock = $null; gate = '7.7.*' }
            'github.cli'           = @{ basis = 'lock 2.106.1 in user-packages.json'; lock = '2.106.1'; gate = $null }
        }
    }

    It 'holds a pinned package at any installed version' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Docker.DockerDesktop'; current_version = '1.0' }) -Locked $script:Locked
        $basis | Should -Be 'winget pin (Pinning)'
    }

    It 'does not hold an upgrade a Gating pin allows' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Microsoft.PowerShell'; current_version = '7.7.1'; available_version = '7.7.2' }) -Locked $script:Locked
        $basis | Should -BeNullOrEmpty
    }

    It 'holds an upgrade outside a Gating pin''s range' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Microsoft.PowerShell'; current_version = '7.7.1'; available_version = '7.8.0' }) -Locked $script:Locked
        $basis | Should -Be 'winget pin (Gating 7.7.*)'
    }

    It 'holds an upgrade a Gating pin allows when a file lock also holds it' {
        $locked = @{
            'microsoft.powershell' = @{
                basis = 'winget pin (Gating 7.7.*)'; gate = '7.7.*'
                lock = '7.7.1'; lock_basis = 'lock 7.7.1 in user-packages.json'
            }
        }
        $atLock = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Microsoft.PowerShell'; current_version = '7.7.1'; available_version = '7.7.2' }) -Locked $locked
        $atLock | Should -Be 'lock 7.7.1 in user-packages.json'
        $belowLock = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Microsoft.PowerShell'; current_version = '7.7.0'; available_version = '7.7.2' }) -Locked $locked
        $belowLock | Should -BeNullOrEmpty
        $outsideGate = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Microsoft.PowerShell'; current_version = '7.7.0'; available_version = '7.8.0' }) -Locked $locked
        $outsideGate | Should -Be 'winget pin (Gating 7.7.*)'
    }

    It 'holds a locked package at its lock' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'GitHub.cli'; current_version = '2.106.1' }) -Locked $script:Locked
        $basis | Should -Be 'lock 2.106.1 in user-packages.json'
    }

    It 'does not hold a locked package still below its lock' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'GitHub.cli'; current_version = '2.105.0' }) -Locked $script:Locked
        $basis | Should -BeNullOrEmpty
    }

    It 'does not hold a package with no pin or lock' {
        $basis = Get-WingetLockBasis -Upgrade ([pscustomobject]@{ id = 'Git.Git'; current_version = '2.45.1' }) -Locked $script:Locked
        $basis | Should -BeNullOrEmpty
    }
}
