#Requires -Version 7.4

function Get-RemediationId {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string] $RemediationsDir = (Join-Path $PSScriptRoot '..\remediations')
    )

    Get-ChildItem -LiteralPath $RemediationsDir -Filter '*.ps1' -File |
        Sort-Object Name |
        ForEach-Object { ($_.BaseName -creplace '(?<=[a-z0-9])(?=[A-Z])', '-').ToLowerInvariant() }
}
