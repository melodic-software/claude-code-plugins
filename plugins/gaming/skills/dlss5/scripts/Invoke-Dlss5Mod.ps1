#Requires -Version 7
param(
    [Parameter(Mandatory)][ValidateSet('assess', 'discover', 'provision', 'apply', 'status', 'remove', 'reset', 'capture', 'refetch', 'selftest')][string]$Verb,
    [Parameter(Position = 0)][string]$GameDir,
    [string]$Build = 'wilsjo2',
    [string]$Proxy = 'dxgi.dll',
    [string]$DataDir,
    [string]$RuntimeDll,
    [string]$RuntimeSource,
    [string[]]$ScanRoots,
    [string]$Preset,
    [string]$AcceptAntiCheatRisk,
    [string]$AntiCheatResearch,
    [string]$AntiCheatReviewId,
    [string[]]$AntiCheatSources,
    [switch]$Runtime,
    [switch]$RestoreComputeSignature,
    [switch]$AllowUnknownRuntime,
    [switch]$Finish,
    [string]$ConfirmReset,
    [string]$ConfirmRefresh,
    [switch]$Force,
    [int]$StaleDays
)
$ErrorActionPreference = 'Stop'
$script:EntryScript = $PSCommandPath

. "$PSScriptRoot/Dlss5.Paths.ps1"
. "$PSScriptRoot/Dlss5.Executables.ps1"
. "$PSScriptRoot/Dlss5.Launchers.ps1"
. "$PSScriptRoot/Dlss5.AntiCheat.ps1"
. "$PSScriptRoot/Dlss5.Presets.ps1"
. "$PSScriptRoot/Dlss5.Builds.ps1"
. "$PSScriptRoot/Dlss5.Install.ps1"
. "$PSScriptRoot/Dlss5.Tuning.ps1"
. "$PSScriptRoot/Dlss5.Assess.ps1"
. "$PSScriptRoot/Dlss5.Upstream.ps1"

Init-Paths
switch ($Verb) {
    'assess' { Do-Assess (Root $GameDir) }
    'provision' { if ($Runtime) { Do-ProvisionRuntime } else { Do-ProvisionBuild $Build } }
    'apply' { Do-Apply (Root $GameDir) }
    'status' {
        $r = Root $GameDir; $s = Get-Stat $r; Show-Stat $s
        if (($m = Load-Manifest $r).applied) { Get-PinState $m; if ($gu = Get-GameUpdate $r $m $s) { $gu.Text } }
        if ($s.Bad) { exit 1 }
    }
    'remove' { Do-Remove (Root $GameDir) }
    'reset' { Do-Reset (Root $GameDir) }
    'capture' { Do-Capture (Root $GameDir) }
    'refetch' { if ($PSBoundParameters.ContainsKey('StaleDays')) { Do-RefetchThrottled } else { Do-Refetch } }
    'discover' { Do-Discover }
    'selftest' {
        . "$PSScriptRoot/Dlss5.Selftest.ps1"
        Do-Selftest
        exit ([int]$script:fails)
    }
}
