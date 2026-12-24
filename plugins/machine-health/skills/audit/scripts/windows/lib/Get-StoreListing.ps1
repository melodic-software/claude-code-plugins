#Requires -Version 7.4

<#
.SYNOPSIS
Ask an extension store's update service whether it lists each extension id.

.DESCRIPTION
Sends one update check for every id to a store's own update endpoint, the request a
browser makes, and reads each app's status: 'ok' is listed, 'error-unknownApplication'
is not, anything else or a failed request is unknown. Only the endpoints in
$script:StoreUpdateEndpoint are queried, never a URL an extension's manifest names,
through Invoke-AllowlistedWeb so the request is allowlisted and logged.

- Pointer: the request and response shape is the Omaha update protocol,
  https://github.com/google/omaha/blob/main/doc/ServerProtocolV3.md. Neither store
  documents its endpoint; the behavior was probed 2026-12-01 on both endpoints with a
  listed id ('ok') and an unlisted one ('error-unknownApplication'). The Edge endpoint
  answers HTTP 500 when an id carries no 'v=' version.
- Recheck trigger: a run reports every Edge store-claimed extension as unknown.
#>

. (Join-Path $PSScriptRoot 'Invoke-AllowlistedWeb.ps1')

$script:StoreUpdateEndpoint = @(
    'https://edge.microsoft.com/extensionwebstorebase/v1/crx'
    'https://clients2.google.com/service/update2/crx'
)
$script:StoreProbeBrowserVersion = '140.0'

function Get-StoreListing {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)] [string] $UpdateUrl,
        [Parameter(Mandatory = $true)] [string[]] $ExtId,
        [string] $LogPath,
        [int] $TimeoutSec = 15
    )

    $listing = @{}
    foreach ($id in $ExtId) { $listing[$id] = 'unknown' }
    $wellFormed = @($ExtId | Where-Object { $_ -cmatch '^[a-p]{32}$' } | Sort-Object -Unique)
    if ($UpdateUrl -cnotin $script:StoreUpdateEndpoint -or $wellFormed.Count -eq 0) { return $listing }

    $query = @(
        'response=updatecheck'
        'acceptformat=crx3'
        "prodversion=$script:StoreProbeBrowserVersion"
    ) + @($wellFormed | ForEach-Object { 'x=' + [uri]::EscapeDataString("id=$_&v=0.0.0.0&uc") })
    try {
        $response = Invoke-AllowlistedWeb -Uri ($UpdateUrl + '?' + ($query -join '&')) -LogPath $LogPath `
            -TimeoutSec $TimeoutSec
        [xml]$doc = $response.Content
    } catch {
        return $listing
    }
    foreach ($app in @($doc.SelectNodes('//*[local-name()="app"]'))) {
        $appId = $app.GetAttribute('appid')
        if (-not $listing.ContainsKey($appId)) { continue }
        $listing[$appId] = switch ($app.GetAttribute('status')) {
            'ok' { 'listed' }
            'error-unknownApplication' { 'unlisted' }
            default { 'unknown' }
        }
    }
    return $listing
}
