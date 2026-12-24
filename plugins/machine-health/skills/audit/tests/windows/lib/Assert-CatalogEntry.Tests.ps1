#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" `
        -LibScript 'ConvertFrom-Jsonc.ps1', 'Assert-CatalogEntry.ps1'

    function Build-ValidEntry {
        param([hashtable] $Overrides = @{})
        $base = [ordered]@{
            id               = 'disk-space'
            category         = 'storage'
            os               = @('windows')
            script           = 'scripts/windows/checks/Test-DiskHealth.ps1'
            severity_rules   = 'reference/windows/check-catalog.md#2'
            needs_admin      = $false
            enabled          = $true
            deprecated       = $false
            added_on         = '2026-04-22'
            crash_count      = 0
            identical_streak = 0
        }
        foreach ($k in $Overrides.Keys) { $base[$k] = $Overrides[$k] }
        return [pscustomobject]$base
    }
}

Describe 'Assert-CatalogEntry' -Tag 'lib' {
    Context 'valid entries' {
        It 'accepts a minimal valid entry' {
            Assert-CatalogEntry (Build-ValidEntry) | Should -BeTrue
        }

        It 'accepts a deprecated entry with a reason' {
            $entry = Build-ValidEntry -Overrides @{
                deprecated         = $true
                deprecation_reason = 'replaced by Foo'
            }
            Assert-CatalogEntry $entry | Should -BeTrue
        }

        It 'accepts an entry targeting multiple operating systems' {
            $entry = Build-ValidEntry -Overrides @{ os = @('windows', 'linux') }
            Assert-CatalogEntry $entry | Should -BeTrue
        }

        It 'accepts an entry with the cadence extension field' {
            $entry = Build-ValidEntry -Overrides @{ cadence = 'monthly' }
            Assert-CatalogEntry $entry | Should -BeTrue
        }

        It 'accepts the config category (declared-configuration drift checks)' {
            $entry = Build-ValidEntry -Overrides @{ category = 'config' }
            Assert-CatalogEntry $entry | Should -BeTrue
        }
    }

    Context 'invalid entries' {
        It 'rejects a missing required field' {
            $entry = [pscustomobject]@{ id = 'x' }
            { Assert-CatalogEntry $entry } | Should -Throw -ExpectedMessage '*missing required field*'
        }

        It 'rejects <Case>' -ForEach @(
            @{ Case = 'a non-kebab-case id'; Overrides = @{ id = 'DiskSpace' }; Message = '*kebab-case*' }
            @{
                Case      = 'an unknown category'
                Overrides = @{ category = 'hairdryers' }
                Message   = '*category*not in allowed set*'
            }
            @{ Case = 'an empty os array'; Overrides = @{ os = @() }; Message = '*os list is empty*' }
            @{
                Case      = 'a non-windows/macos/linux os value'
                Overrides = @{ os = @('bsd') }
                Message   = "*os 'bsd' not in allowed set*"
            }
            @{
                Case      = 'a script path outside the expected shape'
                Overrides = @{ script = 'checks/foo.ps1' }
                Message   = '*scripts/<os>/checks/Name.ps1*'
            }
            @{
                Case      = 'a malformed added_on date'
                Overrides = @{ added_on = 'April 2026' }
                Message   = '*ISO 8601 date*'
            }
            @{
                Case      = 'deprecated=true without a deprecation_reason'
                Overrides = @{ deprecated = $true }
                Message   = '*no deprecation_reason*'
            }
            @{ Case = 'negative crash_count'; Overrides = @{ crash_count = -1 }; Message = '*crash_count is negative*' }
            @{
                Case      = 'an unknown cadence'
                Overrides = @{ cadence = 'hourly' }
                Message   = "*cadence 'hourly' not in allowed set*"
            }
        ) {
            $entry = Build-ValidEntry -Overrides $Overrides
            { Assert-CatalogEntry $entry } | Should -Throw -ExpectedMessage $Message
        }
    }
}

