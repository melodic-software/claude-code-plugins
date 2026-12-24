#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Write-HealthResult.ps1'
    $script:Envelope = Join-Path $script:LibRoot 'Invoke-HealthCheckEnvelope.ps1'
}

Describe 'Invoke-HealthCheckEnvelope' -Tag 'lib' {
    BeforeEach {
        $id = 'envelope-probe'
        $category = 'network'
        $commands = @('noop')
        $script:Splat = @{
            Id             = $id
            Category       = $category
            Commands       = $commands
            FailureSummary = 'probe failed.'
            CheckBody      = {
                New-HealthResult -Id $id -Category $category -Os 'windows' `
                    -Severity 'OK' -Summary 'ok' -Commands $commands
            }
        }
    }

    It 'emits one JSON result and stamps the duration' {
        $json = . $script:Envelope @script:Splat
        $parsed = $json | ConvertFrom-Json
        $parsed.id | Should -Be 'envelope-probe'
        $parsed.severity | Should -Be 'OK'
        $parsed.duration_ms | Should -BeOfType [long]
        $parsed.ran_successfully | Should -BeTrue
    }

    It 'keeps the body result when the suite mocks Test-Path' {
        Mock Test-Path { $false }
        $parsed = (. $script:Envelope @script:Splat) | ConvertFrom-Json
        $parsed.severity | Should -Be 'OK'
    }

    It 'turns a thrown body into the UNKNOWN fallback' {
        $script:Splat.CheckBody = { throw 'boom' }
        $json = . $script:Envelope @script:Splat -FailureNeedsAdmin -FailureAdminFields 'secret'
        $parsed = $json | ConvertFrom-Json
        $parsed.severity | Should -Be 'UNKNOWN'
        $parsed.ran_successfully | Should -BeFalse
        $parsed.summary | Should -Be 'probe failed.'
        $parsed.error | Should -Be 'boom'
        $parsed.needs_admin | Should -BeTrue
        $parsed.detail.admin_fields | Should -Be @('secret')
    }

    It 'reports a body that returns <Count> results as UNKNOWN' -ForEach @(
        @{ Count = 0; Body = { } }
        @{ Count = 2; Body = { 'stray output'; 'result' } }
    ) {
        $script:Splat.CheckBody = $Body
        $parsed = (. $script:Envelope @script:Splat) | ConvertFrom-Json
        $parsed.severity | Should -Be 'UNKNOWN'
        $parsed.error | Should -Be 'Check envelope-probe did not produce exactly one health result.'
    }

    It 'resolves a mock through the check scope' {
        function Get-EnvelopeProbe { 'real' }
        Mock Get-EnvelopeProbe { 'mocked' }
        $script:Splat.CheckBody = {
            New-HealthResult -Id $id -Category $category -Os 'windows' `
                -Severity 'OK' -Summary (Get-EnvelopeProbe) -Commands $commands
        }
        $json = . $script:Envelope @script:Splat
        ($json | ConvertFrom-Json).summary | Should -Be 'mocked'
    }

    It 'passes -BodyArgument to the body, which can read the running stopwatch' {
        $script:Splat.CheckBody = {
            param([string[]] $MutedKeys)
            New-HealthResult -Id $id -Category $category -Os 'windows' `
                -Severity 'OK' -Summary "$($MutedKeys.Count) $($sw.IsRunning)" -Commands $commands
        }
        $json = . $script:Envelope @script:Splat -BodyArgument @{ MutedKeys = 'a', 'b' }
        ($json | ConvertFrom-Json).summary | Should -Be '2 True'
    }

    It 'returns the stamped object and does not write JSON when PassThru is set' {
        $returned = . $script:Envelope @script:Splat -PassThru
        $returned.summary | Should -Be 'ok'
        $returned.duration_ms | Should -BeOfType [int]
    }

    It 'still runs a custom check that sets variables instead of passing arguments' {
        $custom = Join-Path $TestDrive 'Test-Custom.ps1'
        @"
param([switch] `$Human)
Set-StrictMode -Version 3.0
. '$(Join-Path $script:LibRoot 'Write-HealthResult.ps1')'
`$id = 'custom-check'
`$category = 'config'
`$commands = @('noop')
`$FailureSummary = 'custom failed.'
`$PassThru = `$false
`$CheckBody = {
    `$result = New-HealthResult -Id `$id -Category `$category -Os 'windows' -Severity 'INFO' ``
        -Summary 'custom ok' -Commands `$commands
}
. '$script:Envelope'
"@ | Set-Content -LiteralPath $custom -Encoding utf8
        $parsed = (& $custom) | ConvertFrom-Json
        $parsed.id | Should -Be 'custom-check'
        $parsed.summary | Should -Be 'custom ok'
        & $custom -Human | Should -Be '[INFO] custom-check - custom ok'
    }

    It 'is the only envelope in the check family' {
        $checksDir = Join-Path $script:LibRoot '..\checks'
        $checks = @(Get-ChildItem -LiteralPath $checksDir -Filter '*.ps1' -File)
        $checks.Count | Should -BeGreaterThan 15
        foreach ($check in $checks) {
            $text = Get-Content -LiteralPath $check.FullName -Raw
            $text | Should -Not -Match 'Stopwatch\]::StartNew' -Because $check.Name
            $text | Should -Not -Match 'ConvertTo-HealthFailureResult' -Because $check.Name
            $text | Should -Not -Match 'Complete-HealthCheck' -Because $check.Name
            $text | Should -Not -Match 'Write-HealthResult -Human' -Because $check.Name
            $dotSource = "\. \(Join-Path \`$PSScriptRoot '\.\.\\lib\\Invoke-HealthCheckEnvelope\.ps1'\)"
            $tail = $check.Name -eq 'Test-Drivers.ps1' ? '\}' : '\z'
            $arguments = "-Id [^{}]+-CheckBody \`$checkBody( [^{}]+(\{[^{}]+\})?)?"
            $text | Should -Match "(?m)^\s*$dotSource $arguments\s*$tail" -Because $check.Name
        }
    }
}
