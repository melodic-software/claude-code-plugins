#Requires -Version 7

function Test-GameUpdateRefresh {
    param([string]$tmp)
    $bs = "$tmp\data\builds\selftest"
    $l2 = "$tmp\lib2"
    $w = "$tmp\w\x\y"
    $wx = "$tmp\WindowsApps\Pkg_1.0_x64\Game"; Put "$wx\g.exe" 'exe'; Put "$wx\nvngx_dlss.dll" 'dlss'
    $before = Tree $wx
    Assert 'WindowsApps: apply refuses and writes nothing' (
        (Throws { Install-Mod $wx } '*WindowsApps*') -and
        (SameTree (Tree $wx) $before) -and
        -not (Test-Path -LiteralPath (StateDir $wx))
    )
    $wxa = (Get-Assessment $wx) | ConvertFrom-Json
    Assert 'WindowsApps: assess verdict refused, launcher Xbox app' (
        $wxa.verdict -eq 'refused' -and
        $wxa.launcher -eq 'Xbox app'
    )
    $xg = "$tmp\d1\Games\Forza\Content"
    Put "$xg\forza.exe" 'game-exe'
    Put "$xg\CrashHandler.exe" 'c'
    Put "$xg\nvngx_dlss.dll" 'dlss'
    $before = Tree $xg
    Ack $xg
    Install-Mod $xg | Out-Null
    Assert 'Xbox XboxGames install applies; the write probe is not in the snapshot' (
        (LoadJson "$(StateDir $xg)\manifest.json").launcher.launcher -eq 'Xbox app' -and
        -not @((Get-Snapshot $xg).files | Where-Object { $_.Path -like '.dlss5-write-probe-*' }).Count
    )
    $xi = "$xg\OptiScaler.ini"
    Set-Content -LiteralPath $xi -Value ((Get-Content -LiteralPath $xi -Raw) -replace 'MaxRatio=auto',
        'MaxRatio=1.500000') -NoNewline
    Assert 'capture with no preset of its own needs -Preset' (Throws { Save-CapturedPreset $xg } '*pass -Preset*')
    $script:Preset = 'fx'
    Assert 'capture refuses a new key that belongs to another game' (Throws {
            Save-CapturedPreset $xg
        } '*does not match this game*')
    $script:Preset = 'forza-fx'
    Save-CapturedPreset $xg | Out-Null
    $fj = LoadJson "$tmp\data\presets\forza-fx.json"
    Assert 'capture under a new key writes a local preset matching only the game exe, not a helper' (
        "$($fj.match.exe)" -eq 'forza.exe' -and
        $fj.title -eq 'Forza Fixture' -and
        @($fj.ini).Count -eq 1 -and
        $fj.ini[0].key -eq 'MaxRatio' -and
        $fj.ini[0].why -like 'captured *' -and
        (Find-Preset $xg) -eq 'forza-fx'
    )
    $lb = '{"key":"LocalTone","value":"0.5"},{"key":"Intensity","value":"1.2"},{"key":"WhitePointScale","value":"1.3"}'
    Put "$tmp\data\presets\_base.json" "{`"ini`":[$lb,{`"key`":`"FGShortcutKey`",`"value`":`"0x7F`"}]}"
    Set-Content -LiteralPath $xi -Value ((Get-Content -LiteralPath $xi -Raw) -replace 'ToggleKey=0x7C',
        'ToggleKey=0x7f' -replace '(?m)^Style=auto',
        'Style=2') -NoNewline
    $script:Preset = $null
    $cc = @(Save-CapturedPreset $xg)
    $fv = @{}; foreach ($e in (LoadJson "$tmp\data\presets\forza-fx.json").ini) { $fv[$e.key] = $e.value }
    Assert 'capture writes the keys that do not conflict with another layer''s hotkey' (
        $fv.Style -eq '2' -and
        $fv.MaxRatio -eq '1.500000' -and
        -not $fv.ContainsKey('ToggleKey')
    )
    Assert 'capture reports a conflicting hotkey with both sources and the binding the preset keeps' (@($cc |
                Where-Object {
                    $_ -like (
                        '*`[DlssNr`] ToggleKey=0x7f (conflict:*`[Menu`] FGShortcutKey=0x7F (local-base)*keeps ' +
                        'ToggleKey=0x7C (shipped-base)*'
                    )
                }).Count -eq 1)
    Put "$tmp\data\presets\_base.json" "{`"ini`":[$lb]}"
    Uninstall-Mod $xg | Out-Null
    Assert 'Xbox remove is byte-exact' (SameTree (Tree $xg) $before)

    # magic-id: allow Steam LastUpdated epoch fixture (https://developer.valvesoftware.com/wiki/SteamCMD)
    $acfb = {
        param($b)
        (AppManifestText 555 'Update Game' 'Update Game').TrimEnd('}') +
        "`t`"buildid`"`t`t`"$b`"`n`t`"TargetBuildID`"`t`t`"999`"`n`t`"LastUpdated`"`t`t`"1790000000`"`n}"
    }
    Put "$l2\steamapps\appmanifest_555.acf" (& $acfb '100')
    $ug = "$l2\steamapps\common\Update Game\Binaries\Win64"
    Put "$ug\Ride-Win64-Shipping.exe" 'exe-v1'
    Put "$ug\nvngx_dlss.dll" 'dlss'
    $script:Proxy = 'winmm.dll'; $script:Preset = 'fx'; $script:RestoreComputeSignature = $false
    Ack $ug
    Install-Mod $ug | Out-Null
    $umf = "$(StateDir $ug)\manifest.json"; $um = LoadJson $umf
    # magic-id: allow Steam LastUpdated epoch assertion (https://developer.valvesoftware.com/wiki/SteamCMD)
    Assert 'apply records the Steam buildid and LastUpdated, not TargetBuildID, in the manifest and the snapshot' (
        $um.launcherBuild.launcher -eq 'Steam' -and
        $um.launcherBuild.buildId -eq '100' -and
        $um.launcherBuild.lastUpdated -eq '1790000000' -and
        (Get-Snapshot $ug).launcherBuild.buildId -eq '100'
    )
    Put "$l2\steamapps\appmanifest_555.acf" (& $acfb '200'); Put "$ug\Ride-Win64-Shipping.exe" 'exe-v2'
    $pw = (Get-Process -Id $PID).Path
    $so = @(& $pw -NoProfile -NonInteractive -File $EntryScript -Verb status $ug -DataDir "$tmp\data")
    $sx = $LASTEXITCODE
    Assert 'status: a Steam update with only game files drifted reads as a game update, and still exits 1' (
        $sx -eq 1 -and
        @($so |
                Where-Object {
                    $_ -like (
                        'game updated by Steam (build 100 -> 200) since the apply: only game files ' +
                        'drifted*remove -ConfirmRefresh ????????????*'
                    )
                }).Count -eq 1
    )
    $tok = [regex]::Match(($so -join "`n"), 'ConfirmRefresh ([0-9a-f]{12})').Groups[1].Value
    $wm = "$ug\winmm.dll"; $wb = [IO.File]::ReadAllBytes($wm); Put $wm 'tampered'
    Assert 'a changed mod file beside the update keeps the generic drift report' (
        -not (Get-GameUpdate $ug $um -s (Get-Stat $ug))
    )
    Remove-Item -LiteralPath $wm
    Assert 'a missing mod file beside the update keeps the generic drift report' (
        -not (Get-GameUpdate $ug $um -s (Get-Stat $ug))
    )
    [IO.File]::WriteAllBytes($wm, $wb)
    $pre = Tree $ug
    $script:ConfirmRefresh = 'stale'
    Assert 'refresh with a token for other drift refuses before any write' (
        (Throws { Uninstall-Mod $ug } '*drift changed since the user saw it*') -and
        (SameTree (Tree $ug) $pre) -and
        (Test-Path -LiteralPath $umf)
    )
    $script:ConfirmRefresh = $tok
    $script:SteamPages['555'] = '<div class="apphub_AppName">Update Game</div><div class="anticheat_section"><div ' +
    'class="anticheat_name">BattlEye</div></div>'
    Assert 'refresh with the old acknowledgement after the review id changed refuses before any write' (
        (Throws { Uninstall-Mod $ug } '*changed since the review*BattlEye*') -and
        (SameTree (Tree $ug) $pre) -and
        (Test-Path -LiteralPath $umf)
    )
    $script:SteamPages.Remove('555'); $script:ConfirmRefresh = $null
    $ro = @(& $pw -NoProfile -NonInteractive -File $EntryScript -Verb remove $ug -DataDir "$tmp\data")
    $rx = $LASTEXITCODE
    Assert (
        'remove: the game update replaces the verify-integrity line with the same token, exits 0, keeps the ' +
        'manifest'
    ) (
        $rx -eq 0 -and
        @($ro |
                Where-Object {
                    $_ -like "game updated by Steam (build 100 -> 200) since the apply*-ConfirmRefresh $tok once*"
                }).Count -eq 1 -and
        -not @($ro | Where-Object { $_ -like '*Verify integrity*' }).Count -and
        (Test-Path -LiteralPath $umf) -and
        -not (Test-Path -LiteralPath $wm)
    )
    $script:Proxy = 'dxgi.dll'; $script:Preset = $null; $script:RestoreComputeSignature = $true
    Ack $ug
    $script:ConfirmRefresh = $tok
    Move-Item -LiteralPath "$bs\OptiScaler.dll" -Destination "$tmp\held.dll"
    Assert 'refresh refuses a build with a payload file missing, before any write' (
        (Throws { Uninstall-Mod $ug } '*not fully provisioned*OptiScaler.dll*') -and
        (Test-Path -LiteralPath $umf)
    )
    Move-Item -LiteralPath "$tmp\held.dll" -Destination "$bs\OptiScaler.dll"
    Put "$ug\Ride-Win64-Shipping.exe" 'exe-v2b'
    Assert 'refresh refuses when a drifted file changed again since the user saw it' (
        (Throws { Uninstall-Mod $ug } '*drift changed since the user saw it*') -and
        (Test-Path -LiteralPath $umf)
    )
    Put "$ug\Ride-Win64-Shipping.exe" 'exe-v2'
    "$bs\Licenses\new.txt", "$ug\Licenses\new.txt" | ForEach-Object { Put $_ 'new' }
    Assert 'refresh refuses a destination collision before any write' (
        (Throws { Uninstall-Mod $ug } '*destination collision*new.txt*') -and
        (Test-Path -LiteralPath $umf)
    )
    Remove-Item -LiteralPath "$bs\Licenses\new.txt", "$ug\Licenses\new.txt"
    $rf = @(Uninstall-Mod $ug)
    $nm = LoadJson $umf
    Assert 'refresh drops the old manifest and applies again with its build, proxy, preset and switch' (
        @($rf | Where-Object { $_ -eq 'removed: manifest deleted, snapshot kept' }).Count -eq 1 -and
        @($rf | Where-Object { $_ -like 'applied selftest*' }).Count -eq 1 -and
        $nm.build -eq $um.build -and
        $nm.proxy -eq 'winmm.dll' -and
        $nm.preset.key -eq 'fx' -and
        $nm.restoreComputeSignature -eq $false -and
        (Test-Path -LiteralPath $wm)
    )
    Assert 'refresh snapshots the updated game, records the new build, and status is clean' (
        $nm.launcherBuild.buildId -eq '200' -and
        @((Get-Snapshot $ug).files |
                Where-Object {
                    $_.Path -eq 'Ride-Win64-Shipping.exe' -and
                    $_.Sha256 -eq (Get-FileHash -LiteralPath "$ug\Ride-Win64-Shipping.exe" -Algorithm SHA256).Hash
                }).Count -eq 1 -and
        -not (Get-Stat $ug).Bad
    )
    $nm.PSObject.Properties.Remove('launcherBuild')
    $nm | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $umf -Encoding utf8
    Put "$l2\steamapps\appmanifest_555.acf" (& $acfb '300'); Put "$ug\Ride-Win64-Shipping.exe" 'exe-v3'
    $script:ConfirmRefresh = 'x'
    Assert 'an old manifest refuses -ConfirmRefresh before any write' (
        (Throws { Uninstall-Mod $ug } '*not a launcher game update*') -and
        (Test-Path -LiteralPath $wm)
    )
    $script:ConfirmRefresh = $null
    $oo = @(Uninstall-Mod $ug)
    Assert 'an old manifest keeps the verify-integrity line and the manifest, with no game-update line' (
        @($oo | Where-Object { $_ -like 'Run Steam > Verify integrity*' }).Count -eq 1 -and
        -not @($oo | Where-Object { $_ -like 'game updated*' }).Count -and
        (Test-Path -LiteralPath $umf)
    )
    $gm = LoadJson $umf
    $gm.launcher.launcher = 'GOG Galaxy'
    $gm | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $umf -Encoding utf8
    $go = @(Uninstall-Mod $ug)
    Assert 'drift in a non-Steam game points at its own launcher, never Steam' (
        @($go |
                Where-Object {
                    $_ -like "Verify or repair the game's files in GOG Galaxy, then remove again*"
                }).Count -eq 1 -and
        -not @($go | Where-Object { $_ -like 'Run Steam*' }).Count -and
        (Test-Path -LiteralPath $umf)
    )
    $script:Finish = $true; Uninstall-Mod $ug | Out-Null; $script:Finish = $false
    $script:Build = 'selftest'
    $script:Proxy = 'dxgi.dll'
    $script:Preset = $null
    $script:RestoreComputeSignature = $true

    $lm = "$w\legacy\Win64"; Put "$lm\game.exe" 'exe'; Put "$lm\nvngx_dlss.dll" 'dlss'
    $before = Tree $lm
    Ack $lm
    Install-Mod $lm | Out-Null
    $lmf = "$(StateDir $lm)\manifest.json"; $lj = LoadJson $lmf
    [pscustomobject]@{
        gameDir = $lj.gameDir
        build = $lj.build
        proxy = $lj.proxy
        applied = $lj.applied
        iniEdits = $lj.iniEdits
        files = $lj.files
    } |
        ConvertTo-Json -Depth 4 |
        Set-Content -LiteralPath $lmf -Encoding utf8
    Assert 'reset refuses a manifest with no recorded build tag' (Throws {
            Restore-StockIni $lm
        } '*predates recorded build tags*')
    [pscustomobject]@{
        gameDir = $lj.gameDir
        build = $lj.build
        proxy = $lj.proxy
        applied = $lj.applied
        files = $lj.files
    } |
        ConvertTo-Json -Depth 4 |
        Set-Content -LiteralPath $lmf -Encoding utf8
    Assert 'a 0.1-shaped manifest: status is clean and the build reads unknown, re-apply to record' (
        -not (Get-Stat $lm).Bad -and
        (Get-PinState (LoadJson $lmf)) -like '*unknown, re-apply to record' -and
        ((Get-Assessment $lm) | ConvertFrom-Json).installedBuild -like '*unknown, re-apply to record'
    )
    Assert 'reset refuses a manifest with no recorded ini edits' (Throws {
            Restore-StockIni $lm
        } '*predates recorded ini edits*')
    Uninstall-Mod $lm | Out-Null
    Assert 'remove of a 0.1-shaped manifest is byte-exact' (
        (SameTree (Tree $lm) $before) -and
        -not (Test-Path -LiteralPath $lmf)
    )
    Assert 'reset refuses a game with no apply' (Throws { Restore-StockIni $lm } '*no completed apply*')
}
