#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'ConvertTo-DetailMarkdown.ps1')

function ConvertTo-AppendixMarkdown {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $CheckResults
    )

    if ($CheckResults.Count -eq 0) {
        return '_No data in this run._'
    }

    $sections = [System.Collections.Generic.List[string]]::new()

    foreach ($r in ($CheckResults | Sort-Object id)) {
        if (-not $r.detail) { continue }

        $section = switch ($r.id) {
            'winget-upgrades' { Get-WingetUpgradeAppendix -Detail $r.detail }
            'drivers' { Get-DriverAppendix -Detail $r.detail }
            'services' { Get-ServicesAppendix -Detail $r.detail }
            'event-log-errors' { Get-EventLogAppendix -Detail $r.detail }
            'windows-update' { Get-HotfixAppendix -Detail $r.detail }
            default { Get-ItemsAppendix -CheckId $r.id -Detail $r.detail }
        }
        if ($section) { $sections.Add($section) }
    }

    if ($sections.Count -eq 0) {
        return '_No inventories to surface this run._'
    }
    return ($sections -join "`n`n")
}

function Get-AppendixInventory {
    param(
        [Parameter(Mandatory)] $Detail,
        [Parameter(Mandatory)] [string] $Key
    )
    if ($Detail.PSObject.Properties[$Key]) { return @($Detail.$Key) }
    return @()
}

function Format-AppendixDetail {
    param(
        [Parameter(Mandatory)] [string] $Summary,
        [Parameter(Mandatory)] [string[]] $Column,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [string[]] $Row
    )
    $divider = '|' + ('---|' * $Column.Count)
    return @"
<details>
<summary>$Summary</summary>

| $($Column -join ' | ') |
$divider
$($Row -join "`n")

</details>
"@
}

