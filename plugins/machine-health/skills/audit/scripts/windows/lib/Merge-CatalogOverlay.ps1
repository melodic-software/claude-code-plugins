#Requires -Version 7.4

function Merge-CatalogOverlay {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $BaseChecks,
        [Parameter(Mandatory = $true)] [AllowNull()] $Overlay
    )

    $merged = [ordered]@{}
    foreach ($entry in $BaseChecks) {
        if ($null -eq $entry -or -not $entry.PSObject.Properties['id']) { continue }
        $merged[[string]$entry.id] = $entry.PSObject.Copy()
    }

    $overlayChecks = @()
    if ($null -ne $Overlay -and $Overlay.PSObject.Properties['checks']) {
        $overlayChecks = @($Overlay.checks)
    }

    $idLessOverlayEntries = [System.Collections.Generic.List[object]]::new()
    foreach ($patch in $overlayChecks) {
        if ($null -eq $patch) { continue }
        if (-not $patch.PSObject.Properties['id'] -or
            [string]::IsNullOrWhiteSpace([string]$patch.id)) {
            Write-Warning 'Merge-CatalogOverlay: overlay entry without id retained for validation reporting.'
            $idLessOverlayEntries.Add($patch)
            continue
        }
        $id = [string]$patch.id
        if ($merged.Contains($id)) {
            $target = $merged[$id]
            foreach ($p in $patch.PSObject.Properties) {
                if ($p.Name -eq 'id') { continue }
                if ($target.PSObject.Properties[$p.Name]) {
                    $target.($p.Name) = $p.Value
                } else {
                    $target | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value
                }
            }
        } else {
            $merged[$id] = $patch
        }
    }

    return @($merged.Values) + @($idLessOverlayEntries)
}
