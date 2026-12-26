#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Assert-CheckResult.ps1' -MockHelpers
    . (Join-Path $script:TestsRoot 'helpers\Invoke-FixtureRedaction.ps1')

    $script:SavedUserName = $env:USERNAME
    $script:SavedComputerName = $env:COMPUTERNAME
    if (-not $env:USERNAME) { $env:USERNAME = 'scaffolduser' }
    if (-not $env:COMPUTERNAME) { $env:COMPUTERNAME = 'SCAFFOLDHOST' }

    function Build-SampleCheckResult {
        param([hashtable] $Override = @{})
        $fields = @{
            id = 'disk-space'; category = 'storage'; os = 'windows'
            ran_at = (Get-Date).ToString('o'); severity = 'OK'
            summary = 'healthy'; detail = @{}; commands = @()
            needs_admin = $false; ran_successfully = $true; duration_ms = 10
            trend = $null; notes = $null; error = $null
        }
        foreach ($name in $Override.Keys) { $fields[$name] = $Override[$name] }
        return [pscustomobject]$fields
    }
}

AfterAll {
    $env:USERNAME = $script:SavedUserName
    $env:COMPUTERNAME = $script:SavedComputerName
}

Describe 'Scaffold -- Assert-CheckResult' {
    Context 'valid CheckResult shapes' {
        It 'accepts a minimal OK result' {
            $r = Build-SampleCheckResult
            Assert-CheckResult $r | Should -BeTrue
        }

        It 'accepts an UNKNOWN result with error' {
            $r = Build-SampleCheckResult @{
                id = 'defender'; category = 'security'; severity = 'UNKNOWN'; summary = 'Defender cmdlets unavailable.'
                ran_successfully = $false; notes = 'Module blocked'; error = 'Get-MpComputerStatus missing'
            }
            Assert-CheckResult $r | Should -BeTrue
        }
    }

    Context 'invalid CheckResult shapes' {
        It 'rejects a missing required field' {
            $r = [pscustomobject]@{ id = 'x'; category = 'storage' }
            { Assert-CheckResult $r } | Should -Throw -ExpectedMessage '*missing required field*'
        }

        It 'rejects an invalid severity' {
            $r = Build-SampleCheckResult @{ severity = 'BAD' }
            { Assert-CheckResult $r } | Should -Throw -ExpectedMessage '*severity*not in allowed set*'
        }

        It 'rejects ran_successfully=false without UNKNOWN severity' {
            $r = Build-SampleCheckResult @{ ran_successfully = $false; error = 'x' }
            { Assert-CheckResult $r } | Should -Throw -ExpectedMessage '*severity must be UNKNOWN*'
        }

        It 'rejects a non-kebab-case id' {
            $r = Build-SampleCheckResult @{ id = 'DiskSpace' }
            { Assert-CheckResult $r } | Should -Throw -ExpectedMessage '*kebab-case*'
        }
    }
}

Describe 'Scaffold -- Mock factories' {
    It 'Build-MockVolume returns expected shape' {
        $v = Build-MockVolume -DriveLetter C -SizeGB 500 -FreeGB 100
        $v.DriveLetter | Should -Be 'C'
        $v.Size | Should -Be ([long](500 * 1GB))
        $v.SizeRemaining | Should -Be ([long](100 * 1GB))
        $v.FileSystem | Should -Be 'NTFS'
    }

    It 'Build-MockVolume supports unlettered volumes' {
        $v = Build-MockVolume
        $v.DriveLetter | Should -BeNullOrEmpty
    }

    It 'Build-MockPartition respects Type validation' {
        $p = Build-MockPartition -Type Recovery
        $p.Type | Should -Be 'Recovery'
    }

    It 'Build-MockPhysicalDisk defaults to Healthy' {
        $d = Build-MockPhysicalDisk
        $d.HealthStatus | Should -Be 'Healthy'
        $d.OperationalStatus | Should -Contain 'OK'
    }

    It 'Build-MockReliabilityCounter exposes TemperatureMax for device-relative thresholds' {
        $c = Build-MockReliabilityCounter -Temperature 60 -TemperatureMax 70
        $c.Temperature | Should -Be 60
        $c.TemperatureMax | Should -Be 70
    }

    It 'Build-MockService supports stopped state' {
        $s = Build-MockService -Name 'wuauserv' -StartType Automatic -Status Stopped
        $s.Status | Should -Be 'Stopped'
        $s.StartType | Should -Be 'Automatic'
    }

    It 'Build-MockDefenderComputerStatus returns healthy defaults' {
        $m = Build-MockDefenderComputerStatus
        $m.RealTimeProtectionEnabled | Should -BeTrue
        $m.AntivirusSignatureAge | Should -Be 1
    }

    It 'Build-MockEnvironmentKey exposes GetValueNames/GetValueKind/GetValue' {
        $k = Build-MockEnvironmentKey -Entries @{
            Path              = @{ Kind = 'ExpandString'; Value = 'C:\bin' }
            GITHUB_TOKEN      = @{ Kind = 'String'; Value = 'planted-secret' }
        }
        $k.GetValueNames() | Should -Contain 'Path'
        $k.GetValueKind('Path') | Should -Be 'ExpandString'
        $k.GetValue('Path', $null, 1) | Should -Be 'C:\bin'
        $k.GetValueCalls | Should -Contain 'Path'
    }
}

