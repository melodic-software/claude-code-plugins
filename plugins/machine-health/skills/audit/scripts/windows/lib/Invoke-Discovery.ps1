#Requires -Version 7.4

function Invoke-Discovery {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Catalog,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $ProbeResults,
        [int] $MaxProposals = 3
    )

    $existingIds = @{}
    foreach ($entry in $Catalog) {
        if ($entry.PSObject.Properties['id']) {
            $existingIds[$entry.id] = $true
        }
    }

    $proposals = [System.Collections.Generic.List[pscustomobject]]::new()

    foreach ($probe in $ProbeResults) {
        if ($proposals.Count -ge $MaxProposals) { break }
        if (-not $probe.PSObject.Properties['detected'] -or -not $probe.detected) { continue }
        if (-not $probe.PSObject.Properties['suggested_check_id']) { continue }
        if ($existingIds.ContainsKey($probe.suggested_check_id)) { continue }

        $proposals.Add([pscustomobject]@{
                dimension          = $probe.dimension
                detected           = $true
                suggested_check_id = $probe.suggested_check_id
                rationale          = $probe.rationale
                straightforward    = [bool]$probe.straightforward
            })
    }

    return $proposals.ToArray()
}

function Get-DiscoveryMarkdown {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Proposals
    )

    if ($Proposals.Count -eq 0) {
        return '_No new checks proposed this run._'
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $Proposals) {
        $class = if ($p.straightforward) { 'straightforward' } else { 'needs approval' }
        $lines.Add(
            "- **$($p.dimension)** ($class) - proposed check id: " +
            "``$($p.suggested_check_id)``. $($p.rationale)")
    }
    return ($lines -join "`n")
}
