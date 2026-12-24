#Requires -Version 7.4

# https://github.com/actions/toolkit/blob/main/packages/core/src/command.ts
function ConvertTo-WorkflowCommandMessage {
    param([string] $Value)
    return ($Value -replace '%', '%25' -replace "`r", '%0D' -replace "`n", '%0A')
}

function ConvertTo-WorkflowCommandProperty {
    param([string] $Value)
    return ((ConvertTo-WorkflowCommandMessage $Value) -replace ':', '%3A' -replace ',', '%2C')
}

function Get-FailedTestInfo {
    param([Parameter(Mandatory)] $Test)
    $path = if ($Test.ExpandedPath) { $Test.ExpandedPath } else { $Test.Name }
    $msg = if ($Test.ErrorRecord -and $Test.ErrorRecord.Exception) {
        $Test.ErrorRecord.Exception.Message
    } else { '(no error message)' }
    return [pscustomobject]@{ Path = $path; Message = $msg }
}
