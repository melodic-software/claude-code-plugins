#Requires -Version 7.4

function Write-ElevationBanner {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)] [bool] $Elevated,
        [Parameter(Mandatory = $true)] [string] $HostName,
        [Parameter(Mandatory = $true)] [string] $UserName,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Matrix,
        [AllowEmptyCollection()]
        [object[]] $NonElevatedCoverage = @(),
        [switch] $Quiet
    )

    if ($Quiet -or $Elevated) { return }

    $sep = '=' * 78
    $lines = @(
        ''
        $sep
        " machine-health - $HostName - NON-ELEVATED"
        $sep
        " Running as $UserName without admin."
        ''
        if ($NonElevatedCoverage.Count -gt 0) {
            ' Covered non-elevated:'
            foreach ($c in $NonElevatedCoverage) { "   - $c" }
            ''
        }
        if ($Matrix -and $Matrix.Count -gt 0) {
            ' Admin-only (will emit UNKNOWN with needs_admin: true):'
            foreach ($m in $Matrix) {
                "   - $($m.Feature) [$($m.CheckId)]"
                "       $($m.Reason)"
            }
            ''
        }
        ' To run elevated:'
        '   Ask the session that ran this audit for the elevated pass. It shows'
        '   the launcher script and its SHA-256, and launches it behind UAC'
        '   only after you say yes.'
        ''
        ' Suppress this banner with -SkipBanner.'
        $sep
        ''
    )

    foreach ($line in $lines) {
        [Console]::Error.WriteLine($line)
    }
}

function Get-ElevationCoverageMarkdown {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [bool] $Elevated,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Matrix
    )

    if ($Elevated) {
        return '_Elevated run - full coverage._'
    }

    if (-not $Matrix -or $Matrix.Count -eq 0) {
        return '_Non-elevated run. No admin-gated checks registered._'
    }

    $body = @(
        '<details>'
        "<summary>Non-elevated - $($Matrix.Count) admin-gated capabilities skipped</summary>"
        ''
        '| Feature | Check | Populates when elevated | Reason |'
        '|---|---|---|---|'
        foreach ($m in $Matrix) { "| $($m.Feature) | $($m.CheckId) | $($m.Fields -join ', ') | $($m.Reason) |" }
        ''
        ('To populate these: ask the audit session for the elevated pass. It shows the launcher script and its ' +
        'SHA-256, launches it behind UAC only after the owner says yes, and imports its results into a ' +
        'standard run.')
        '</details>'
    )
    return ($body -join "`n")
}
