#Requires -Version 7

function Get-Assessment {
    param($root)
    if ($root -match '\\WindowsApps(\\|$)') {
        return [pscustomobject]@{
            gameDir = $root
            launcher = 'Xbox app'
            launcherSource = 'WindowsApps path'
            gameName = (Split-Path $root -Leaf)
            verdict = 'refused'
            refusals = @($WindowsApps)
        } | ConvertTo-Json
    }
    $gameRoot = Get-GameRoot $root
    $exes = @(Get-ExeFact $root); $bitness = Get-Bitness $exes
    $hasExe = $exes.Count -gt 0
    $collisions = @($ProxyNames | Where-Object { Test-Path -LiteralPath (Join-Path $root $_) })
    $free = @($ProxyNames | Where-Object { $_ -notin $collisions })
    $ups = @(Find-Upscaler $root)
    $appId = SteamAppId $root
    $script:Unchecked = @()
    $launch = Get-Launcher $root
    $gaps = $script:Unchecked
    $acr = Get-AntiCheat $root $launch $appId
    $pr = $null; $prErr = $null
    try { $pr = Get-Preset (Find-Preset $root $appId) } catch { $prErr = $_.Exception.Message }
    $installed = try {
        if (($m = Get-Manifest $root).applied) { Get-PinState $m }
    } catch {
        "state unreadable: $($_.Exception.Message)"
    }
    $refusals = @()
    if (-not $hasExe) { $refusals += "no *.exe in $root; pass the directory that holds the game executable" }
    else {
        if ($bitness -eq '32-bit') { $refusals += $Pe32Only }
        if (-not $ups) { $refusals += $NoUpscaler }
        elseif (-not $free) { $refusals += "no free proxy name: $($ProxyNames -join ', ') all exist in $root" }
    }
    $verdict = if (-not $hasExe) {
        'unknown'
    } elseif (-not $ups -or $bitness -eq '32-bit') {
        'not-a-candidate'
    } elseif ($free) {
        'eligible'
    } else {
        'unknown'
    }
    $dx12 = if ($exes | Where-Object dx12 -EQ $true) {
        $true
    } elseif ($exes -and -not ($exes | Where-Object { $_.dx12 -ne $false })) {
        $false
    } else {
        $null
    }
    [pscustomobject]@{
        gameDir = $root; gameRoot = $gameRoot; gameKey = (GameKey $root)
        launcher = $launch.launcher; launcherSource = $launch.source; gameName = $launch.name; discoveryGaps = $gaps
        verdict = $verdict; antiCheat = $acr; acknowledgementRequired = ($acr.status -ne 'none-disclosed')
        refusals = $refusals; upscalers = $ups
        dx12 = $dx12; bitness = $bitness; executables = $exes
        proxyCollisions = $collisions; freeProxies = $free; steamAppId = $appId
        preset = $pr; presetError = $prErr; installedBuild = $installed
    } | ConvertTo-Json -Depth 8
}
function Get-Discovery {
    $games = Find-Game
    $unchecked = $script:Unchecked
    $cands = Find-RuntimeCandidate @($script:ScanRoots ?? (Get-InstallDir @($games)))
    [pscustomobject]@{
        games = @($games | Sort-Object launcher, name); unchecked = @($unchecked) + @($script:ScanGaps)
        runtimeCandidates = @($cands | ForEach-Object {
                $t = try {
                    Test-Runtime $_.FullName; $v = "$(FileVer $_.FullName)"
                } catch {
                    @{ Ok = $false; Reason = "unreadable: $($_.Exception.Message)" }; $v = $null
                }
                [pscustomobject]@{
                    path = $_.FullName
                    version = $v
                    sha256 = $t.Hash
                    passes = [bool]$t.Ok
                    known = [bool]$t.Known
                    reason = $t.Reason
                    besideOptiScalerIni = (Test-Path -LiteralPath (Join-Path $_.DirectoryName 'OptiScaler.ini'))
                }
            })
    } | ConvertTo-Json -Depth 5
}
