#Requires -Version 7.4

function Get-TodoPath {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $StateBase)

    return Join-Path $StateBase 'TODO.md'
}

function Add-TodoProposal {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)] [string] $TodoPath,
        [Parameter(Mandatory)] [string] $Title,
        [Parameter(Mandatory)] [string] $Body
    )

    $heading = "### $Title"
    if ((Test-Path -LiteralPath $TodoPath) -and
        (Get-Content -LiteralPath $TodoPath -ErrorAction Stop) -contains $heading) {
        return $false
    }
    Add-Content -LiteralPath $TodoPath -Value "`n$heading`n`n$Body`n" -Encoding utf8 -ErrorAction Stop
    return $true
}

function Get-OpenQuestionsMarkdown {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyCollection()] [string[]] $QueuedTitle = @(),
        [Parameter(Mandatory)] [string] $TodoPath
    )

    if ($QueuedTitle.Count -eq 0) { return '_No new TODO entries this run._' }
    return (($QueuedTitle | ForEach-Object { "- $_ (queued in ``$TodoPath``)" }) -join "`n")
}