Describe 'Catalog integration: catalog/checks.jsonc conforms to schema' -Tag 'integration' {
    BeforeAll {
        $script:CatalogPath = Join-Path $script:SkillRoot 'catalog\checks.jsonc'
        $script:Catalog = ConvertFrom-Jsonc -InputText (
            Get-Content -LiteralPath $script:CatalogPath -Raw)
    }

    It 'parses the real catalog as JSONC' {
        $script:Catalog | Should -Not -BeNull
        $script:Catalog.checks | Should -Not -BeNull
        @($script:Catalog.checks).Count | Should -BeGreaterThan 0
    }

    It 'every entry passes Assert-CatalogEntry' {
        foreach ($entry in $script:Catalog.checks) {
            { Assert-CatalogEntry $entry -Because 'checks.jsonc integration test' } |
                Should -Not -Throw
        }
    }

    It 'every entry id is unique' {
        $ids = @($script:Catalog.checks | ForEach-Object { $_.id })
        $duplicates = $ids | Group-Object | Where-Object { $_.Count -gt 1 }
        $duplicates | Should -BeNullOrEmpty
    }

    It 'every script path points to a file that exists on disk' {
        foreach ($entry in $script:Catalog.checks) {
            $expectedPath = Join-Path $script:SkillRoot $entry.script
            Test-Path -LiteralPath $expectedPath | Should -BeTrue -Because "$($entry.id) -> $expectedPath"
        }
    }
}

Describe 'Category vocabulary: schemas and validators agree' -Tag 'lib' {
    BeforeAll {
        . (Join-Path $script:LibRoot 'Assert-CheckResult.ps1')
        . (Join-Path $script:LibRoot 'Write-HealthResult.ps1')
        $schemasRoot = Join-Path $script:SkillRoot 'catalog\schemas'
        $checksSchema = Get-Content -LiteralPath (Join-Path $schemasRoot 'checks.schema.json') -Raw |
            ConvertFrom-Json
        $resultSchema = Get-Content -LiteralPath (Join-Path $schemasRoot 'check-result.schema.json') -Raw |
            ConvertFrom-Json
        $script:CatalogCategories = @($checksSchema.'$defs'.CheckEntry.properties.category.enum)
        $script:ResultCategories = @($resultSchema.properties.category.enum)

        function Get-ValidatorCategorySet {
            param([Parameter(Mandatory)] [string] $Path)
            $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                $Path, [ref]$null, [ref]$null)
            $assignments = @($ast.FindAll({
                        param($node)
                        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                        $node.Left.Extent.Text -eq '$validCategories'
                    }, $true))
            if ($assignments.Count -ne 1) {
                throw "Expected exactly one `$validCategories assignment in $Path, found $($assignments.Count)."
            }
            $right = $assignments[0].Right
            $expr = if ($right -is [System.Management.Automation.Language.PipelineAst]) {
                $right.GetPureExpression()
            } else {
                $right.Expression
            }
            @($expr.SafeGetValue())
        }
    }

    It 'the two schemas declare the same category set' {
        $script:CatalogCategories | Should -Be $script:ResultCategories
    }

    It 'Assert-CatalogEntry accepts exactly the schema-declared set (both directions)' {
        $validatorSet = Get-ValidatorCategorySet (Join-Path $script:LibRoot 'Assert-CatalogEntry.ps1')
        ($validatorSet | Sort-Object) | Should -Be ($script:CatalogCategories | Sort-Object)
    }

    It 'Assert-CheckResult accepts exactly the schema-declared set (both directions)' {
        $validatorSet = Get-ValidatorCategorySet (Join-Path $script:LibRoot 'Assert-CheckResult.ps1')
        ($validatorSet | Sort-Object) | Should -Be ($script:ResultCategories | Sort-Object)
    }

    It 'ConvertTo-InvalidCatalogEntryResult accepts exactly the schema-declared set (both directions)' {
        $validatorSet = Get-ValidatorCategorySet (Join-Path $script:LibRoot 'ConvertTo-InvalidCatalogEntryResult.ps1')
        ($validatorSet | Sort-Object) | Should -Be ($script:ResultCategories | Sort-Object)
    }

    It 'Assert-CatalogEntry accepts every schema-declared category' {
        $script:CatalogCategories.Count | Should -BeGreaterThan 0
        foreach ($cat in $script:CatalogCategories) {
            $entry = Build-ValidEntry -Overrides @{ category = $cat }
            Assert-CatalogEntry $entry -Because "schema category '$cat'" | Should -BeTrue
        }
    }

    It 'Assert-CheckResult accepts every schema-declared category' {
        foreach ($cat in $script:ResultCategories) {
            $result = New-HealthResult -Id 'parity-probe' -Category $cat -Os 'windows' `
                -Severity 'OK' -Summary 'category parity probe'
            Assert-CheckResult $result -Because "schema category '$cat'" | Should -BeTrue
        }
    }
}
