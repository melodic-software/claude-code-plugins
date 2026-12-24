#Requires -Version 7.4

function Get-RanCheckId {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowEmptyCollection()] [object[]] $CheckResults = @(),
        [AllowEmptyCollection()] [string[]] $DispatchedIds = @(),
        [AllowEmptyCollection()] [string[]] $ImportedIds = @()
    )

    $ran = [System.Collections.Generic.List[string]]::new()
    foreach ($r in $CheckResults) {
        $id = [string]$r.id
        if ($r.ran_successfully -and ($id -cin $DispatchedIds -or $id -cin $ImportedIds) -and -not $ran.Contains($id)) {
            $ran.Add($id)
        }
    }
    return [string[]]$ran.ToArray()
}
