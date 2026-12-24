#Requires -Version 7.4

function Read-HistoryJsonl {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path,
        [int] $Tail = 8
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @()
    }

    try {
        $lines = Get-Content -LiteralPath $Path -Tail $Tail -ErrorAction Stop
    } catch {
        Write-Warning "Read-HistoryJsonl: unable to read '$Path' - $($_.Exception.Message)"
        return @()
    }

    $parsed = [System.Collections.Generic.List[object]]::new()
    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $parsed.Add(($line | ConvertFrom-Json -ErrorAction Stop))
        } catch {
            Write-Warning "Read-HistoryJsonl: skipping malformed line - $($_.Exception.Message)"
        }
    }
    return $parsed.ToArray()
}
