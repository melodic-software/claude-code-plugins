#Requires -Version 7.4

$script:CheckTimeoutBaseSec = 90
$script:SampleTimeoutMarginSec = 30
$script:CheckRunBudgetSec = 900

function Get-CheckArgument {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)] [string] $CheckId,
        [Parameter(Mandatory = $true)] [string] $ScriptPath,
        [string] $RunLog,
        [string] $BatteryReportPath,
        [AllowNull()] [AllowEmptyCollection()] [string[]] $MutedKeys = @(),
        [int] $SampleSeconds
    )

    $candidates = @{ MutedKeys = [string[]]@($MutedKeys | Where-Object { $null -ne $_ }); LogPath = $RunLog }
    if ($PSBoundParameters.ContainsKey('SampleSeconds')) { $candidates['SampleSeconds'] = $SampleSeconds }
    if ($CheckId -eq 'battery') { $candidates['ReportPath'] = $BatteryReportPath }

    try {
        $declared = (Get-Command -Name $ScriptPath -CommandType ExternalScript -ErrorAction Stop).Parameters.Keys
    } catch {
        Write-Verbose "Get-CheckArgument: cannot read parameters of '$ScriptPath'. $($_.Exception.Message)"
        return @{}
    }

    $splat = @{}
    foreach ($name in $candidates.Keys) {
        if ($name -in $declared) { $splat[$name] = $candidates[$name] }
    }
    return $splat
}

function Get-CheckTimeoutSec {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [hashtable] $Arguments,
        [double] $ElapsedSec = 0
    )

    $timeout = $script:CheckTimeoutBaseSec
    if ($Arguments.ContainsKey('SampleSeconds')) {
        $timeout = [math]::Max($timeout, $Arguments['SampleSeconds'] + $script:SampleTimeoutMarginSec)
    }
    $left = [math]::Max(0, [math]::Floor($script:CheckRunBudgetSec - $ElapsedSec))
    return [int][math]::Min($timeout, $left)
}
