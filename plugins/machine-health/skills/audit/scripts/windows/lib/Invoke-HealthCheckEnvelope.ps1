#Requires -Version 7.4

<#
.SYNOPSIS
Shared result envelope for a Windows health check. Dot-source it; do not call it.

.DESCRIPTION
Dot-sourcing is the point: -CheckBody then runs in the check's own scope, which
is where Pester installs mocks. A function call would put the body in a scope
those mocks do not reach.

The envelope owns the stopwatch, the outer catch, the UNKNOWN fallback, the
duration stamp, and (unless -PassThru) the result write. -CheckBody returns the
one health result; -BodyArgument is splatted onto it. A throw, or a body that
does not produce exactly one result, becomes
ConvertTo-HealthFailureResult with -FailureSummary.

$sw is the running clock. A body that budgets its own walk reads that same
stopwatch.

-PassThru returns the stamped result instead of writing it.

Custom checks under the state base may still use the earlier contract: set
$id, $category, $commands, $FailureSummary and $CheckBody as variables, assign
$result in the body, and dot-source this file without arguments. The parameter
defaults read those variables.
#>
[CmdletBinding()]
param(
    [string] $Id = $id,
    [string] $Category = $category,
    [string[]] $Commands = $commands,
    [string] $FailureSummary = $FailureSummary,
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
    $result = $returned ?? $result
    if ($null -eq $result -or $result -is [array]) {
        throw "Check $Id did not produce exactly one health result."
    }
} catch {
    $failure = @{
        Id          = $Id
        Category    = $Category
        Summary     = $FailureSummary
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
