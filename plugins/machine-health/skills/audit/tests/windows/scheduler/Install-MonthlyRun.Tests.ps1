#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1"
    $script:SetupRoot = Join-Path (Split-Path -Parent $script:SkillRoot) 'setup'
    . (Join-Path $script:SetupRoot 'scripts\Install-MonthlyRun.ps1')
    $script:Template = Join-Path $script:SetupRoot 'templates\monthly-run.ps1'
    $script:SettingsTemplate = Join-Path $script:SetupRoot 'templates\scheduled-settings.json'
}

Describe 'Install-MonthlyRun and Test-MonthlyRunCurrent' -Tag 'lib' {
    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $script:Installed = Install-MonthlyRun -StateBase $script:Base
    }

    It 'copies the wrapper and scheduled-settings templates unchanged into the scheduler folder under the state root' {
        $script:Installed.WrapperPath | Should -Be (Join-Path $script:Base 'scheduler\monthly-run.ps1')
        $script:Installed.SettingsPath | Should -Be (Join-Path $script:Base 'scheduler\scheduled-settings.json')
        [System.IO.File]::ReadAllText($script:Installed.WrapperPath) | Should -BeExactly ([System.IO.File]::ReadAllText($script:Template))
        [System.IO.File]::ReadAllText($script:Installed.SettingsPath) | Should -BeExactly ([System.IO.File]::ReadAllText($script:SettingsTemplate))
    }

    It 'ships a valid scheduled-settings.json denying custom checks, catalog overlay, state approvals/mutes, and elevated passes without blocking research or TODO writes' {
        $doc = [System.IO.File]::ReadAllText($script:Installed.SettingsPath) | ConvertFrom-Json
        $deny = @($doc.permissions.deny)
        $deny | Should -Contain 'Write(/scripts/*/checks/**)'
        $deny | Should -Contain 'Edit(/scripts/*/checks/**)'
        $deny | Should -Contain 'Write(/catalog/checks.local.jsonc)'
        $deny | Should -Contain 'Edit(/catalog/checks.local.jsonc)'
        $deny | Should -Contain 'PowerShell(*New-ElevatedLaunch*)'
        $deny | Should -Contain 'PowerShell(*Start-ElevatedLaunch*)'
        $deny | Should -Contain 'Bash(*New-ElevatedLaunch*)'
        $deny | Should -Contain 'Bash(*Start-ElevatedLaunch*)'
        $deny | Should -Not -Contain 'Write'
        $deny | Should -Not -Contain 'Edit'
        $deny | Should -Not -Contain 'Agent'
        $deny | Should -Not -Contain 'WebFetch'
        $deny | Should -Not -Contain 'WebSearch'
    }

    It 'reports a fresh copy as current' {
        $state = Test-MonthlyRunCurrent -StateBase $script:Base
        $state.WrapperCurrent | Should -BeTrue
        $state.SettingsCurrent | Should -BeTrue
    }

    It 'reports stale when either the wrapper or scheduled-settings.json differs or is missing' {
        Add-Content -LiteralPath $script:Installed.WrapperPath -Value '# older build'
        (Test-MonthlyRunCurrent -StateBase $script:Base).WrapperCurrent | Should -BeFalse

        Install-MonthlyRun -StateBase $script:Base | Out-Null
        Set-Content -LiteralPath $script:Installed.SettingsPath -Value '{}'
        $state = Test-MonthlyRunCurrent -StateBase $script:Base
        $state.SettingsCurrent | Should -BeFalse
        $state.WrapperCurrent | Should -BeFalse

        Remove-Item -LiteralPath $script:Installed.SettingsPath
        $state = Test-MonthlyRunCurrent -StateBase $script:Base
        $state.SettingsCurrent | Should -BeFalse
        $state.WrapperCurrent | Should -BeFalse
    }

    It 'refreshes stale copies to current and leaves no temp file in the scheduler folder' {
        Add-Content -LiteralPath $script:Installed.WrapperPath -Value '# older build'
        Set-Content -LiteralPath $script:Installed.SettingsPath -Value '{}'
        Install-MonthlyRun -StateBase $script:Base | Out-Null
        $state = Test-MonthlyRunCurrent -StateBase $script:Base
        $state.WrapperCurrent | Should -BeTrue
        $state.SettingsCurrent | Should -BeTrue
        @((Get-ChildItem -LiteralPath (Join-Path $script:Base 'scheduler') -Force).Name | Sort-Object) |
            Should -Be @('monthly-run.ps1', 'scheduled-settings.json')
    }
}
