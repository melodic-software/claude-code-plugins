$ErrorActionPreference = 'Stop'

$suiteRunner = 'plugins/machine-health/skills/audit/tests/Invoke-MachineHealthTests.ps1'

function Get-PesterBound {
    param([Parameter(Mandatory)] [string] $Variable)
    $assignment = Select-String -LiteralPath $suiteRunner -Pattern ('^\${0} = \[version\]''([\d.]+)''$' -f $Variable)
    if (-not $assignment) {
        throw "$suiteRunner has no line that sets `$$Variable to a [version] literal, " +
        'so the Pester version to install is unknown. ' +
        'Fix: restore that line, or read the bound from its new place here. ' +
        'Not a fix: writing the version in this script.'
    }
    [version]$assignment.Matches[0].Groups[1].Value
}

$minimum = Get-PesterBound 'minPester'
$maximum = Get-PesterBound 'maxPester'
$found = Get-Module -ListAvailable Pester |
    Where-Object { $_.Version -ge $minimum -and $_.Version -le $maximum } |
    Select-Object -First 1
if (-not $found) {
    $install = @{ Name = 'Pester'; MinimumVersion = $minimum; MaximumVersion = $maximum; Scope = 'CurrentUser' }
    Install-Module @install -Force -SkipPublisherCheck
}
