#Requires -Version 7.4

$script:OsVersionKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'

function Get-EvidenceWindow {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $starts = [System.Collections.Generic.List[datetime]]::new()
    $state = 'ok'

    try {
        $seconds = (Get-ItemProperty -LiteralPath $script:OsVersionKey -Name 'InstallDate' `
                -ErrorAction Stop).InstallDate
        $starts.Add([DateTimeOffset]::FromUnixTimeSeconds([long]$seconds).UtcDateTime)
    } catch {
        Write-Verbose "Get-EvidenceWindow: OS install date unreadable. $($_.Exception.Message)"
        $state = 'error'
    }

    try {
        $starts.Add((Get-Item -LiteralPath $env:USERPROFILE -ErrorAction Stop).CreationTimeUtc)
    } catch {
        Write-Verbose "Get-EvidenceWindow: profile folder unreadable. $($_.Exception.Message)"
        $state = 'error'
    }

    $start = if ($starts.Count -gt 0) { ($starts | Measure-Object -Maximum).Maximum } else { $null }
    return [pscustomobject]@{ ReadState = $state; Start = $start }
}
