#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'ConvertTo-TopMetrics.ps1')

function Format-MarkdownCell {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()] $Value,
        [int] $MaxLength = 120
    )
    if ($null -eq $Value) { return '' }
    $text = if ($Value -is [datetime]) { $Value.ToString('o') } else { "$Value" }
    $text = ($text -replace '\s*[\r\n]+\s*', ' ').Trim()
    if ($text.Length -gt $MaxLength) { $text = $text.Substring(0, $MaxLength - 3) + '...' }
    return $text.Replace('|', '\|')
}

function ConvertTo-DetailMarkdown {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()] $Detail,
        [int] $MaxRows = 10
    )

    if ($null -eq $Detail) { return $null }

    $scalarRows = [System.Collections.Generic.List[string]]::new()
    $collectionRows = [System.Collections.Generic.List[string]]::new()
    foreach ($p in (Get-DetailPair -Detail $Detail)) {
        $value = $p.Value
        if ($null -eq $value) { continue }
        $keyCell = '`' + $p.Key + '`'
        if ($value -is [string] -or $value -is [ValueType]) {
            $scalarRows.Add("| $keyCell | $(Format-MarkdownCell -Value $value) |")
            continue
        }
        if ($value -is [System.Collections.IDictionary] -or $value -is [System.Management.Automation.PSCustomObject]) {
            $names = if ($value -is [System.Collections.IDictionary]) {
                @($value.Keys)
            } else {
                @($value.PSObject.Properties | ForEach-Object Name)
            }
            $collectionRows.Add("| $keyCell | $(Format-MarkdownCell -Value ('{' + ($names -join ', ') + '}')) |")
            continue
        }
        $items = @($value)
        if ($items.Count -eq 0) { continue }
        $scalarItems = @($items | Where-Object { $_ -is [string] -or $_ -is [ValueType] })
        $preview = if ($scalarItems.Count -eq $items.Count) {
            $head = ($items | Select-Object -First 3) -join ', '
            $more = $items.Count -gt 3 ? ', ...' : ''
            ": $head$more"
        } else { '' }
        $noun = $items.Count -eq 1 ? 'item' : 'items'
        $collectionRows.Add("| $keyCell | $(Format-MarkdownCell -Value "$($items.Count) $noun$preview") |")
    }

    $rows = @($scalarRows) + @($collectionRows)
    if ($rows.Count -eq 0) { return $null }

    $shown = @($rows | Select-Object -First $MaxRows)
    $lines = @('| Detail | Value |', '|---|---|') + $shown
    if ($rows.Count -gt $shown.Count) {
        $lines += '', "_$($rows.Count - $shown.Count) more detail field(s) in latest.json._"
    }
    return ($lines -join "`n")
}
