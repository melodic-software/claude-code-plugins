#Requires -Version 7.4

function Read-SharedText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path
    )

    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $stream = [System.IO.File]::Open($fullPath, 'Open', 'Read', [System.IO.FileShare]'ReadWrite, Delete')
    try {
        return [System.IO.StreamReader]::new($stream).ReadToEnd()
    } finally {
        $stream.Dispose()
    }
}
