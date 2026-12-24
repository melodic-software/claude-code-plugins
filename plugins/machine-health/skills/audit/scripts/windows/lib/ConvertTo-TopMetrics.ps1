#Requires -Version 7.4

function ConvertTo-TopMetric {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $CheckResults
    )

    $out = [ordered]@{}

    foreach ($r in $CheckResults) {
        if (-not $r -or -not $r.PSObject.Properties['detail']) { continue }
        if ($null -eq $r.detail) { continue }

        foreach ($p in (Get-DetailPair -Detail $r.detail)) {
            $value = $p.Value
            $isScalar = $value -is [bool] -or
            $value -is [string] -or
            $value -is [int] -or
            $value -is [long] -or
            $value -is [double] -or
            $value -is [float] -or
            $value -is [decimal] -or
            $value -is [byte] -or
            $value -is [short]

            if ($isScalar) { $out["$($r.id).$($p.Key)"] = $value }
        }
    }

    return $out
}

function Get-DetailPair {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)] $Detail
    )

    $pairs = [System.Collections.Generic.List[pscustomobject]]::new()

    if ($Detail -is [System.Collections.IDictionary]) {
        foreach ($key in $Detail.Keys) {
            $pairs.Add([pscustomobject]@{ Key = "$key"; Value = $Detail[$key] })
        }
    } else {
        foreach ($prop in $Detail.PSObject.Properties) {
            $pairs.Add([pscustomobject]@{ Key = $prop.Name; Value = $prop.Value })
        }
    }

    return $pairs.ToArray()
}
