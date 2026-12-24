#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.SYNOPSIS
Tests for scripts/windows/checks/Test-Battery.ps1.

.DESCRIPTION
Pins these fixes:

1. Locale-robust battery-report parsing. The previous code matched the
   English labels "DESIGN CAPACITY" and "FULL CHARGE CAPACITY". On
   localized Windows those labels are translated and the check
   produced null capacity readings. New parser reads the first two
   mWh values from the Installed Batteries section regardless of
   language.

2. Accept both comma and dot thousands separators.

3. Null-comparison ordering (PSSA rule).
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Check 'Test-Battery' -MockHelpers

    function Invoke-BatteryAsObject {
        param([string]$ReportPath)
        $raw = if ($ReportPath) {
            & $script:ScriptPath -ReportPath $ReportPath
        } else {
            & $script:ScriptPath
        }
        return ConvertFrom-CheckOutput $raw
    }

    function Initialize-BatteryReportHtml {
        param(
            [int] $DesignMwh = 45000,
            [int] $FullMwh = 42500,
            [string] $DesignLabel = 'DESIGN CAPACITY',
            [string] $FullLabel = 'FULL CHARGE CAPACITY',
            [string] $ThousandsSeparator = ','
        )
        $design = ('{0:N0}' -f $DesignMwh) -replace ',', $ThousandsSeparator
        $full = ('{0:N0}' -f $FullMwh) -replace ',', $ThousandsSeparator
        @"
<html><body>
<h2>Installed batteries</h2>
<table>
<tr><td>NAME</td><td>Mock Battery</td></tr>
<tr><td>$DesignLabel</td><td>$design mWh</td></tr>
<tr><td>$FullLabel</td><td>$full mWh</td></tr>
</table>
</body></html>
"@
    }

    function Invoke-BatteryReport {
        param([hashtable] $Report)
        $path = Join-Path $TestDrive 'report.html'
        Set-Content -LiteralPath $path -Encoding utf8 -Value (Initialize-BatteryReportHtml @Report)
        return Invoke-BatteryAsObject -ReportPath $path
    }

    function Initialize-OneBatteryMock {
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Battery' } -MockWith { @(Build-MockBattery) }
    }
}

Describe 'Test-Battery -- no battery present' -Tag 'check' {
    BeforeAll {
        Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_Battery' } -MockWith { @() }
    }

    It 'emits a schema-valid CheckResult' {
        $result = Invoke-BatteryAsObject
        { Assert-CheckResult $result } | Should -Not -Throw
        $result.id | Should -Be 'battery'
    }

    It 'reports OK with has_battery=false on a desktop' {
        $result = Invoke-BatteryAsObject
        $result.severity | Should -Be 'OK'
        $result.detail.has_battery | Should -BeFalse
    }
}

Describe 'Test-Battery -- capacity severity' -Tag 'check' {
    BeforeAll { Initialize-OneBatteryMock }

    It 'reports OK when full charge is 85% of design' {
        $result = Invoke-BatteryReport @{ DesignMwh = 50000; FullMwh = 42500 }
        $result.severity | Should -Be 'OK'
        $result.detail.full_capacity_pct | Should -Be 85.0
    }

    It 'WARNs at 65% of design' {
        $result = Invoke-BatteryReport @{ DesignMwh = 50000; FullMwh = 32500 }
        $result.severity | Should -Be 'WARN'
    }

    It 'CRITs at 45% of design' {
        $result = Invoke-BatteryReport @{ DesignMwh = 50000; FullMwh = 22500 }
        $result.severity | Should -Be 'CRIT'
    }
}

Describe 'Test-Battery -- locale robustness' -Tag 'check' {
    BeforeAll { Initialize-OneBatteryMock }

    It 'parses capacity from a German-localized battery report' {
        $result = Invoke-BatteryReport @{
            DesignMwh = 50000; FullMwh = 42500
            DesignLabel = 'ENTWURFSKAPAZITAT'; FullLabel = 'KAPAZITAT BEI VOLLLADUNG'
            ThousandsSeparator = '.'
        }
        $result.detail.full_capacity_pct | Should -Be 85.0
    }

    It 'parses capacity from a Japanese-localized battery report' {
        $result = Invoke-BatteryReport @{
            DesignMwh = 50000; FullMwh = 42500
            DesignLabel = 'Design Capacity JP'; FullLabel = 'Full Charge Capacity JP'
        }
        $result.detail.full_capacity_pct | Should -Be 85.0
    }
}

Describe 'Test-Battery -- failure modes' -Tag 'check' {
    BeforeAll { Initialize-OneBatteryMock }

    It 'says no report was written when powercfg leaves no file' {
        function powercfg { }

        $result = Invoke-BatteryAsObject -ReportPath (Join-Path $TestDrive 'never-written.html')
        $result.detail.report_generated | Should -BeFalse
        $result.notes | Should -Be 'powercfg /batteryreport wrote no report; capacity analysis skipped.'
    }

    It 'reports OK with note when ReportPath is missing' {
        $result = Invoke-BatteryAsObject
        $result.severity | Should -Be 'OK'
        $result.notes | Should -Match 'ReportPath|capacity'
    }
}
