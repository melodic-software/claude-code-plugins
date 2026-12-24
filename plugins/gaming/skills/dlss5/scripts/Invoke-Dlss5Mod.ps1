#Requires -Version 7
param(
    [Parameter(Mandatory)]
    [ValidateSet('assess', 'discover', 'provision', 'apply', 'status',
        'remove', 'reset', 'capture', 'refetch', 'selftest')]
    [string]$Verb,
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

Initialize-DataPath
switch ($Verb) {
    'assess' { Get-Assessment (Root $GameDir) }
    'provision' { if ($Runtime) { Install-Runtime } else { Install-PinnedBuild $Build } }
    'apply' { Install-Mod (Root $GameDir) }
    'status' {
        $r = Root $GameDir; $s = Get-Stat $r; Show-Stat $s
        if (($m = Get-Manifest $r).applied) { Get-PinState $m; if ($gu = Get-GameUpdate $r $m -s $s) { $gu.Text } }
        if ($s.Bad) { exit 1 }
    }
    'remove' { Uninstall-Mod (Root $GameDir) }
    'reset' { Restore-StockIni (Root $GameDir) }
    'capture' { Save-CapturedPreset (Root $GameDir) }
    'refetch' {
        if ($PSBoundParameters.ContainsKey('StaleDays')) { Sync-StaleUpstreamCache } else { Sync-UpstreamCache }
    }
    'discover' { Get-Discovery }
    'selftest' {
        . "$PSScriptRoot/Dlss5.Selftest.ps1"
        Invoke-Selftest
        exit ([int]$script:fails)
    }
}
