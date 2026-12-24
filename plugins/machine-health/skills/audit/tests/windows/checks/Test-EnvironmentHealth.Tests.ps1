#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/checks/Test-EnvironmentHealth.ps1.

.DESCRIPTION
The check reads persisted Environment registry keys via Get-Item. Tests
materialize fixtures/windows/Environment/*.json into temp directories and
mock Get-Item to return Build-MockEnvironmentKey objects. $env:PATH is
redirected to the fixture's process_path so shadowing uses a known order
and the host PATH cannot leak into the result.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Check 'Test-EnvironmentHealth' `
        -AsObject 'Invoke-EnvironmentHealthAsObject' -MockHelpers
    $script:FixtureRoot = Join-Path $script:TestsRoot 'fixtures\windows\Environment'

    function Expand-FixtureToken {
        param([string] $Value, [hashtable] $TokenMap)
        foreach ($t in $TokenMap.Keys) {
            $Value = $Value.Replace("{$t}", $TokenMap[$t])
        }
        return $Value
    }

    function Expand-FixturePathValue {
        param($Spec, [hashtable] $TokenMap)
        $value = Expand-FixtureToken -Value ([string]$Spec.value) -TokenMap $TokenMap
        $padTo = 0
        if ($Spec.PSObject.Properties['pad_to'] -and $null -ne $Spec.pad_to) {
            $padTo = [int]$Spec.pad_to
        }
        if ($padTo -gt $value.Length) {
            $value = $value + ';' + ('x' * ($padTo - $value.Length - 1))
        }
        return $value
    }

    function Convert-FixtureScope {
        param($ScopeObject, [hashtable] $TokenMap)
        $entries = @{}
        if ($null -eq $ScopeObject) { return $entries }
        foreach ($prop in $ScopeObject.PSObject.Properties) {
            $spec = $prop.Value
            $kind = [string]$spec.kind
            $value = Expand-FixturePathValue -Spec $spec -TokenMap $TokenMap
            $entries[$prop.Name] = @{ Kind = $kind; Value = $value }
        }
        return $entries
    }

    function Import-EnvironmentFixture {
        param(
            [Parameter(Mandatory)] [string] $Name,
            [Parameter(Mandatory)] [string] $TempRoot
        )
        $doc = Get-Content -LiteralPath (Join-Path $script:FixtureRoot "$Name.json") -Raw | ConvertFrom-Json
        $tokenMap = @{}
        foreach ($prop in $doc.dirs.PSObject.Properties) {
            $token = $prop.Name
            $spec = $prop.Value
            $path = Join-Path $TempRoot $token
            $tokenMap[$token] = $path
            if ($spec.exists) {
                New-Item -ItemType Directory -Path $path -Force | Out-Null
                foreach ($file in @($spec.files)) {
                    Set-Content -LiteralPath (Join-Path $path $file) -Value ''
                }
            }
        }

        $userEntries = Convert-FixtureScope -ScopeObject $doc.user -TokenMap $tokenMap
        $machineEntries = Convert-FixtureScope -ScopeObject $doc.machine -TokenMap $tokenMap

        $processParts = @()
        foreach ($part in @($doc.process_path)) {
            $processParts += Expand-FixtureToken -Value ([string]$part) -TokenMap $tokenMap
        }

        return [pscustomobject]@{
            UserKey     = Build-MockEnvironmentKey -Entries $userEntries
            MachineKey  = Build-MockEnvironmentKey -Entries $machineEntries
            ProcessPath = ($processParts -join ';')
        }
    }

    function Install-EnvironmentMock {
        param($Fixture)
        $userKey = $Fixture.UserKey
        $machineKey = $Fixture.MachineKey
        Mock Get-Item -ParameterFilter { $LiteralPath -eq 'HKCU:\Environment' } -MockWith (
            { $userKey }.GetNewClosure()
        )
        Mock Get-Item -ParameterFilter {
            $LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
        } -MockWith (
            { $machineKey }.GetNewClosure()
        )
    }

    function Use-EnvironmentFixture {
        param([string] $Name)
        $fixture = Import-EnvironmentFixture -Name $Name -TempRoot $script:tmpDir
        $env:PATH = $fixture.ProcessPath
        Install-EnvironmentMock $fixture
        return $fixture
    }
}

Describe 'Test-EnvironmentHealth' -Tag 'check' {
    BeforeEach {
        $script:tmpDir = Initialize-MachineHealthTempDir -Prefix 'machine-health-env'
        $script:priorPath = $env:PATH
        $script:priorPathext = $env:PATHEXT
        $env:PATHEXT = '.COM;.EXE;.BAT;.CMD'
    }

    AfterEach {
        $env:PATH = $script:priorPath
        $env:PATHEXT = $script:priorPathext
        Remove-Item Env:MH_ENV_SYSROOT -ErrorAction SilentlyContinue
        Remove-Item Env:MH_ENV_MISSING -ErrorAction SilentlyContinue
        Remove-MachineHealthTempDir -Path $script:tmpDir
    }

    Context 'healthy fixture' {
        It 'emits a schema-valid OK CheckResult' {
            $null = Use-EnvironmentFixture 'healthy'

            $result = Invoke-EnvironmentHealthAsObject
            { Assert-CheckResult $result } | Should -Not -Throw
            $result.id | Should -Be 'environment-health'
            $result.category | Should -Be 'config'
            $result.severity | Should -Be 'OK'
            $result.ran_successfully | Should -BeTrue
            $result.needs_admin | Should -BeFalse
            $result.detail.user_path_is_expand_sz | Should -BeTrue
            $result.detail.disable_autoupdater | Should -HaveCount 0
            $result.detail.missing_path_dirs | Should -HaveCount 0
            $result.detail.duplicate_path_entries | Should -HaveCount 0
            $result.detail.shadowed_executables | Should -HaveCount 0
            $result.detail.credential_named_vars | Should -HaveCount 0
            $result.notes | Should -Match 'Detect-only'
        }

        It 'supports -Human without throwing' {
            $null = Use-EnvironmentFixture 'healthy'

            $out = & $script:ScriptPath -Human
            ($out | Out-String) | Should -Match '\[OK\] environment-health'
        }
    }

    Context 'DISABLE_AUTOUPDATER' {
        It 'warns when User-scope DISABLE_AUTOUPDATER is truthy' {
            $null = Use-EnvironmentFixture 'disable-autoupdater'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'WARN'
            $result.summary | Should -Match 'DISABLE_AUTOUPDATER'
            $result.detail.disable_autoupdater | Should -HaveCount 1
            $result.detail.disable_autoupdater[0].scope | Should -Be 'user'
            $result.detail.disable_autoupdater[0].disables_updates | Should -BeTrue
        }
    }

    Context 'REG_EXPAND_SZ PATH tokens' {
        It 'expands %VAR% before existence and scope checks; length stays unexpanded' {
            $null = Use-EnvironmentFixture 'expand-path-tokens'
            $env:MH_ENV_SYSROOT = $script:tmpDir
            Remove-Item Env:MH_ENV_MISSING -ErrorAction SilentlyContinue

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'INFO'
            $result.detail.user_path_length | Should -Be ('%MH_ENV_SYSROOT%/userBin').Length
            $result.detail.missing_path_dirs | Should -HaveCount 1
            $result.detail.missing_path_dirs[0].path | Should -Be '%MH_ENV_MISSING%/ghost'
            $result.detail.missing_path_dirs[0].scope | Should -Be 'machine'
            $result.detail.shadowed_executables | Should -HaveCount 1
            $result.detail.shadowed_executables[0].winner_scope | Should -Be 'user'
            $result.detail.shadowed_executables[0].warn | Should -BeFalse
        }
    }

    Context 'PATH missing and duplicate entries' {
        It 'reports INFO for a missing dir and a duplicate User Path entry' {
            $null = Use-EnvironmentFixture 'duplicate-and-missing-path'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'INFO'
            $result.detail.missing_path_dirs | Should -HaveCount 1
            $result.detail.missing_path_dirs[0].scope | Should -Be 'user'
            $result.detail.duplicate_path_entries | Should -HaveCount 1
            $result.detail.duplicate_path_entries[0].count | Should -Be 2
        }

        It 'reports a PATH entry whose name is too long to look up as missing' {
            $entry = Join-Path $script:tmpDir ('x' * 300)
            $env:PATH = $script:tmpDir
            Install-EnvironmentMock ([pscustomobject]@{
                    UserKey    = Build-MockEnvironmentKey `
                        -Entries @{ Path = @{ Kind = 'ExpandString'; Value = $entry } }
                    MachineKey = Build-MockEnvironmentKey -Entries @{}
                })

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'INFO'
            $result.summary | Should -BeExactly 'Persisted PATH/environment: 1 missing PATH dir(s)'
            $result.detail.missing_path_dirs | Should -HaveCount 1
            $result.detail.missing_path_dirs[0].path | Should -BeExactly $entry
        }
    }

    Context 'shadowed executables' {
        It 'reports INFO when User wins over Machine for the same name' {
            $null = Use-EnvironmentFixture 'shadowed-exe'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'INFO'
            $result.detail.shadowed_executables | Should -HaveCount 1
            $result.detail.shadowed_executables[0].name | Should -Be 'git.exe'
            $result.detail.shadowed_executables[0].winner_scope | Should -Be 'user'
            $result.detail.shadowed_executables[0].warn | Should -BeFalse
        }

        It 'warns when the winner is Machine while a User copy also exists' {
            $null = Use-EnvironmentFixture 'shadow-machine-wins'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'WARN'
            $result.detail.shadowed_executables | Should -HaveCount 1
            $result.detail.shadowed_executables[0].winner_scope | Should -Be 'machine'
            $result.detail.shadowed_executables[0].warn | Should -BeTrue
            $result.detail.process_path_shadow_warn_count | Should -Be 1
            $result.summary | Should -Match '^Process PATH: 1 shadowed'
            $result.summary | Should -Not -Match 'Persisted'
        }

        It 'keeps persisted-PATH and process-PATH findings in separate summary clauses' {
            $null = Use-EnvironmentFixture 'persisted-and-shadow'
            $clauses = 'Persisted PATH/environment: .*DISABLE_AUTOUPDATER.*\. Process PATH: 1 shadowed'

            $result = Invoke-EnvironmentHealthAsObject
            $result.summary | Should -Match $clauses
        }
    }

    Context 'User Path value kind and length' {
        It 'warns when HKCU Path is REG_SZ' {
            $null = Use-EnvironmentFixture 'path-reg-sz'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'WARN'
            $result.detail.user_path_kind | Should -Be 'String'
            $result.detail.user_path_is_expand_sz | Should -BeFalse
            $result.summary | Should -Match 'REG_SZ'
        }

        It 'warns when User Path length is at least 1800' {
            $null = Use-EnvironmentFixture 'path-length-warn'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'WARN'
            $result.detail.user_path_length | Should -Be 1800
        }

        It 'is CRIT when User Path length reaches 2047' {
            $null = Use-EnvironmentFixture 'path-length-crit'

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'CRIT'
            $result.detail.user_path_length | Should -Be 2047
        }
    }

    Context 'credential-named variables' {
        It 'reports names and scopes and never reads or emits values' {
            $fx = Use-EnvironmentFixture 'credential-names'

            $raw = Join-CheckOutput (& $script:ScriptPath)
            $raw | Should -Not -Match 'super-secret-gh-token-2866-must-never-appear'
            $raw | Should -Not -Match 'planted-api-key-value-do-not-log'
            $raw | Should -Not -Match 'planted-secret-value-do-not-log'
            $raw | Should -Not -Match 'planted-password-value-do-not-log'

            $result = $raw | ConvertFrom-Json
            { Assert-CheckResult $result } | Should -Not -Throw
            $result.severity | Should -Be 'WARN'
            $names = @($result.detail.credential_named_vars | ForEach-Object { $_.name }) | Sort-Object
            $names | Should -Be @('ACME_SECRET', 'DB_PASSWORD', 'GITHUB_TOKEN', 'MY_API_KEY')
            foreach ($row in $result.detail.credential_named_vars) {
                $row.PSObject.Properties.Name | Should -Not -Contain 'value'
                $row.scope | Should -Be 'user'
            }

            $fx.UserKey.GetValueCalls | Should -Not -Contain 'GITHUB_TOKEN'
            $fx.UserKey.GetValueCalls | Should -Not -Contain 'MY_API_KEY'
            $fx.UserKey.GetValueCalls | Should -Not -Contain 'ACME_SECRET'
            $fx.UserKey.GetValueCalls | Should -Not -Contain 'DB_PASSWORD'
            $fx.UserKey.GetValueCalls | Should -Contain 'Path'

            $human = (& $script:ScriptPath -Human | Out-String)
            $human | Should -Not -Match 'super-secret-gh-token-2866-must-never-appear'
        }
    }

    Context 'degraded machine scope' {
        It 'continues with User-scope findings when HKLM Environment is unreadable' {
            $null = Use-EnvironmentFixture 'disable-autoupdater'
            Mock Get-Item -ParameterFilter {
                $LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
            } -MockWith {
                throw 'Access is denied.'
            }

            $result = Invoke-EnvironmentHealthAsObject
            $result.ran_successfully | Should -BeTrue
            $result.detail.machine_scope_readable | Should -BeFalse
            $result.detail.disable_autoupdater | Should -HaveCount 1
            $result.notes | Should -Match 'Machine Environment unreadable'
        }
    }

    Context 'must never write' {
        It 'does not call registry or environment mutators' {
            $null = Use-EnvironmentFixture 'healthy'
            Mock Set-ItemProperty { throw 'mutation forbidden: Set-ItemProperty' }
            Mock Set-Item { throw 'mutation forbidden: Set-Item' }
            Mock Clear-ItemProperty { throw 'mutation forbidden: Clear-ItemProperty' }
            Mock Remove-ItemProperty { throw 'mutation forbidden: Remove-ItemProperty' }

            $result = Invoke-EnvironmentHealthAsObject
            $result.ran_successfully | Should -BeTrue
            $result.severity | Should -Be 'OK'
        }
    }

    Context 'registry read failure' {
        It 'returns UNKNOWN when HKCU Environment cannot be read' {
            Mock Get-Item -ParameterFilter { $LiteralPath -eq 'HKCU:\Environment' } -MockWith {
                throw 'HKCU Environment missing'
            }
            Mock Get-Item -ParameterFilter {
                $LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
            } -MockWith {
                Build-MockEnvironmentKey -Entries @{}
            }

            $result = Invoke-EnvironmentHealthAsObject
            $result.severity | Should -Be 'UNKNOWN'
            $result.ran_successfully | Should -BeFalse
            $result.error | Should -Match 'HKCU Environment missing'
        }
    }
}
