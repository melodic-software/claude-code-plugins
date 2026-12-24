#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'ConvertTo-AppendixMarkdown.ps1'
}

Describe 'ConvertTo-AppendixMarkdown' -Tag 'lib' {
    It 'returns placeholder when no checks' {
        ConvertTo-AppendixMarkdown -CheckResults @() | Should -Match 'No data'
    }

    It 'renders a winget upgrades details block' {
        $check = [pscustomobject]@{
            id     = 'winget-upgrades'
            detail = [pscustomobject]@{
                upgrades = @(
                    [pscustomobject]@{
                        name              = 'Git'
                        id                = 'Git.Git'
                        current_version   = '2.0'
                        available_version = '2.1'
                    }
                )
            }
        }
        $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
        $md | Should -Match 'winget upgrades \(1\)'
        $md | Should -Match '<details>'
        $md | Should -Match 'Git\.Git'
    }

    It 'renders held winget upgrades in their own block with what holds each' {
        $check = [pscustomobject]@{
            id     = 'winget-upgrades'
            detail = [pscustomobject]@{
                upgrades      = @()
                held_upgrades = @(
                    [pscustomobject]@{
                        name              = 'yq'
                        id                = 'MikeFarah.yq'
                        current_version   = '4.54.3'
                        available_version = '4.55.0'
                        held_by           = 'lock 4.54.3 in user-packages.json'
                    }
                )
            }
        }
        $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
        $md | Should -Match 'winget upgrades held by a pin or lock \(1\)'
        $md |
            Should -Match '\| yq \| `MikeFarah\.yq` \| 4\.54\.3 \| 4\.55\.0 \| lock 4\.54\.3 in user-packages\.json \|'
        $md | Should -Not -Match 'winget upgrades \(0\)'
    }

    It 'renders driver + event-log + hotfix blocks when present' {
        $checks = @(
            [pscustomobject]@{
                id     = 'drivers'
                detail = [pscustomobject]@{
                    total_drivers  = 300
                    oldest_drivers = @(
                        [pscustomobject]@{
                            device_name    = 'Mock'
                            manufacturer   = 'Intel'
                            driver_version = '1.0'
                            driver_date    = '2020-01-01T00:00:00'
                        }
                    )
                }
            }
            [pscustomobject]@{
                id     = 'event-log-errors'
                detail = [pscustomobject]@{
                    top_sources = @(
                        [pscustomobject]@{
                            provider_and_id = 'Microsoft/20'
                            count           = 9
                            first_seen      = '2026-04-22T01:00:00.000-04:00'
                            last_seen       = '2026-04-23T04:00:00.000-04:00'
                        }
                    )
                }
            }
            [pscustomobject]@{
                id     = 'windows-update'
                detail = [pscustomobject]@{
                    recent_hotfixes = @(
                        [pscustomobject]@{
                            hotfix_id    = 'KB12345'
                            description  = 'Security Update'
                            installed_on = '2026-04-10T00:00:00'
                        }
                    )
                }
            }
        )
        $md = ConvertTo-AppendixMarkdown -CheckResults $checks
        $md | Should -Match 'oldest drivers'
        $md | Should -Match 'event-log top sources'
        $md | Should -Match 'recent hotfixes'
        $md | Should -Match 'KB12345'
    }

    It 'trims dates read back from JSON and escapes pipes in every inventory' {
        $checks = @'
[
  {"id":"winget-upgrades","detail":{"upgrades":[
    {"name":"A|B","id":"A.B","current_version":"1","available_version":"2"}
  ]}},
  {"id":"drivers","detail":{"oldest_drivers":[
    {"device_name":"Dev|1","manufacturer":"M",
     "driver_version":"1.0","driver_date":"2020-01-01T00:00:00"}
  ]}},
  {"id":"services","detail":{"stopped_auto_services":[
    {"name":"svc","display_name":"Svc|X","delayed_auto_start":false}
  ]}},
  {"id":"event-log-errors","detail":{"top_sources":[
    {"provider_and_id":"P|Q/20","count":9,
     "first_seen":"2026-04-22T01:02:03.1230000","last_seen":"2026-04-23T04:05:06.0000000"}
  ]}},
  {"id":"windows-update","detail":{"recent_hotfixes":[
    {"hotfix_id":"KB1","description":"Fix|Y","installed_on":"2026-04-10T00:00:00"}
  ]}}
]
'@ | ConvertFrom-Json
        $rows = (ConvertTo-AppendixMarkdown -CheckResults $checks) -split "`n"
        $rows | Should -Contain '| A\|B | `A.B` | 1 | 2 |'
        $rows | Should -Contain '| Dev\|1 | M | 1.0 | 2020-01-01 |'
        $rows | Should -Contain '| `svc` | Svc\|X | auto |'
        $rows | Should -Contain '| `P\|Q/20` | 9 | 2026-04-22 01:02:03 | 2026-04-23 04:05:06 |'
        $rows | Should -Contain '| KB1 | Fix\|Y | 2026-04-10 |'
    }

    It 'returns placeholder when no checks have renderable inventories' {
        $check = [pscustomobject]@{
            id     = 'services'
            detail = [pscustomobject]@{
                stopped_auto_services = @()
            }
        }
        $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
        $md | Should -Match 'No inventories'
    }

    It 'renders the KEV matches that justify a winget-upgrades finding' {
        $check = [pscustomobject]@{
            id     = 'winget-upgrades'
            detail = [pscustomobject]@{
                upgrades    = @()
                kev_matches = @(
                    [pscustomobject]@{
                        upgrade_id  = 'Google.Chrome'
                        upgrade     = 'Google Chrome (Google.Chrome) 153.0 -> 154.0'
                        cve_id      = 'CVE-2020-16017'
                        vendor      = 'Google'
                        product     = 'Chrome'
                        match_basis = 'name-only'
                    }
                )
            }
        }
        $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
        $md | Should -Match 'CISA KEV matches \(1\)'
        $md | Should -Match '\| `Google\.Chrome` \| CVE-2020-16017 \| Google / Chrome \| name-only \|'
    }

    It 'renders the CodeIntegrity events that justify a drivers finding, pipes escaped' {
        $check = [pscustomobject]@{
            id     = 'drivers'
            detail = [pscustomobject]@{
                code_integrity_event_count = 12
                code_integrity_events      = @(
                    [pscustomobject]@{
                        provider_name = 'Microsoft-Windows-CodeIntegrity'
                        id            = 3004
                        time_created  = [datetime]'2026-09-20T10:00:00'
                        message       = "file x.sys | hash`r`nmissing"
                    }
                )
            }
        }
        $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
        $md | Should -Match 'CodeIntegrity events \(1 of 12\)'
        $md | Should -Match '\| 3004 \| file x\.sys \\\| hash missing \|'
        $md | Should -Not -Match 'oldest drivers'
    }

    Context 'generic arm over items[]' {
        It 'renders any other check''s items as title, severity and muted' {
            $check = [pscustomobject]@{
                id     = 'startup-items'
                detail = [pscustomobject]@{
                    items = @(
                        [pscustomobject]@{
                            key      = 'startup:7eef5f7d094fe8c0'
                            severity = 'INFO'
                            muted    = $false
                            title    = 'Updater | beta'
                        }
                        [pscustomobject]@{
                            key      = 'startup:dfe36cc7950bcbf3'
                            severity = 'WARN'
                            muted    = $true
                            title    = 'Helper'
                        }
                    )
                }
            }
            $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
            $md | Should -Match 'startup-items items \(2\)'
            $md | Should -Match '\| Updater \\\| beta \| INFO \| no \|'
            $md | Should -Match '\| Helper \| WARN \| yes \|'
        }

        It 'an exclusion item through the generic arm emits neither its title nor its value' {
            $check = [pscustomobject]@{
                id     = 'defender-exclusions'
                detail = [pscustomobject]@{
                    items = @(
                        [pscustomobject]@{
                            key = 'exclusion:3f9a0c1d2e4b5a67'; severity = 'INFO'; muted = $false
                            title = 'TITLE-MARKER-71'; value = 'VALUE-MARKER-42'
                        }
                    )
                }
            }
            $md = ConvertTo-AppendixMarkdown -CheckResults @($check)
            $md | Should -Match 'defender-exclusions items \(1\)'
            $md | Should -Not -Match 'TITLE-MARKER-71'
            $md | Should -Not -Match 'VALUE-MARKER-42'
        }

        It 'adds nothing for a check without items' {
            $check = [pscustomobject]@{ id = 'disk-space'; detail = [pscustomobject]@{ used_pct = 50 } }
            ConvertTo-AppendixMarkdown -CheckResults @($check) | Should -Match 'No inventories'
        }
    }
}
