#Requires -Version 7.4

function Format-CheckLabel {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [string] $Id,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $CustomIds
    )
    return ($CustomIds -contains $Id) ? "$Id [custom]" : $Id
}
