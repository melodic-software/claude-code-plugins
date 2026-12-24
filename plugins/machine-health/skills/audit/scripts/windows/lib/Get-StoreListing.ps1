#Requires -Version 7.4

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
