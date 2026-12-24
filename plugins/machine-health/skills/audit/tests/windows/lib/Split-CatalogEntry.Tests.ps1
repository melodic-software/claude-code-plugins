#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" `
        -LibScript 'Assert-CheckResult.ps1', 'Split-CatalogEntry.ps1'

    function Build-NearlyValidEntry {
        param([hashtable] $Overrides = @{})
        $base = [ordered]@{
            id               = 'chezmoi-drift'
            category         = 'config'
            os               = @('windows')
            script           = 'scripts/windows/checks/Test-ChezmoiDrift.ps1'
            severity_rules   = 'reference/windows/check-catalog.md#custom'
            needs_admin      = $false
            enabled          = $true
            deprecated       = $false
            added_on         = '2026-08-01'
            crash_count      = 0
            identical_streak = 0
        }
        foreach ($k in $Overrides.Keys) { $base[$k] = $Overrides[$k] }
        return [pscustomobject]$base
    }
}

Describe 'Split-CatalogEntry' -Tag 'lib' {
    It 'collects UNKNOWN results for invalid entries and keeps valid ones' {
        $valid = Build-NearlyValidEntry -Overrides @{
            id       = 'disk-space'
            category = 'storage'
            script   = 'scripts/windows/checks/Test-DiskHealth.ps1'
        }
        $invalidCategory = Build-NearlyValidEntry -Overrides @{ category = 'platform' }
        $invalidId = Build-NearlyValidEntry -Overrides @{ id = 'NotKebab' }
        $occupyingFallback = Build-NearlyValidEntry -Overrides @{
            id       = 'invalid-catalog-entry-2'
            category = 'storage'
            script   = 'scripts/windows/checks/Test-DiskHealth.ps1'
        }

        $split = Split-CatalogEntry -Because 'unit-test-catalog' `
            -Checks @($valid, $invalidCategory, $invalidId, $occupyingFallback, $null, [pscustomobject]@{})
        $validatedChecks = $split.Valid
        $invalidCatalogResults = $split.InvalidResults

        @($validatedChecks).Count | Should -Be 2
        $validatedChecks[0].id | Should -Be 'disk-space'
        $validatedChecks[1].id | Should -Be 'invalid-catalog-entry-2'

        @($invalidCatalogResults).Count | Should -Be 4
        $invalidCatalogResults[0].id | Should -Be 'chezmoi-drift'
        $invalidCatalogResults[0].severity | Should -Be 'UNKNOWN'
        $invalidCatalogResults[0].category | Should -Be 'reliability'
        $invalidCatalogResults[1].id | Should -Be 'invalid-catalog-entry-2-2'
        $invalidCatalogResults[1].severity | Should -Be 'UNKNOWN'
        $invalidCatalogResults[2].id | Should -Be 'invalid-catalog-entry-4'
        $invalidCatalogResults[3].id | Should -Be 'invalid-catalog-entry-5'

        foreach ($r in $invalidCatalogResults) {
            { Assert-CheckResult $r } | Should -Not -Throw
        }

        $severityCounts = @{ OK = 0; INFO = 0; WARN = 0; CRIT = 0; UNKNOWN = 0 }
        foreach ($r in $invalidCatalogResults) { $severityCounts[$r.severity]++ }
        $severityCounts.UNKNOWN | Should -Be 4
    }

    It 'orchestrator splits the catalog with Split-CatalogEntry (wiring pin)' {
        $orchestrator = Join-Path $script:SkillRoot 'scripts\windows\Invoke-MachineHealthCheck.ps1'
        $text = Get-Content -LiteralPath $orchestrator -Raw
        $text | Should -Match 'Split-CatalogEntry -Checks'
        $text | Should -Match '\$invalidCatalogResults'
        $text | Should -Match 'catalog_entry_invalid skip'
    }
}
