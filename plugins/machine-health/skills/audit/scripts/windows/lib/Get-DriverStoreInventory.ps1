#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Invoke-NativeCommand.ps1')

function Get-DriverStoreInventory {
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    $invoked = Invoke-NativeCommand -Name 'pnputil' -ArgumentList @('/enum-drivers')
    if ($invoked.status -ne 'Ok') {
        Write-Verbose ("Get-DriverStoreInventory: pnputil $($invoked.status) exit $($invoked.exit_code) " +
            "$($invoked.error)")
        return @()
    }

    try {
        $records = $invoked.output -split '(?m)^\s*$' | Where-Object { $_ -match '\S' }
        $result = [System.Collections.Generic.List[pscustomobject]]::new()
        foreach ($rec in $records) {
            $entry = [ordered]@{}
            foreach ($line in $rec -split "`r?`n") {
                if ($line -match '^\s*([^:]+?)\s*:\s*(.*)$') {
                    $entry[($Matches[1] -replace '\s+', '')] = $Matches[2].Trim()
                }
            }
            if ($entry.Contains('PublishedName')) {
                $result.Add([pscustomobject]$entry)
            }
        }
        return $result.ToArray()
    } catch {
        Write-Verbose "Get-DriverStoreInventory: pnputil output could not be parsed. $($_.Exception.Message)"
        return @()
    }
}
