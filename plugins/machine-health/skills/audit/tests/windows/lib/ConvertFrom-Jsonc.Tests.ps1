#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'ConvertFrom-Jsonc.ps1'
}

Describe 'ConvertTo-PlainJson' -Tag 'lib' {
    Context 'line comments' {
        It 'strips a trailing // comment' {
            $in = '{ "x": 1 } // trailing'
            $out = ConvertTo-PlainJson -Text $in
            $out.Trim() | Should -Be '{ "x": 1 }'
        }

        It 'strips a full-line // comment' {
            $in = @('// header', '{', '  "x": 1', '}') -join "`n"
            $out = ConvertTo-PlainJson -Text $in
            ($out | ConvertFrom-Json).x | Should -Be 1
        }

        It '<Case>' -ForEach @(
            @{
                Case     = 'preserves // inside a string literal (URL scheme)'
                In       = '{ "url": "https://example.com/path" }'
                Property = 'url'
                Expected = 'https://example.com/path'
            }
            @{
                Case     = 'preserves // inside a string and strips a trailing comment on the same line'
                In       = '{ "url": "https://example.com" } // docs link'
                Property = 'url'
                Expected = 'https://example.com'
            }
            @{
                Case     = 'preserves a // inside a string that ends near the line end'
                In       = '{ "pattern": "a//b" } // trailing'
                Property = 'pattern'
                Expected = 'a//b'
            }
        ) {
            (ConvertTo-PlainJson -Text $In | ConvertFrom-Json).$Property | Should -Be $Expected
        }
    }

    Context 'block comments' {
        It 'strips a multi-line block comment and preserves newlines for line numbers' {
            $in = @('{', '  /*', '    hello', '  */', '  "x": 1', '}') -join "`n"
            $out = ConvertTo-PlainJson -Text $in
            ($out | ConvertFrom-Json).x | Should -Be 1
            ($out -split "`n").Count | Should -BeGreaterOrEqual 5
        }

        It '<Case>' -ForEach @(
            @{
                Case     = 'strips a single-line /* */ comment'
                In       = '{ /* hello */ "x": 1 }'
                Property = 'x'
                Expected = 1
            }
            @{
                Case     = 'preserves /* inside a string literal'
                In       = '{ "pattern": "/* not a comment */" }'
                Property = 'pattern'
                Expected = '/* not a comment */'
            }
        ) {
            (ConvertTo-PlainJson -Text $In | ConvertFrom-Json).$Property | Should -Be $Expected
        }
    }

    Context 'escape sequences inside strings' {
        It '<Case>' -ForEach @(
            @{
                Case     = 'handles escaped quotes without ending the string early'
                In       = '{ "q": "he said \"hi\" // still in string" }'
                Property = 'q'
                Expected = 'he said "hi" // still in string'
            }
            @{
                Case     = 'handles backslash-backslash correctly (Windows paths)'
                In       = '{ "path": "C:\\Users\\<user>" }'
                Property = 'path'
                Expected = 'C:\Users\<user>'
            }
        ) {
            (ConvertTo-PlainJson -Text $In | ConvertFrom-Json).$Property | Should -Be $Expected
        }
    }

    Context 'boundary cases' {
        It 'returns empty string for empty input' {
            ConvertTo-PlainJson -Text '' | Should -Be ''
        }

        It 'preserves input that has no comments' {
            $in = '{ "x": 1, "y": [1, 2, 3] }'
            (ConvertTo-PlainJson -Text $in).Trim() | Should -Be $in
        }

        It 'tolerates an unterminated block comment gracefully (strips to EOF)' {
            $in = "{ `"x`": 1 /* forgotten close"
            $out = ConvertTo-PlainJson -Text $in
            $out | Should -Not -BeNull
        }

        It 'accepts pipeline input' {
            $out = '{ "x": 1 } // tail' | ConvertTo-PlainJson
            ($out | ConvertFrom-Json).x | Should -Be 1
        }
    }
}

Describe 'ConvertFrom-Jsonc' -Tag 'lib' {
    It 'parses a JSONC document with mixed comments' {
        $doc = @'
{
  // header comment
  "name": "test",
  /* block
     comment */
  "values": [1, 2, 3],
  "url": "https://example.com" // trailing
}
'@
        $parsed = $doc | ConvertFrom-Jsonc
        $parsed.name | Should -Be 'test'
        $parsed.values.Count | Should -Be 3
        $parsed.url | Should -Be 'https://example.com'
    }

    It 'returns $null for empty or whitespace-only input' {
        ConvertFrom-Jsonc -InputText '' | Should -BeNullOrEmpty
        ConvertFrom-Jsonc -InputText '   ' | Should -BeNullOrEmpty
        ConvertFrom-Jsonc -InputText "// only a comment`n" | Should -BeNullOrEmpty
    }

    It 'honors the -Depth parameter for nested structures' {
        $deep = '{ "a": { "b": { "c": { "d": { "e": "leaf" } } } } }'
        $parsed = ConvertFrom-Jsonc -InputText $deep -Depth 10
        $parsed.a.b.c.d.e | Should -Be 'leaf'
    }

    It 'throws on malformed JSON after comment stripping' {
        { ConvertFrom-Jsonc -InputText '{ "x": // broken' } | Should -Throw
    }
}
