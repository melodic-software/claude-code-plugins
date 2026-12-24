#Requires -Version 7.4
param(
    [string] $Check = '',
    [string] $Remediation = '',
    [string] $AsObject = '',
    [string[]] $LibScript = @(),
    [switch] $MockHelpers
)

$script:TestsRoot = Split-Path -Parent $PSScriptRoot
$script:SkillRoot = Split-Path -Parent $script:TestsRoot
$script:LibRoot = Join-Path $script:SkillRoot 'scripts\windows\lib'

if ($Check) {
    $script:ScriptPath = Join-Path $script:SkillRoot "scripts\windows\checks\$Check.ps1"
    . (Join-Path $script:LibRoot 'Assert-CheckResult.ps1')
} elseif ($Remediation) {
    $script:ScriptPath = Join-Path $script:SkillRoot "scripts\windows\remediations\$Remediation.ps1"
}

foreach ($libFile in $LibScript) {
    . (Join-Path $script:LibRoot $libFile)
}

if ($MockHelpers) {
    Import-Module (Join-Path $script:TestsRoot 'helpers\Mock-Helpers.psm1') -Force
}

if ($Check -or $Remediation) {
    . (Join-Path $script:TestsRoot 'helpers\Invoke-CheckScript.ps1')
}

if ($AsObject) {
    Set-Item -Path "function:$AsObject" -Value { Invoke-CheckScriptAsObject $script:ScriptPath }
}
