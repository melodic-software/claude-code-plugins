#Requires -Version 7.4
<#
.SYNOPSIS
Check: winget app updates vs CISA KEV. Emits a CheckResult JSON on stdout.

See reference/windows/check-catalog.md#6-winget-app-updates for rubric.

.PARAMETER LogPath
Run log the KEV cache fetch appends its egress line to. The orchestrator passes
its per-run log here so the CISA fetch lands in the same egress audit trail that
populates urls_called; omitted, the fetch still runs but goes unlogged.

.PARAMETER LockFile
Package-lock outcome files whose locked packages count as held, not behind.
Defaults to the user and machine package-sync outcome files; missing ones are
skipped.
#>
[CmdletBinding()]
param(
    [switch]$Human,
    [string]$LogPath,
    [string[]]$LockFile
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\Write-HealthResult.ps1')
. (Join-Path $PSScriptRoot '..\lib\Get-CisaKevCache.ps1')
. (Join-Path $PSScriptRoot '..\lib\Get-WingetPackageUpdate.ps1')
. (Join-Path $PSScriptRoot '..\lib\Get-WingetLockedPackage.ps1')
. (Join-Path $PSScriptRoot '..\lib\Resolve-SkillRoot.ps1')

$id = 'winget-upgrades'
$category = 'updates'
$commands = @(
    'Get-WinGetPackage | Where-Object IsUpdateAvailable  # requires Microsoft.WinGet.Client v1.12+'
    'winget upgrade --include-unknown --accept-source-agreements  # fallback'
    'winget pin list'
)
if ($null -eq $LockFile) {
    $LockFile = @(
        if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'package-sync\user-packages.json' }
        if ($env:ProgramData) { Join-Path $env:ProgramData 'provisioning\task-output\machine-packages.json' }
    )
}

