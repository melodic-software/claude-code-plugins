#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Assert-ApprovalState.ps1'

    function Build-ValidState {
        param([hashtable] $Overrides = @{})
        $base = [pscustomobject]@{
            schema_version = '1.0'
            remediations   = [pscustomobject]@{
                'clear-temp-files' = [pscustomobject]@{
                    approved    = $true
                    approved_at = '2026-04-22T10:00:00-04:00'
                }
            }
        }
        foreach ($k in $Overrides.Keys) {
            $base | Add-Member -NotePropertyName $k -NotePropertyValue $Overrides[$k] -Force
        }
        return $base
    }
}

Describe 'Assert-ApprovalState' -Tag 'lib' {
    Context 'valid states' {
        It 'accepts a minimal valid state (empty remediations map)' {
            $state = Build-ValidState -Overrides @{ remediations = [pscustomobject]@{} }
            Assert-ApprovalState $state | Should -BeTrue
        }

        It 'accepts a state with one remediation entry' {
            Assert-ApprovalState (Build-ValidState) | Should -BeTrue
        }

        It 'accepts a state with a migration block' {
            $state = Build-ValidState -Overrides @{
                migration = [pscustomobject]@{
                    migrated_from_todo_md = $true
                    migrated_at           = '2026-04-22T10:00:00-04:00'
                    source_checksum       = 'abc123'
                }
            }
            Assert-ApprovalState $state | Should -BeTrue
        }

        It 'accepts a state with a reviewed_checks record' {
            $state = Build-ValidState -Overrides @{
                reviewed_checks = [pscustomobject]@{
                    'my-check' = [pscustomobject]@{
                        reviewed    = $true
                        reviewed_at = '2026-10-21T12:00:00-04:00'
                        reviewed_by = 'setup apply'
                        notes       = $null
                    }
                }
            }
            Assert-ApprovalState $state | Should -BeTrue
        }
    }

    Context 'invalid states' {
        It 'rejects a reviewed_checks entry with <Case>' -ForEach @(
            @{
                Case    = 'no reviewed field'
                Entry   = [pscustomobject]@{ notes = 'looked at it' }
                Message = "*missing required field 'reviewed'*"
            }
            @{
                Case    = 'a non-boolean reviewed'
                Entry   = [pscustomobject]@{ reviewed = 'yes' }
                Message = '*reviewed must be a boolean*'
            }
        ) {
            $state = Build-ValidState -Overrides @{ reviewed_checks = [pscustomobject]@{ 'my-check' = $Entry } }
            { Assert-ApprovalState $state } | Should -Throw -ExpectedMessage $Message
        }

        It 'rejects null input' {
            { Assert-ApprovalState $null } | Should -Throw -ExpectedMessage '*is null*'
        }

        It 'rejects missing schema_version' {
            $state = [pscustomobject]@{ remediations = [pscustomobject]@{} }
            { Assert-ApprovalState $state } | Should -Throw -ExpectedMessage "*missing required field 'schema_version'*"
        }

        It 'rejects missing remediations' {
            $state = [pscustomobject]@{ schema_version = '1.0' }
            { Assert-ApprovalState $state } | Should -Throw -ExpectedMessage "*missing required field 'remediations'*"
        }

        It 'rejects unsupported schema_version' {
            $state = Build-ValidState -Overrides @{ schema_version = '2.0'; remediations = [pscustomobject]@{} }
            { Assert-ApprovalState $state } | Should -Throw -ExpectedMessage "*schema_version '2.0' is not supported*"
        }

        It 'rejects an entry <Case>' -ForEach @(
            @{
                Case    = 'missing approved'
                Entry   = [pscustomobject]@{ notes = 'forgot approved' }
                Message = "*missing required field 'approved'*"
            }
            @{
                Case    = 'with non-boolean approved'
                Entry   = [pscustomobject]@{ approved = 'yes please' }
                Message = '*approved must be a boolean*'
            }
        ) {
            $state = Build-ValidState -Overrides @{ remediations = [pscustomobject]@{ 'clear-temp-files' = $Entry } }
            { Assert-ApprovalState $state } | Should -Throw -ExpectedMessage $Message
        }

        It 'rejects a migration block with non-boolean migrated_from_todo_md' {
            $state = Build-ValidState -Overrides @{
                migration = [pscustomobject]@{ migrated_from_todo_md = 'yes' }
            }
            { Assert-ApprovalState $state } |
                Should -Throw -ExpectedMessage '*migrated_from_todo_md must be a boolean*'
        }
    }
}
