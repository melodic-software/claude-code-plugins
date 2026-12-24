#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Get-InnerHResult.ps1')

function Enter-RunLock {
    [CmdletBinding()]
    [OutputType([System.IO.FileStream])]
    param(
        [Parameter(Mandatory = $true)] [string] $StateDir,
        [Parameter(Mandatory = $true)] [ValidatePattern('^[a-z][a-z0-9-]*$')] [string] $Name,
        [ValidateRange(0, 600)] [int] $TimeoutSeconds = 0
    )

    $lockPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(
        (Join-Path $StateDir "$Name.lock"))
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try {
            return [System.IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
        } catch {
            if ((Get-InnerHResult $_) -ne $script:SharingViolationHResult) { throw }
        }
        if ($watch.Elapsed.TotalSeconds -ge $TimeoutSeconds) { return $null }
        Start-Sleep -Milliseconds 100
    }
}
