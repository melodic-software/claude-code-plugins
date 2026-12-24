#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'ConvertFrom-FileTimeBinary.ps1'

    $script:FileTime = [long]134170743670000000
    $script:Expected = [datetime]::new(2026, 3, 4, 5, 6, 7, [DateTimeKind]::Utc)

    function Build-Value {
        param([int] $Length, [int] $Offset, [long] $FileTime)
        $bytes = [byte[]]::new($Length)
        [BitConverter]::GetBytes($FileTime).CopyTo($bytes, $Offset)
        return , $bytes
    }
}

Describe 'ConvertFrom-FileTimeBinary' -Tag 'lib' {
    It 'reads the UTC time at offset <Offset>' -ForEach @(
        @{ Offset = 0 }
        @{ Offset = 4 }
        @{ Offset = 60 }
    ) {
        $bytes = Build-Value -Length 72 -Offset $Offset -FileTime $script:FileTime
        $time = ConvertFrom-FileTimeBinary -Bytes $bytes -Offset $Offset
        $time | Should -Be $script:Expected
        $time.Kind | Should -Be ([DateTimeKind]::Utc)
    }

    It 'returns nothing when the value is too short to hold 8 bytes at the offset' {
        ConvertFrom-FileTimeBinary -Bytes ([byte[]]::new(11)) -Offset 4 | Should -BeNullOrEmpty
    }

    It 'returns nothing for a zero time' {
        ConvertFrom-FileTimeBinary -Bytes ([byte[]]::new(12)) -Offset 4 | Should -BeNullOrEmpty
    }

    It 'returns nothing, rather than throwing, for a time past the DateTime range' {
        $bytes = Build-Value -Length 8 -Offset 0 -FileTime ([long]::MaxValue)
        { ConvertFrom-FileTimeBinary -Bytes $bytes -Offset 0 } | Should -Not -Throw
        ConvertFrom-FileTimeBinary -Bytes $bytes -Offset 0 | Should -BeNullOrEmpty
    }
}
