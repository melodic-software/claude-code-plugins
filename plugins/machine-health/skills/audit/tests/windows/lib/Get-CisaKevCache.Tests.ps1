#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-CisaKevCache.ps1' -MockHelpers

    function ConvertTo-KevCacheJson {
        param([Parameter(Mandatory)] [string] $CveId)
        @{ vulnerabilities = @(@{ cveID = $CveId }) } | ConvertTo-Json
    }

    function Set-KevFetchMock {
        param([Parameter(Mandatory)] [string] $CveId)
        $script:KevFetchPayload = ConvertTo-KevCacheJson -CveId $CveId
        Mock Invoke-WebRequest {
            Set-Content -LiteralPath $OutFile -Value $script:KevFetchPayload -Encoding utf8
        } -ParameterFilter { $OutFile -like '*.download' }
    }
}

Describe 'Get-CisaKevCache' -Tag 'lib' {
    BeforeEach {
        $script:tmpDir = New-MachineHealthTempDir -Prefix 'machine-health-kev'
        $script:cachePath = Join-Path $script:tmpDir 'cisa-kev.json'
        $script:logPath = Join-Path $script:tmpDir 'run.log'
    }

    AfterEach {
        Remove-MachineHealthTempDir -Path $script:tmpDir
    }

    Context 'refresh decisions' {
        It 'fetches when the cache file is missing' {
            Set-KevFetchMock -CveId 'CVE-2024-0001'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath
            $result.vulnerabilities.Count | Should -Be 1
            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-0001'
            Should -Invoke Invoke-WebRequest -Times 1
        }

        It 'fetches when the cache file is empty or whitespace' {
            Set-Content -LiteralPath $script:cachePath -Value "   `r`n`t  " -Encoding utf8

            Set-KevFetchMock -CveId 'CVE-2024-EMPTY'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath
            $result.vulnerabilities.Count | Should -Be 1
            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-EMPTY'
            Should -Invoke Invoke-WebRequest -Times 1
        }

        It 'fetches when the cache is the checked-in seed stub (empty vulnerabilities)' {
            $stub = '{"_comment":"placeholder","vulnerabilities":[]}'
            Set-Content -LiteralPath $script:cachePath -Value $stub -Encoding utf8

            Set-KevFetchMock -CveId 'CVE-2024-0002'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath
            $result.vulnerabilities.Count | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 1
        }

        It 'fetches when the cache is older than MaxAgeDays' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-0003') -Encoding utf8
            (Get-Item -LiteralPath $script:cachePath).LastWriteTime = (Get-Date).AddDays(-10)

            Set-KevFetchMock -CveId 'CVE-2024-0099'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath -MaxAgeDays 7
            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-0099'
            Should -Invoke Invoke-WebRequest -Times 1
        }

        It 'skips fetch when cache is fresh with content' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-0004') -Encoding utf8

            Mock Invoke-WebRequest { }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath -MaxAgeDays 7
            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-0004'
            Should -Invoke Invoke-WebRequest -Times 0
        }

        It 'fetches when -ForceRefresh is passed regardless of cache state' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-0005') -Encoding utf8

            Set-KevFetchMock -CveId 'CVE-2024-9999'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath -ForceRefresh
            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-9999'
            Should -Invoke Invoke-WebRequest -Times 1
        }
    }

    Context 'fetch failure handling' {
        It 'returns the prior cache when fetch throws, without clobbering' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-PRIOR') -Encoding utf8
            (Get-Item -LiteralPath $script:cachePath).LastWriteTime = (Get-Date).AddDays(-10)

            Mock Invoke-WebRequest { throw 'network down' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -MaxAgeDays 7 -WarningAction SilentlyContinue

            $result.vulnerabilities[0].cveID | Should -Be 'CVE-2024-PRIOR'
            Get-Content -LiteralPath $script:cachePath -Raw | Should -Match 'CVE-2024-PRIOR'
        }

        It 'returns an empty vulnerabilities array when cache missing and fetch fails' {
            Mock Invoke-WebRequest { throw 'DNS lookup failed' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue

            $result | Should -Not -BeNullOrEmpty
            @($result.vulnerabilities).Count | Should -Be 0
        }

        It 'does not leave a temp download file behind on failure' {
            Mock Invoke-WebRequest {
                Set-Content -LiteralPath $OutFile -Value 'garbage' -Encoding utf8
            } -ParameterFilter { $OutFile -like '*.download' }

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue | Out-Null

            Test-Path -LiteralPath "$($script:cachePath).download" | Should -BeFalse
        }

        It 'does not overwrite a good cache when the download is unparsable' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-KEEP') -Encoding utf8

            Mock Invoke-WebRequest {
                Set-Content -LiteralPath $OutFile -Value '{broken json' -Encoding utf8
            } -ParameterFilter { $OutFile -like '*.download' }

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -ForceRefresh -WarningAction SilentlyContinue | Out-Null

            Get-Content -LiteralPath $script:cachePath -Raw | Should -Match 'CVE-2024-KEEP'
        }
    }

    Context 'cache state annotation (#6505)' {
        It 'marks a freshly fetched list fresh with no fetch error' {
            Set-KevFetchMock -CveId 'CVE-2024-0101'

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath
            $result._cache_state | Should -Be 'fresh'
            $result._fetch_error | Should -BeNullOrEmpty
            $result._cache_age_days | Should -BeLessThan 1
        }

        It 'marks an in-date cache fresh without fetching' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-0102') -Encoding utf8
            Mock Invoke-WebRequest { }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath -MaxAgeDays 7
            $result._cache_state | Should -Be 'fresh'
            Should -Invoke Invoke-WebRequest -Times 0
        }

        It 'marks a fallback to the prior cache stale, with its age and the fetch error' {
            Set-Content -LiteralPath $script:cachePath -Value (ConvertTo-KevCacheJson -CveId 'CVE-2024-0103') -Encoding utf8
            (Get-Item -LiteralPath $script:cachePath).LastWriteTime = (Get-Date).AddDays(-10)
            Mock Invoke-WebRequest { throw 'network down' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -MaxAgeDays 7 -WarningAction SilentlyContinue
            $result._cache_state | Should -Be 'stale'
            $result._fetch_error | Should -Match 'network down'
            $result._cache_age_days | Should -BeGreaterOrEqual 9.9
        }

        It 'marks a failed fetch with no usable prior cache unavailable' {
            Mock Invoke-WebRequest { throw 'DNS lookup failed' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue
            $result._cache_state | Should -Be 'unavailable'
            $result._fetch_error | Should -Match 'DNS lookup failed'
            $result._cache_age_days | Should -BeNullOrEmpty
        }

        It 'marks a failed fetch over the seed stub unavailable, not empty' {
            Set-Content -LiteralPath $script:cachePath -Value '{"_comment":"stub","vulnerabilities":[]}' -Encoding utf8
            Mock Invoke-WebRequest { throw 'host not known' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue
            $result._cache_state | Should -Be 'unavailable'
        }

        It 'marks a successful fetch of an empty feed empty' {
            Mock Invoke-WebRequest {
                Set-Content -LiteralPath $OutFile -Value '{"vulnerabilities":[]}' -Encoding utf8
            } -ParameterFilter { $OutFile -like '*.download' }

            $result = Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath
            $result._cache_state | Should -Be 'empty'
            $result._fetch_error | Should -BeNullOrEmpty
        }
    }

    Context 'egress logging' {
        It 'appends a GET line to the log when a refresh is attempted' {
            Set-KevFetchMock -CveId 'CVE-2024-0006'

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath | Out-Null

            $logContent = Get-Content -LiteralPath $script:logPath -Raw
            $logContent | Should -Match 'egress GET'
            $logContent | Should -Match 'cisa\.gov'
        }

        It 'appends a FAIL line when fetch throws' {
            Mock Invoke-WebRequest { throw 'TLS handshake failed' }

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue | Out-Null

            $logContent = Get-Content -LiteralPath $script:logPath -Raw
            $logContent | Should -Match 'egress FAIL'
            $logContent | Should -Match 'TLS handshake failed'
        }

        It 'writes a GET line Read-EgressLog can parse (single timestamp, canonical shape)' {
            Set-KevFetchMock -CveId 'CVE-2024-0007'

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath | Out-Null

            $get = @(Read-EgressLog -LogPath $script:logPath | Where-Object { $_.kind -eq 'GET' })
            $get.Count | Should -BeGreaterOrEqual 1
            $get[0].uri | Should -Match 'cisa\.gov'
            { [datetimeoffset]::Parse($get[0].timestamp) } | Should -Not -Throw
        }

        It 'writes a FAIL line Read-EgressLog can parse when the fetch throws' {
            Mock Invoke-WebRequest { throw 'TLS handshake failed' }

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue | Out-Null

            $fail = @(Read-EgressLog -LogPath $script:logPath | Where-Object { $_.kind -eq 'FAIL' })
            $fail.Count | Should -BeGreaterOrEqual 1
            $fail[0].uri | Should -Match 'cisa\.gov'
        }

        It 'logs exactly one GET and one FAIL line when <Case>' -ForEach @(
            @{ Case = 'the request fails'; Fetch = { throw 'network down' }; Message = 'network down' }
            @{
                Case    = 'the payload lacks the vulnerabilities array'
                Fetch   = { Set-Content -LiteralPath $OutFile -Value '{"other":1}' -Encoding utf8 }
                Message = "Downloaded payload lacks 'vulnerabilities' array."
            }
        ) {
            Mock Invoke-WebRequest $Fetch

            Get-CisaKevCache -CachePath $script:cachePath -LogPath $script:logPath `
                -WarningAction SilentlyContinue | Out-Null

            $entries = @(Read-EgressLog -LogPath $script:logPath)
            $entries.kind | Should -Be @('GET', 'FAIL')
            $entries[1].message | Should -Be $Message
        }
    }
}
