#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Invoke-AllowlistedWeb.ps1')

$script:CisaKevUrl = 'https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json'

function Get-CisaKevCache {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $CachePath,
        [string] $LogPath,
        [int] $MaxAgeDays = 7,
        [switch] $ForceRefresh
    )

    $needsRefresh = $ForceRefresh.IsPresent

    $cached = $null
    if (Test-Path -LiteralPath $CachePath) {
        try {
            $raw = Get-Content -LiteralPath $CachePath -Raw -ErrorAction Stop
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $cached = $raw | ConvertFrom-Json -ErrorAction Stop
            } else {
                $needsRefresh = $true
            }
        } catch {
            Write-Warning "Get-CisaKevCache: cache parse failed, will refresh. $($_.Exception.Message)"
            $needsRefresh = $true
        }
    } else {
        $needsRefresh = $true
    }

    if (-not $needsRefresh -and $null -ne $cached) {
        if (-not $cached.PSObject.Properties['vulnerabilities'] -or
            $null -eq $cached.vulnerabilities -or
            @($cached.vulnerabilities).Count -eq 0) {
            $needsRefresh = $true
        } else {
            $mtime = (Get-Item -LiteralPath $CachePath).LastWriteTime
            $ageDays = (New-TimeSpan -Start $mtime -End (Get-Date)).TotalDays
            if ($ageDays -gt $MaxAgeDays) { $needsRefresh = $true }
        }
    }

    $state = 'fresh'
    $fetchError = $null
    if ($needsRefresh) {
        $fetch = Invoke-KevFetch -CachePath $CachePath -LogPath $LogPath
        if ($null -eq $fetch.Error) {
            $cached = $fetch.Data
        } else {
            $fetchError = $fetch.Error
            $state = 'stale'
        }
    }

    if ($null -eq $cached -or -not $cached.PSObject.Properties['vulnerabilities'] -or
        $null -eq $cached.vulnerabilities) {
        $cached = [pscustomobject]@{ vulnerabilities = @() }
    }

    $ageDays = $null
    if (@($cached.vulnerabilities).Count -eq 0) {
        $state = $null -ne $fetchError ? 'unavailable' : 'empty'
    } elseif (Test-Path -LiteralPath $CachePath) {
        $mtime = (Get-Item -LiteralPath $CachePath).LastWriteTime
        $ageDays = [math]::Round((New-TimeSpan -Start $mtime -End (Get-Date)).TotalDays, 1)
    }

    $cached | Add-Member -NotePropertyName '_cache_state' -NotePropertyValue $state -Force
    $cached | Add-Member -NotePropertyName '_cache_age_days' -NotePropertyValue $ageDays -Force
    $cached | Add-Member -NotePropertyName '_fetch_error' -NotePropertyValue $fetchError -Force
    return $cached
}

function Invoke-KevFetch {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [string] $CachePath,
        [string] $LogPath
    )

    $tempPath = "$CachePath.download"
    $received = $false
    try {
        Invoke-AllowlistedWeb -Uri $script:CisaKevUrl -OutFile $tempPath -TimeoutSec 30 -LogPath $LogPath | Out-Null
        $received = $true
        $downloaded = Get-Content -LiteralPath $tempPath -Raw -ErrorAction Stop |
            ConvertFrom-Json -ErrorAction Stop

        if (-not $downloaded.PSObject.Properties['vulnerabilities']) {
            throw "Downloaded payload lacks 'vulnerabilities' array."
        }

        Move-Item -LiteralPath $tempPath -Destination $CachePath -Force
        return @{ Data = $downloaded; Error = $null }
    } catch {
        $message = $_.Exception.Message
        if ($received) { Write-EgressLogLine -LogPath $LogPath -Kind 'FAIL' -Uri $script:CisaKevUrl -Message $message }
        Write-Warning "Get-CisaKevCache: fetch failed; keeping prior cache. $message"
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
        if ([string]::IsNullOrWhiteSpace($message)) { $message = 'KEV fetch failed (no error detail).' }
        return @{ Data = $null; Error = $message }
    }
}
