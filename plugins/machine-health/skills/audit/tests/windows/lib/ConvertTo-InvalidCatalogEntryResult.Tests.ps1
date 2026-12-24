#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" `
        -LibScript 'Assert-CatalogEntry.ps1', 'Assert-CheckResult.ps1', 'ConvertTo-InvalidCatalogEntryResult.ps1'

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

Describe 'ConvertTo-InvalidCatalogEntryResult' -Tag 'lib' {
    Context 'id selection' {
        It 'keeps a kebab-valid entry id' {
            $entry = Build-NearlyValidEntry -Overrides @{ category = 'hairdryers' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 3 `
                -ErrorMessage "CatalogEntry 'chezmoi-drift' category 'hairdryers' not in allowed set"
            $result.id | Should -Be 'chezmoi-drift'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'falls back to invalid-catalog-entry-N when id is missing' {
            $entry = [pscustomobject]@{ category = 'storage' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 7 `
                -ErrorMessage 'CatalogEntry is missing required field id'
            $result.id | Should -Be 'invalid-catalog-entry-7'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'falls back to invalid-catalog-entry-N when id is not kebab-case' {
            $entry = Build-NearlyValidEntry -Overrides @{ id = 'DiskSpace' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 2 `
                -ErrorMessage "CatalogEntry.id 'DiskSpace' is not valid kebab-case"
            $result.id | Should -Be 'invalid-catalog-entry-2'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'handles a null entry' {
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $null -Index 0 `
                -ErrorMessage 'CatalogEntry is null.'
            $result.id | Should -Be 'invalid-catalog-entry-0'
            $result.category | Should -Be 'reliability'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'avoids colliding with an occupied fallback id' {
            $entry = Build-NearlyValidEntry -Overrides @{ id = 'DiskSpace' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 2 `
                -ErrorMessage "CatalogEntry.id 'DiskSpace' is not valid kebab-case" `
                -OccupiedIds @('invalid-catalog-entry-2', 'other-check')
            $result.id | Should -Be 'invalid-catalog-entry-2-2'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'keeps escalating the suffix until the fallback is free' {
            $entry = [pscustomobject]@{ category = 'storage' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 2 `
                -ErrorMessage 'missing id' `
                -OccupiedIds @(
                'invalid-catalog-entry-2',
                'invalid-catalog-entry-2-2',
                'invalid-catalog-entry-2-3'
            )
            $result.id | Should -Be 'invalid-catalog-entry-2-4'
            { Assert-CheckResult $result } | Should -Not -Throw
        }
    }

    Context 'category fallback' {
        It 'keeps a legal declared category' {
            $entry = Build-NearlyValidEntry -Overrides @{
                category = 'security'
                script   = 'checks/broken.ps1'
            }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 1 `
                -ErrorMessage "CatalogEntry 'chezmoi-drift' script path is not scripts/<os>/checks/Name.ps1"
            $result.category | Should -Be 'security'
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'falls back to reliability when category is outside the enum' {
            $entry = Build-NearlyValidEntry -Overrides @{ category = 'platform' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 4 `
                -ErrorMessage "CatalogEntry 'chezmoi-drift' category 'platform' not in allowed set"
            $result.category | Should -Be 'reliability'
            $result.severity | Should -Be 'UNKNOWN'
            $result.ran_successfully | Should -BeFalse
            { Assert-CheckResult $result } | Should -Not -Throw
        }
    }

    Context 'summary and error contract' {
        It 'sets ran_successfully false, UNKNOWN severity, and the full error' {
            $msg = "CatalogEntry 'chezmoi-drift' category 'platform' not in allowed set (checks.jsonc)"
            $entry = Build-NearlyValidEntry -Overrides @{ category = 'platform' }
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $entry -Index 0 -ErrorMessage $msg
            $result.severity | Should -Be 'UNKNOWN'
            $result.ran_successfully | Should -BeFalse
            $result.error | Should -Be $msg
            $result.summary | Should -Match '^catalog entry invalid, check did not run:'
            $result.summary | Should -BeLike "*$($msg.Split("`n")[0])*"
            { Assert-CheckResult $result } | Should -Not -Throw
        }

        It 'truncates summary to 240 chars when the error line is long' {
            $long = 'x' * 300
            $result = ConvertTo-InvalidCatalogEntryResult -Entry $null -Index 9 -ErrorMessage $long
            $result.summary.Length | Should -BeLessOrEqual 240
            { Assert-CheckResult $result } | Should -Not -Throw
        }
    }
}