function Get-WingetUpgradeAppendix {
    param([Parameter(Mandatory)] $Detail)
    $sections = [System.Collections.Generic.List[string]]::new()

    $kev = @(Get-AppendixInventory -Detail $Detail -Key 'kev_matches')
    if ($kev.Count -gt 0) {
        $rows = foreach ($k in $kev) {
            $basis = $k.PSObject.Properties['match_basis'] ? $k.match_basis : ''
            ("| $(Format-MarkdownCell $k.upgrade) | ``$(Format-MarkdownCell $k.upgrade_id)`` | " +
            "$(Format-MarkdownCell $k.cve_id) | $(Format-MarkdownCell "$($k.vendor) / $($k.product)") | " +
            "$(Format-MarkdownCell $basis) |")
        }
        $sections.Add((Format-AppendixDetail -Summary "CISA KEV matches ($($kev.Count))" `
                    -Column @('Upgrade', 'Id', 'CVE', 'Vendor / Product', 'Basis') -Row @($rows)))
    }

    $items = @(Get-AppendixInventory -Detail $Detail -Key 'upgrades')
    if ($items.Count -gt 0) {
        $rows = foreach ($u in $items) {
            ("| $(Format-MarkdownCell $u.name) | ``$(Format-MarkdownCell $u.id)`` | " +
            "$(Format-MarkdownCell $u.current_version) | $(Format-MarkdownCell $u.available_version) |")
        }
        $sections.Add((Format-AppendixDetail -Summary "winget upgrades ($($items.Count))" `
                    -Column @('Name', 'Id', 'Installed', 'Available') -Row @($rows)))
    }

    $held = @(Get-AppendixInventory -Detail $Detail -Key 'held_upgrades')
    if ($held.Count -gt 0) {
        $rows = foreach ($u in $held) {
            ("| $(Format-MarkdownCell $u.name) | ``$(Format-MarkdownCell $u.id)`` | " +
            "$(Format-MarkdownCell $u.current_version) | " +
            "$(Format-MarkdownCell $u.available_version) | $(Format-MarkdownCell $u.held_by) |")
        }
        $sections.Add((Format-AppendixDetail -Summary "winget upgrades held by a pin or lock ($($held.Count))" `
                    -Column @('Name', 'Id', 'Installed', 'Available', 'Held by') -Row @($rows)))
    }

    return ($sections -join "`n`n")
}

function Get-DriverAppendix {
    param([Parameter(Mandatory)] $Detail)
    $sections = [System.Collections.Generic.List[string]]::new()

    $events = @(Get-AppendixInventory -Detail $Detail -Key 'code_integrity_events')
    if ($events.Count -gt 0) {
        $rows = foreach ($e in $events) {
            ("| $(Format-MarkdownCell $e.time_created) | $(Format-MarkdownCell $e.provider_name) | " +
            "$(Format-MarkdownCell $e.id) | $(Format-MarkdownCell $e.message -MaxLength 300) |")
        }
        $total = $Detail.PSObject.Properties['code_integrity_event_count'] ?
        $Detail.code_integrity_event_count : $events.Count
        $sections.Add((Format-AppendixDetail -Summary "CodeIntegrity events ($($events.Count) of $total)" `
                    -Column @('Time', 'Provider', 'Id', 'Message') -Row @($rows)))
    }

    $items = @(Get-AppendixInventory -Detail $Detail -Key 'oldest_drivers')
    if ($items.Count -gt 0) {
        $rows = foreach ($d in $items) {
            $date = $d.driver_date ? ((Format-MarkdownCell $d.driver_date) -split 'T')[0] : 'n/a'
            ("| $(Format-MarkdownCell $d.device_name) | $(Format-MarkdownCell $d.manufacturer) | " +
            "$(Format-MarkdownCell $d.driver_version) | $(Format-MarkdownCell $date) |")
        }
        $totalCount = $Detail.PSObject.Properties['total_drivers'] ? $Detail.total_drivers : $items.Count
        $sections.Add((Format-AppendixDetail -Summary "oldest drivers ($($items.Count) of $totalCount)" `
                    -Column @('Device', 'Manufacturer', 'Version', 'Date') -Row @($rows)))
    }

    return ($sections -join "`n`n")
}

function Get-ServicesAppendix {
    param([Parameter(Mandatory)] $Detail)
    $stopped = @(Get-AppendixInventory -Detail $Detail -Key 'stopped_auto_services')
    if ($stopped.Count -eq 0) { return $null }

    $rows = foreach ($s in $stopped) {
        $delayed = $s.delayed_auto_start ? 'delayed' : 'auto'
        "| ``$(Format-MarkdownCell $s.name)`` | $(Format-MarkdownCell $s.display_name) | $delayed |"
    }
    return Format-AppendixDetail -Summary "stopped automatic services ($($stopped.Count))" `
        -Column @('Name', 'Display', 'StartType') -Row @($rows)
}

function Get-EventLogAppendix {
    param([Parameter(Mandatory)] $Detail)
    $items = @(Get-AppendixInventory -Detail $Detail -Key 'top_sources')
    if ($items.Count -eq 0) { return $null }

    $stamp = { param($t) $t ? (((Format-MarkdownCell $t) -split '\.')[0] -replace 'T', ' ') : '' }
    $rows = foreach ($e in $items) {
        ("| ``$(Format-MarkdownCell $e.provider_and_id)`` | $($e.count) | $(& $stamp $e.first_seen) | " +
        "$(& $stamp $e.last_seen) |")
    }

    return Format-AppendixDetail -Summary "event-log top sources ($($items.Count))" `
        -Column @('Provider/Id', 'Count', 'First seen', 'Last seen') -Row @($rows)
}

function Get-HotfixAppendix {
    param([Parameter(Mandatory)] $Detail)
    $items = @(Get-AppendixInventory -Detail $Detail -Key 'recent_hotfixes')
    if ($items.Count -eq 0) { return $null }

    $rows = foreach ($h in $items) {
        $date = $h.installed_on ? ((Format-MarkdownCell $h.installed_on) -split 'T')[0] : ''
        "| $(Format-MarkdownCell $h.hotfix_id) | $(Format-MarkdownCell $h.description) | $(Format-MarkdownCell $date) |"
    }

    return Format-AppendixDetail -Summary "recent hotfixes ($($items.Count))" `
        -Column @('KB', 'Description', 'Installed') -Row @($rows)
}

function Get-ItemsAppendix {
    param(
        [Parameter(Mandatory)] [string] $CheckId,
        [Parameter(Mandatory)] $Detail
    )
    $items = @(Get-AppendixInventory -Detail $Detail -Key 'items')
    if ($items.Count -eq 0) { return $null }

    $rows = foreach ($i in $items) {
        $key = $i.PSObject.Properties['key'] ? "$($i.key)" : ''
        $title = $key.StartsWith('exclusion:') ? '(exclusion value withheld)' : (Format-MarkdownCell $i.title)
        $muted = $i.PSObject.Properties['muted'] -and $i.muted ? 'yes' : 'no'
        "| $title | $(Format-MarkdownCell $i.severity) | $muted |"
    }
    return Format-AppendixDetail -Summary "$CheckId items ($($items.Count))" `
        -Column @('Item', 'Severity', 'Muted') -Row @($rows)
}
