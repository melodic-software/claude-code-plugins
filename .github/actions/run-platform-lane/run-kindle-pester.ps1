$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'ensure-pester.ps1')
Import-Module Pester -MinimumVersion $minimum -MaximumVersion $maximum

$config = New-PesterConfiguration
$config.Run.Path = 'plugins/kindle-dedrm/skills/manage/tests'
$config.Run.Exit = $true
$config.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $config
