#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -Remediation 'Clear-TempFiles'

    function Build-MockTempFile {
        param(
            [Parameter(Mandatory)] [string] $FullName,
            [Parameter(Mandatory)] [datetime] $LastWriteTime,
            [long] $Length = 1024,
            [switch] $IsReparsePoint
        )
        $attrs = if ($IsReparsePoint) {
            [System.IO.FileAttributes]::ReparsePoint
        } else {
            [System.IO.FileAttributes]::Normal
        }
        [pscustomobject]@{
            FullName      = $FullName
            LastWriteTime = $LastWriteTime
            Length        = $Length
            Attributes    = $attrs
        }
    }

    function Invoke-ClearTempFilesAsObject {
        return ConvertFrom-CheckOutput (& $script:ScriptPath -AgeDays 7)
    }
}

Describe 'Clear-TempFiles -- core delete loop' -Tag 'remediation' {
    BeforeAll {
        Mock Test-Path { $true }
        Mock Remove-Item {}
    }

    It 'deletes files older than the age cutoff' {
        $old = Build-MockTempFile -FullName 'C:\temp\old.log' `
            -LastWriteTime (Get-Date).AddDays(-30) -Length 5000
        Mock Get-ChildItem { @($old) }.GetNewClosure()

        $result = Invoke-ClearTempFilesAsObject
        Should -Invoke Remove-Item -Times 1 -ParameterFilter {
            $LiteralPath -eq 'C:\temp\old.log'
        }
        $result.bytes_freed | Should -BeGreaterThan 0
    }

    It 'preserves files newer than the age cutoff' {
        $new = Build-MockTempFile -FullName 'C:\temp\recent.log' `
            -LastWriteTime (Get-Date).AddDays(-1) -Length 5000
        Mock Get-ChildItem { @($new) }.GetNewClosure()

        $result = Invoke-ClearTempFilesAsObject
        Should -Invoke Remove-Item -Times 0 -ParameterFilter {
            $LiteralPath -eq 'C:\temp\recent.log'
        }
        $result.bytes_freed | Should -Be 0
    }
}

Describe 'Clear-TempFiles -- reparse-point safety' -Tag 'remediation' {
    BeforeAll {
        Mock Test-Path { $true }
        Mock Remove-Item {}
    }

    It 'skips files marked as reparse points (symlinks)' {
        $symlink = Build-MockTempFile -FullName 'C:\temp\evil-symlink.txt' `
            -LastWriteTime (Get-Date).AddDays(-30) -Length 1000 -IsReparsePoint
        $normal = Build-MockTempFile -FullName 'C:\temp\normal.log' `
            -LastWriteTime (Get-Date).AddDays(-30) -Length 2000
        Mock Get-ChildItem { @($symlink, $normal) }.GetNewClosure()

        $result = Invoke-ClearTempFilesAsObject
        Should -Invoke Remove-Item -Times 0 -ParameterFilter {
            $LiteralPath -eq 'C:\temp\evil-symlink.txt'
        }
        Should -Invoke Remove-Item -Times 1 -ParameterFilter {
            $LiteralPath -eq 'C:\temp\normal.log'
        }
        $result.after.skipped_reparse | Should -BeGreaterThan 0
        $result.after.deleted_count | Should -Be $result.after.skipped_reparse
        $result.bytes_freed | Should -Be ($result.after.deleted_count * 2000)
    }

    It 'does not descend a junction, so files behind it are never candidates' {
        $tempRoot = Join-Path $TestDrive 'temp'
        $outside = Join-Path $TestDrive 'outside'
        New-Item -ItemType Directory -Path $tempRoot, $outside | Out-Null
        foreach ($file in (Join-Path $tempRoot 'inside.log'), (Join-Path $outside 'target.log')) {
            Set-Content -LiteralPath $file -Value 'x'
            (Get-Item -LiteralPath $file).LastWriteTime = (Get-Date).AddDays(-30)
        }
        New-Item -ItemType Junction -Path (Join-Path $tempRoot 'link') -Target $outside | Out-Null
        Mock Test-Path { $false }
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -eq $env:TEMP }
        $savedTemp = $env:TEMP
        try {
            $env:TEMP = $tempRoot
            $result = Invoke-ClearTempFilesAsObject
        } finally {
            $env:TEMP = $savedTemp
        }

        Should -Invoke Remove-Item -Times 1 -Exactly
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -like '*inside.log' }
        $result.after.skipped_reparse | Should -Be 1
    }
}

Describe 'Clear-TempFiles -- failure handling' -Tag 'remediation' {
    BeforeAll {
        Mock Test-Path -ParameterFilter { $LiteralPath -like '*Temp*' } -MockWith { $true }
        Mock Test-Path -MockWith { $false }
    }

    It 'counts locked files separately from successful deletes' {
        $locked = Build-MockTempFile -FullName 'C:\temp\locked.dat' `
            -LastWriteTime (Get-Date).AddDays(-30) -Length 500
        $ok = Build-MockTempFile -FullName 'C:\temp\ok.log' `
            -LastWriteTime (Get-Date).AddDays(-30) -Length 1000
        Mock Get-ChildItem { @($locked, $ok) }.GetNewClosure()
        Mock Remove-Item {
            if ($LiteralPath -like '*locked.dat') { throw 'File is in use' }
        }

        $result = Invoke-ClearTempFilesAsObject
        $result.after.deleted_count | Should -BeGreaterThan 0
        $result.after.skipped_locked | Should -Be $result.after.deleted_count
    }
}