Describe 'Scaffold -- Invoke-FixtureRedaction' {
    It 'replaces username inside string values' {
        $payload = [pscustomobject]@{ Path = "C:\Users\$env:USERNAME\Documents\foo.txt" }
        $out = Invoke-FixtureRedaction -InputObject $payload
        $out.Path | Should -Not -Match ([regex]::Escape($env:USERNAME))
        $out.Path | Should -Match '__USERNAME__'
    }

    It 'replaces hostname inside string values' {
        $payload = [pscustomobject]@{ Server = "\\$env:COMPUTERNAME\share" }
        $out = Invoke-FixtureRedaction -InputObject $payload
        $out.Server | Should -Match '__HOSTNAME__'
    }

    It 'replaces other drive letters but preserves the subject drive' {
        $payload = [pscustomobject]@{
            Primary   = 'C:\work'
            Secondary = 'E:\backup'
        }
        $out = Invoke-FixtureRedaction -InputObject $payload -PreserveDriveLetter ([char]'C')
        $out.Primary | Should -BeExactly 'C:\work'
        $out.Secondary | Should -BeExactly '__DRIVE__:\backup'
    }

    It 'replaces MAC addresses' {
        $payload = [pscustomobject]@{ Mac = 'AA:BB:CC:DD:EE:FF' }
        $out = Invoke-FixtureRedaction -InputObject $payload
        $out.Mac | Should -BeExactly '00-00-00-00-00-00'
    }

    It 'recursively redacts nested arrays and hashtables' {
        $payload = [pscustomobject]@{
            Disks = @(
                [pscustomobject]@{ Path = "D:\Users\$env:USERNAME\cache" },
                [pscustomobject]@{ Path = 'E:\other' }
            )
        }
        $out = Invoke-FixtureRedaction -InputObject $payload -PreserveDriveLetter ([char]'D')
        $out.Disks[0].Path | Should -Match '__USERNAME__'
        $out.Disks[0].Path | Should -Match '^D:'
        $out.Disks[1].Path | Should -Match '^__DRIVE__:'
    }

    It 'redacts an object at every place that refers to it' {
        $shared = [pscustomobject]@{ Path = 'E:\other'; Owner = $null }
        $shared.Owner = $shared
        $list = @($shared, 'F:\spare')
        $cyclic = [System.Collections.ArrayList]::new()
        [void]$cyclic.Add('G:\loop')
        [void]$cyclic.Add($cyclic)
        $payload = [pscustomobject]@{
            First  = $shared
            Second = $shared
            Items  = $list
            Again  = $list
            Cyclic = $cyclic
        }
        $out = Invoke-FixtureRedaction -InputObject $payload
        $out.First.Path, $out.Second.Path, $out.First.Owner.Path | Should -Be (@('__DRIVE__:\other') * 3)
        $out.First.Owner | Should -BeOfType [pscustomobject]
        [object]::ReferenceEquals($out.First, $out.First.Owner) | Should -BeTrue
        $out.Items[0].Path, $out.Again[0].Path | Should -Be (@('__DRIVE__:\other') * 2)
        $out.Items[1], $out.Again[1] | Should -Be (@('__DRIVE__:\spare') * 2)
        $out.Cyclic[0] | Should -BeExactly '__DRIVE__:\loop'
        [object]::ReferenceEquals($out.Cyclic, $out.Cyclic[1]) | Should -BeTrue
    }

    It 'preserves null values and non-string primitives' {
        $payload = [pscustomobject]@{
            Count = 42
            Nothing = $null
            Flag = $true
        }
        $out = Invoke-FixtureRedaction -InputObject $payload
        $out.Count | Should -Be 42
        $out.Nothing | Should -BeNullOrEmpty
        $out.Flag | Should -BeTrue
    }
}