$checkBody = {
    param([string]$LogPath, [string[]]$LockFile)

    $wrapperResult = Get-WingetPackageUpdate

    if ($wrapperResult -isnot [System.Collections.IDictionary]) {
        $actualType = if ($null -eq $wrapperResult) { '$null' } else { $wrapperResult.GetType().FullName }
        throw "Get-WingetPackageUpdate returned $actualType; expected hashtable."
    }
    $upgrades = $wrapperResult['upgrades']
    $wrapperError = $wrapperResult['error']

    if ($null -eq $upgrades) {
        $msg = $wrapperError ? "winget unavailable: $wrapperError" : 'winget unavailable (no error detail).'
        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity 'UNKNOWN' -Summary $msg `
            -Commands $commands `
            -RanSuccessfully $false `
            -ErrorMessage $wrapperError
    } else {
        $upgrades = @($upgrades)

        $behind = [System.Collections.Generic.List[object]]::new()
        $held = [System.Collections.Generic.List[pscustomobject]]::new()
        $lockErrors = [System.Collections.Generic.List[string]]::new()
        $locked = @{}
        try {
            $lockState = Get-WingetLockedPackage -LockFile $LockFile
            $locked = $lockState['locked']
            foreach ($e in @($lockState['errors'])) { $lockErrors.Add($e) }
        } catch {
            $lockErrors.Add("pin and lock lookup failed: $($_.Exception.Message)")
        }
        foreach ($u in $upgrades) {
            $basis = $null
            try {
                $basis = Get-WingetLockBasis -Upgrade $u -Locked $locked
            } catch {
                $lockErrors.Add("$($u.id): $($_.Exception.Message)")
            }
            if (-not $basis) { $behind.Add($u); continue }
            $held.Add([pscustomobject]@{
                    name              = $u.name
                    id                = $u.id
                    current_version   = $u.current_version
                    available_version = $u.available_version
                    source            = $u.source
                    held_by           = $basis
                })
        }
        $truncatedIds = @($upgrades | ForEach-Object { "$($_.id)" } | Where-Object { $_.EndsWith([char]0x2026) })
        $ignoreCase = [System.StringComparison]::OrdinalIgnoreCase
        $maybeHeldIds = @($truncatedIds | Where-Object {
                $prefix = $_.TrimEnd([char]0x2026)
                @($locked.Keys | Where-Object { $_.StartsWith($prefix, $ignoreCase) }).Count -gt 0
            })
        $heldSuffix = $held.Count -gt 0 ? " $($held.Count) held by a winget pin or version lock, not counted." : ''

        $nonConformingCount = @($upgrades | Where-Object { $_.id -notmatch '\.' }).Count

        $kevMatches = [System.Collections.Generic.List[pscustomobject]]::new()
        $kevGap = 'KEV correlation did not run.'
        $kevState = 'unknown'
        $kevAgeDays = $null
        $kevFetchError = $null
        try {
            $cacheRoot = Join-Path $env:LOCALAPPDATA 'machine-health\cache'
            if (-not (Test-Path -LiteralPath $cacheRoot)) {
                New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null
            }
            $kevPath = Join-Path $cacheRoot 'cisa-kev.json'

            if (-not (Test-Path -LiteralPath $kevPath)) {
                $seedPath = Join-Path (Resolve-SkillRoot) 'catalog\cisa-kev.json'
                if (Test-Path -LiteralPath $seedPath) {
                    Copy-Item -LiteralPath $seedPath -Destination $kevPath -Force
                }
            }

            $kev = Get-CisaKevCache -CachePath $kevPath -LogPath $LogPath -MaxAgeDays 7
            $kevCount = 0
            if ($null -ne $kev) {
                $kevProps = $kev.PSObject.Properties
                if ($kevProps['_cache_state'] -and $kevProps['_cache_state'].Value) {
                    $kevState = $kevProps['_cache_state'].Value
                }
                if ($kevProps['_cache_age_days']) { $kevAgeDays = $kevProps['_cache_age_days'].Value }
                if ($kevProps['_fetch_error']) { $kevFetchError = $kevProps['_fetch_error'].Value }
                if ($kevProps['vulnerabilities']) {
                    $kevCount = @($kev.vulnerabilities | Where-Object { $null -ne $_ }).Count
                }
            }
            if ($kevCount -gt 0) {
                $kevGap = $null
                $kevIndex = @{}
                foreach ($vuln in $kev.vulnerabilities) {
                    if ([string]::IsNullOrWhiteSpace($vuln.vendorProject) -or
                        [string]::IsNullOrWhiteSpace($vuln.product)) {
                        continue
                    }
                    $key = "$($vuln.vendorProject).$($vuln.product)".ToLowerInvariant()
                    if (-not $kevIndex.ContainsKey($key)) {
                        $kevIndex[$key] = [System.Collections.Generic.List[object]]::new()
                    }
                    [void]$kevIndex[$key].Add($vuln)
                }

                foreach ($u in $upgrades) {
                    $upgradeId = "$($u.id)"
                    if ([string]::IsNullOrWhiteSpace($upgradeId)) { continue }
                    $segments = $upgradeId.ToLowerInvariant().Split('.')
                    for ($i = $segments.Length; $i -ge 2; $i--) {
                        $candidate = $segments[0..($i - 1)] -join '.'
                        if (-not $kevIndex.ContainsKey($candidate)) { continue }
                        $upgradeString = "$($u.name) $($u.current_version) -> $($u.available_version)"
                        foreach ($vuln in $kevIndex[$candidate]) {
                            $kevMatches.Add([pscustomobject]@{
                                    upgrade_id  = $u.id
                                    upgrade     = $upgradeString
                                    cve_id      = $vuln.cveID
                                    vendor      = $vuln.vendorProject
                                    product     = $vuln.product
                                    match_basis = 'name-only'
                                })
                        }
                    }
                }
            } else {
                $kevGap = switch ($kevState) {
                    'unavailable' { "CISA KEV feed fetch failed and no cached list exists: $kevFetchError" }
                    'empty' { 'CISA KEV feed returned no entries.' }
                    default { 'CISA KEV list is empty or unparsable.' }
                }
            }
        } catch {
            $kevGap = "KEV lookup failed: $($_.Exception.Message)"
        }

        $kevUpgradeCount = @($kevMatches | ForEach-Object { "$($_.upgrade_id)".ToLowerInvariant() } |
                Select-Object -Unique).Count

        $kevUnverified = $null -ne $kevGap -and $upgrades.Count -gt 0
        $ranSuccessfully = -not $kevUnverified
        $errorMessage = $null

        $severity = 'OK'
        $summary = 'No winget upgrades available.'
        if ($kevUnverified) {
            $severity = 'UNKNOWN'
            $summary = ("$($behind.Count) apps behind on winget upgrades; " +
                "CISA KEV correlation could not run, so KEV exposure is unknown.$heldSuffix")
            $errorMessage = $kevGap
        } elseif ($kevMatches.Count -gt 0) {
            $severity = 'WARN'
            $cveIds = @($kevMatches | ForEach-Object { "$($_.cve_id)" } | Select-Object -Unique)
            $cveList = ($cveIds | Select-Object -First 5) -join ', '
            if ($cveIds.Count -gt 5) { $cveList += ", +$($cveIds.Count - 5) more" }
            $entryWord = $kevMatches.Count -eq 1 ? 'entry' : 'entries'
            $summary = ("$kevUpgradeCount upgrade(s) name-match CISA KEV " +
                "($($kevMatches.Count) matched CVE $entryWord`: $cveList); installed versions not compared.")
        } elseif ($upgrades.Count -gt 0) {
            $severity = $behind.Count -gt 10 ? 'WARN' : 'INFO'
            $summary = 'No unheld winget upgrades.'
            if ($behind.Count -gt 0) { $summary = "$($behind.Count) apps behind on winget upgrades." }
            $summary += $heldSuffix
        }

        $notes = [System.Collections.Generic.List[string]]::new()
        if ($null -ne $kevGap -and -not $kevUnverified) {
            $notes.Add("KEV correlation skipped (no upgrades to correlate): $kevGap")
        } elseif ($kevState -eq 'stale') {
            $ageText = $null -ne $kevAgeDays ? "$kevAgeDays-day-old" : 'previously'
            $notes.Add("CISA KEV refresh failed ($kevFetchError); correlated against the " +
                "$ageText cached list, so KEV entries added since then are not checked.")
            $suffix = ' KEV list stale: refresh failed.'
            if (($summary.Length + $suffix.Length) -le 240) { $summary += $suffix }
        }
        if ($nonConformingCount -gt 0) {
            $notes.Add("KEV correlation: $nonConformingCount non-conforming Id(s) " +
                'skipped (no vendor.product structure).')
        }
        if ($lockErrors.Count -gt 0) {
            $notes.Add('Pin or lock data not read, so those packages count as behind and upgrades_count ' +
                "is left out of the trend: $($lockErrors -join '; ')")
        }

        if ($truncatedIds.Count -gt 0) {
            $notes.Add('Upgrade ids truncated by winget, so a CISA KEV entry, pin or lock for the full id ' +
                "is not matched: $($truncatedIds -join ', ').")
        }
        if ($maybeHeldIds.Count -gt 0) {
            $notes.Add("A pin or lock may hold $($maybeHeldIds -join ', '), so upgrades_count is left out " +
                'of the trend.')
        }

        $detail = @{
            upgrades_count          = ($lockErrors.Count + $maybeHeldIds.Count) -gt 0 ? $null : $behind.Count
            held_count              = $held.Count
            kev_match_count         = $kevMatches.Count
            kev_upgrade_count       = $kevUpgradeCount
            upgrades                = $behind.ToArray()
            held_upgrades           = $held.ToArray()
            kev_matches             = $kevMatches
            non_conforming_id_count = $nonConformingCount
            kev_cache_state         = $kevState
            kev_cache_age_days      = $kevAgeDays
        }

        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity $severity -Summary $summary -Detail $detail -Commands $commands `
            -NeedsAdmin $false -RanSuccessfully $ranSuccessfully `
            -Notes ($notes -join ' ') -ErrorMessage $errorMessage
    }
}
. (Join-Path $PSScriptRoot '..\lib\Invoke-HealthCheckEnvelope.ps1') -Id $id -Category $category `
    -Commands $commands -FailureSummary 'winget upgrade check failed.' -Human:$Human `
    -CheckBody $checkBody -BodyArgument @{ LogPath = $LogPath; LockFile = $LockFile }
