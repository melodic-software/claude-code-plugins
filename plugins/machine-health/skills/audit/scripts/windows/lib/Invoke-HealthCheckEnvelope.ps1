#Requires -Version 7.4

[CmdletBinding()]
param(
    [string] $Id = $id,
    [string] $Category = $category,
    [string[]] $Commands = $commands,
    [string] $FailureSummary = $ExecutionContext.SessionState.PSVariable.GetValue('FailureSummary'),
    [scriptblock] $CheckBody = $CheckBody,
    [hashtable] $BodyArgument = @{},
    [switch] $FailureNeedsAdmin = [bool]$ExecutionContext.SessionState.PSVariable.GetValue('FailureNeedsAdmin'),
    [string[]] $FailureAdminFields = $ExecutionContext.SessionState.PSVariable.GetValue('FailureAdminFields'),
    [switch] $Human = [bool]$ExecutionContext.SessionState.PSVariable.GetValue('Human'),
    [switch] $PassThru
)

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$result = $null
try {
    $returned = . $CheckBody @BodyArgument
    $result ??= $returned
    $rule = "check $Id must return one New-HealthResult and send all other output to `$null"
    if ($null -eq $result -or $result -is [array]) {
        throw "No single health result: $rule."
    }
    [void](Assert-CheckResult $result -Because $rule)
} catch {
    $failure = @{
        Id          = $Id
        Category    = $Category
        Summary     = $FailureSummary ? $FailureSummary : "Check $Id failed."
        Commands    = $Commands
        ErrorRecord = $_
        NeedsAdmin  = [bool]$FailureNeedsAdmin
        AdminFields = $FailureAdminFields
    }
    $result = ConvertTo-HealthFailureResult @failure
}

if ($PassThru) {
    $sw.Stop()
    $result.duration_ms = [int]$sw.ElapsedMilliseconds
    $result
} else {
    Complete-HealthCheck -Result $result -Stopwatch $sw -Human:$Human
}
