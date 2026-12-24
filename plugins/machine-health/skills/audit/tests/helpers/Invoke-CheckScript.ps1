#Requires -Version 7.4

function Join-CheckOutput {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Position = 0)] $RawOutput)
    return ($RawOutput | Where-Object { $_ }) -join "`n"
}

function ConvertFrom-CheckOutput {
    [CmdletBinding()]
    [OutputType([pscustomobject], [object[]])]
    param([Parameter(Position = 0)] $RawOutput)
    $json = Join-CheckOutput $RawOutput
    if (-not $json) { return @() }
    return $json | ConvertFrom-Json
}

function Invoke-CheckScriptAsObject {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)] [string] $Path)
    return ConvertFrom-CheckOutput (& $Path)
}
