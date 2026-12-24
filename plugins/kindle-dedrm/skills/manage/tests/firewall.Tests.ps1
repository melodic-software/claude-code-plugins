#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for skills/manage/scripts/firewall.ps1.

.DESCRIPTION
Pins the fix for the NetSecurity enum hazard (#3368). `Get-NetFirewallRule`'s
`Enabled` property is an enum whose members are True = 1 and False = 2, so BOTH
values are non-zero and BOTH coerce to boolean $true. The script used to test it
for truthiness, which meant `enable` reported "already enabled" against a
disabled rule and never re-enabled it, and `disable` called
`Disable-NetFirewallRule` against a rule that was already disabled.

.NOTES
Run from the repository root:

    Invoke-Pester -Path plugins/kindle-dedrm/skills/manage/tests -Output Detailed

The `enable` and `disable` branches sit behind an elevation gate that exits 2
before reaching the guard, and `Test-IsElevated` is defined inside the script,
so it shadows anything a test could inject. Those guards are therefore exercised
by lifting the REAL condition expressions out of the script's AST and evaluating
them against a rule object, rather than by asserting on a copy of the source
text. The `check` action needs no elevation and is driven end to end.
#>

enum FakeNetSecurityEnabled {
    True = 1
    False = 2
}

BeforeAll {
    $script:ScriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/firewall.ps1'

    function Get-EnabledGuard {
        param([Parameter(Mandatory)] [string] $Action)
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            $script:ScriptPath, [ref]$null, [ref]$null)
        $switchAst = $ast.Find(
            { param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] },
            $true)
        $clause = $switchAst.Clauses | Where-Object { $_.Item1.Extent.Text -eq "'$Action'" }
        if (-not $clause) { throw "No '$Action' clause in $script:ScriptPath." }
        $ifAst = $clause.Item2.Find({
                param($n)
                $n -is [System.Management.Automation.Language.IfStatementAst] -and
                $n.Clauses[0].Item1.Extent.Text -match '\$rule\.Enabled'
            }, $true)
        if (-not $ifAst) { throw "No `$rule.Enabled guard in the '$Action' clause of $script:ScriptPath." }
        $text = $ifAst.Clauses[0].Item1.Extent.Text
        return [pscustomobject]@{
            Text  = $text
            Guard = [scriptblock]::Create("param(`$rule) $text")
        }
    }
}

Describe 'firewall.ps1' {
    Context 'the Enabled enum this suite stands in for' {
        BeforeDiscovery {
            Import-Module NetSecurity -ErrorAction SilentlyContinue
            $enabledType = 'Microsoft.PowerShell.Cmdletization.GeneratedTypes.NetSecurity.Enabled' -as [type]
            $script:noNetSecurity = $null -eq $enabledType
        }

        It 'matches the real NetSecurity enum: False is 2, non-zero, and renders "False"' -Skip:$script:noNetSecurity {
            Import-Module NetSecurity -ErrorAction SilentlyContinue
            $real = 'Microsoft.PowerShell.Cmdletization.GeneratedTypes.NetSecurity.Enabled' -as [type]
            $real | Should -Not -BeNullOrEmpty
            [int]$real::False | Should -Be ([int][FakeNetSecurityEnabled]::False)
            [int]$real::True | Should -Be ([int][FakeNetSecurityEnabled]::True)
            "$($real::False)" | Should -Be 'False'
            [bool]$real::False | Should -BeTrue
        }
    }

    Context 'enable guard' {
        BeforeAll {
            $script:guard = Get-EnabledGuard -Action 'enable'
        }

        It 'fires for a disabled rule so the rule is re-enabled' {
            $rule = [pscustomobject]@{ Enabled = [FakeNetSecurityEnabled]::False }
            [bool](& $script:guard.Guard $rule) | Should -BeTrue -Because `
                "'$($script:guard.Text)' must treat a disabled rule as needing re-enabling"
        }

        It 'does not fire for an already-enabled rule' {
            $rule = [pscustomobject]@{ Enabled = [FakeNetSecurityEnabled]::True }
            [bool](& $script:guard.Guard $rule) | Should -BeFalse
        }

        It 'is not a bare truthiness test' {
            $script:guard.Text | Should -BeLike '*True*'
        }
    }

    Context 'disable guard' {
        BeforeAll {
            $script:guard = Get-EnabledGuard -Action 'disable'
        }

        It 'does not fire for an already-disabled rule' {
            $rule = [pscustomobject]@{ Enabled = [FakeNetSecurityEnabled]::False }
            [bool](& $script:guard.Guard $rule) | Should -BeFalse -Because `
                "'$($script:guard.Text)' must not call Disable-NetFirewallRule on a disabled rule"
        }

        It 'fires for an enabled rule' {
            $rule = [pscustomobject]@{ Enabled = [FakeNetSecurityEnabled]::True }
            [bool](& $script:guard.Guard $rule) | Should -BeTrue
        }

        It 'is not a bare truthiness test' {
            $script:guard.Text | Should -BeLike '*True*'
        }
    }

    Context 'both guards tolerate the other shapes Enabled arrives in' {
        BeforeAll {
            $script:enable = Get-EnabledGuard -Action 'enable'
            $script:disable = Get-EnabledGuard -Action 'disable'
        }

        It 'reads plain "False"/"True" strings the same way' {
            $rule = [pscustomobject]@{ Enabled = 'False' }
            [bool](& $script:enable.Guard $rule) | Should -BeTrue
            [bool](& $script:disable.Guard $rule) | Should -BeFalse

            $rule = [pscustomobject]@{ Enabled = 'True' }
            [bool](& $script:enable.Guard $rule) | Should -BeFalse
            [bool](& $script:disable.Guard $rule) | Should -BeTrue
        }

        It 'does not break when Enabled arrives as a plain boolean' {
            $rule = [pscustomobject]@{ Enabled = $false }
            [bool](& $script:enable.Guard $rule) | Should -BeTrue
            [bool](& $script:disable.Guard $rule) | Should -BeFalse

            $rule = [pscustomobject]@{ Enabled = $true }
            [bool](& $script:enable.Guard $rule) | Should -BeFalse
            [bool](& $script:disable.Guard $rule) | Should -BeTrue
        }
    }

    Context 'check action, end to end' {
        BeforeAll {
            function Invoke-FirewallCheck {
                param([Parameter(Mandatory)] [string] $EnabledMember)
                $child = @"
enum FakeNetSecurityEnabled { True = 1; False = 2 }
function Get-NetFirewallRule {
    param([string] `$DisplayName, `$ErrorAction)
    [pscustomobject]@{
        DisplayName = `$DisplayName
        Enabled     = [FakeNetSecurityEnabled]::$EnabledMember
        Action      = 'Block'
        Direction   = 'Outbound'
    }
}
& '$($script:ScriptPath)' -Action check
exit `$LASTEXITCODE
"@
                $out = pwsh -NoProfile -Command $child 2>&1 | Out-String
                return [pscustomobject]@{ Output = $out; ExitCode = $LASTEXITCODE }
            }
        }

        It 'reports a disabled rule as Enabled=False rather than as enabled' {
            $r = Invoke-FirewallCheck -EnabledMember 'False'
            $r.Output | Should -Match 'present, Enabled=False'
            $r.ExitCode | Should -Be 0
        }

        It 'reports an enabled rule as Enabled=True' {
            $r = Invoke-FirewallCheck -EnabledMember 'True'
            $r.Output | Should -Match 'present, Enabled=True'
            $r.ExitCode | Should -Be 0
        }
    }
}
