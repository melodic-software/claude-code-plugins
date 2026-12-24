$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'ensure-pester.ps1')
Import-Module Pester -MinimumVersion $minimum -MaximumVersion $maximum

$config = New-PesterConfiguration
$testsPath = 'plugins/kindle-dedrm/skills/manage/tests'
if (Test-Path -LiteralPath '.dist/test-root/plugins/kindle-dedrm/skills/manage/tests') {
    $testsPath = '.dist/test-root/plugins/kindle-dedrm/skills/manage/tests'
}
$config.Run.Path = $testsPath
$config.Run.Exit = $true
$config.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $config
