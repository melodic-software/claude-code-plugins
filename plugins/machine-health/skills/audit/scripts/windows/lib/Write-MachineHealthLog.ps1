#Requires -Version 7.4

function Write-MachineHealthLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)] [string] $Message,
        [string] $LogPath,
        [switch] $ToStderr
    )
    $line = "$((Get-Date).ToString('o')) $Message"
    if ($ToStderr) {
        [Console]::Error.WriteLine($line)
        return
    }
    if (-not $LogPath) { return }
    try {
        Add-Content -LiteralPath $LogPath -Value $line -Encoding utf8 -ErrorAction Stop
    } catch {
        Write-Verbose "Write-MachineHealthLog: append failed. $($_.Exception.Message)"
    }
}
