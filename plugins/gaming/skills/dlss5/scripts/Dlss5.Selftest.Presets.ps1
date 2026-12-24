#Requires -Version 7

function Test-PresetLayer {
    param([string]$tmp)
    $bs = "$tmp\data\builds\selftest"
    $w = "$tmp\w\x\y"
    foreach ($f in Get-ChildItem -LiteralPath $script:PresetDir -Filter '*.json' -File) {
        $k = if ($f.BaseName -ne '_base') { $f.BaseName }
        Assert "shipped preset validates: $($f.BaseName)" (-not (Throws { Get-Preset $k } '*'))
    }
    Assert 'the shipped base binds no key and sets nothing' (-not @((Get-Preset $null).ini).Count)
    $script:PresetDir = "$tmp\presets"
    Put "$tmp\presets\_base.json" (
        '{"ini":[{"key":"ToggleKey","value":"0x7C"},{"key":"FpsCycleShortcutKey","value":"0x7E"},' +
        '{"key":"TransferStrength","value":"0.9"}]}'
    )
    Put "$tmp\presets\fx.json" (
        '{"title":"Fx","match":{"exe":["fxgame.exe"]},"ini":[{"key":"RestoreGraphicSignature","value":"true"},' +
        '{"key":"Dx11Upscaler","value":"fsr22"},{"key":"TransferStrength","value":"0.7"},{"key":"LocalTone",' +
        '"value":"0.6"}],"manual":["DLSS ' +
        'Quality"],"sources":[{"url":"https://example.com","asOf":"2026-09-23"}],"recheck":"x"}'
    )
    Put "$tmp\data\presets\_base.json" '{"ini":[{"key":"LocalTone","value":"0.5"},{"key":"Intensity","value":"1.2"}]}'
    Put "$tmp\data\presets\fx.json" (
        '{"ini":[{"key":"Dx11Upscaler","value":"dlss_12"},{"key":"Intensity","value":"1.1"}]}'
    )
    $pg = "$w\preset\Win64"; Put "$pg\fxgame.exe" 'exe'; Put "$pg\nvngx_dlss.dll" 'dlss'
    $pa = ((Get-Assessment $pg) | ConvertFrom-Json).preset
    $src = @{}; foreach ($e in $pa.ini) { $src[$e.key] = "$($e.value) $($e.source)" }
    Assert 'assess matches a preset by exe name; the local key wins and names its source' (
        $pa.key -eq 'fx' -and
        $src.Dx11Upscaler -eq 'dlss_12 local' -and
        $src.RestoreGraphicSignature -eq 'true shipped' -and
        $pa.manualSource -eq 'shipped'
    )
    Assert 'precedence: shipped per-game beats the shipped base' (
        $src.TransferStrength -eq '0.7 shipped' -and
        $src.ToggleKey -eq '0x7C shipped-base'
    )
    Assert 'precedence: the local base beats the shipped per-game preset' ($src.LocalTone -eq '0.5 local-base')
    Assert 'precedence: the local per-game preset beats the local base' ($src.Intensity -eq '1.1 local')
    $nb = ((Get-Assessment "$w\g\Win64") | ConvertFrom-Json).preset
    Assert 'assess: a game with no per-game preset reports the bases, key null' (
        $null -eq $nb.key -and
        @($nb.ini | Where-Object { $_.key -eq 'LocalTone' -and $_.source -eq 'local-base' }).Count -eq 1
    )
    $before = Tree $pg
    $script:Preset = 'fx'
    Ack $pg
    Install-Mod $pg | Out-Null
    $pgi = "$pg\OptiScaler.ini"
    Assert 'preset keys applied' (
        (IniVal $pgi 'Hotfix' -key 'RestoreGraphicSignature') -eq 'true' -and
        (IniVal $pgi 'Upscalers' -key 'Dx11Upscaler') -eq 'dlss_12'
    )
    Assert 'every layer applied, highest wins' (
        (IniVal $pgi 'DlssNr' -key 'ToggleKey') -eq '0x7C' -and
        (IniVal $pgi 'DlssNr' -key 'TransferStrength') -eq '0.7' -and
        (IniVal $pgi 'DlssNr' -key 'LocalTone') -eq '0.5' -and
        (IniVal $pgi 'DlssNr' -key 'Intensity') -eq '1.1'
    )
    Assert 'a [DlssNr] preset key leaves the same-named [Upscalers] key alone' (
        (IniVal $pgi 'Upscalers' -key 'Enabled') -eq 'auto'
    )
    Assert 'AutoCapture=false with a preset' ((IniVal $pgi 'DlssNr' -key 'AutoCapture') -eq 'false')
    $pm = LoadJson "$(StateDir $pg)\manifest.json"
    Assert 'preset keys recorded in the manifest with their source' (
        $pm.preset.key -eq 'fx' -and
        @($pm.preset.ini |
                Where-Object {
                    $_.key -eq 'Dx11Upscaler' -and $_.value -eq 'dlss_12' -and $_.source -eq 'local'
                }).Count -eq 1 -and
        @($pm.preset.ini | Where-Object { $_.key -eq 'ToggleKey' -and $_.source -eq 'shipped-base' }).Count -eq 1 -and
        @($pm.iniEdits | Where-Object { $_.key -eq 'RestoreGraphicSignature' -and $_.value -eq 'true' }).Count -eq 1
    )

    Put "$tmp\data\presets\_base.json" (
        '{"ini":[{"key":"LocalTone","value":"0.5"},{"key":"Intensity","value":"1.2"},{"key":"WhitePointScale",' +
        '"value":"1.3"}]}'
    )
    $saved = (Get-Content -LiteralPath $pgi -Raw) -replace
    'ToggleKey=0x7C', 'ToggleKey=124' -replace
    'FpsCycleShortcutKey=0x7E', 'FpsCycleShortcutKey=0x7e' -replace
    'TransferStrength=0\.7', 'TransferStrength=0.700000' -replace
    'LocalTone=0\.5', 'LocalTone=0.300000' -replace
    'FpsShortcutKey=auto', 'FpsShortcutKey=0x7d' -replace
    'LogLevel=2', 'LogLevel=4' -replace
    'AutoCapture=false', 'AutoCapture=true' -replace
    'FGShortcutKey=auto', 'FGShortcutKey=0'
    Set-Content -LiteralPath $pgi -Value $saved -NoNewline
    $pre = Tree $pg
    $cap = @(Save-CapturedPreset $pg)
    $cj = LoadJson "$tmp\data\presets\fx.json"; $cv = @{}; foreach ($e in $cj.ini) { $cv[$e.key] = $e.value }
    Assert 'capture writes changed allow-listed keys into the local preset and keeps its earlier keys' (
        $cv.LocalTone -eq '0.300000' -and
        $cv.FpsShortcutKey -eq '0x7d' -and
        $cv.Dx11Upscaler -eq 'dlss_12' -and
        $cv.Intensity -eq '1.1'
    )
    Assert 'capture skips a value Save Settings only respelled' (
        -not $cv.ContainsKey('FpsCycleShortcutKey') -and
        -not $cv.ContainsKey('TransferStrength')
    )
    Assert 'capture ignores a base edited after apply' (-not $cv.ContainsKey('WhitePointScale'))
    Assert 'capture lists unknown keys, AutoCapture with its warning, and invalid values, without capturing them' (
        -not $cv.ContainsKey('LogLevel') -and
        -not $cv.ContainsKey('AutoCapture') -and
        -not $cv.ContainsKey('FGShortcutKey') -and
        -not $cv.ContainsKey('ToggleKey') -and
        @($cap |
                Where-Object {
                    $_ -like '*LogLevel=4 (not on the preset allow-list)' -or
                    $_ -like '*AutoCapture=true (never captured. Set it back to false*' -or
                    $_ -like '*FGShortcutKey=0 (value for FGShortcutKey must be a virtual-key code*' -or
                    $_ -like '*ToggleKey=124 (value for ToggleKey must be a virtual-key code*'
                }).Count -eq 4
    )
    Assert 'capture never writes the game folder' (SameTree (Tree $pg) $pre)
    Put "$bs\.provisioned.json" '{"tag":"vnext","sha256":"AA"}'
    Assert 'capture refuses when the build was re-provisioned under a new tag' (Throws {
            Save-CapturedPreset $pg
        } "*now 'vnext'*applied from 'vtest'*")
    Put "$bs\.provisioned.json" '{"tag":"vtest","sha256":"BB"}'
    Assert 'capture refuses when the build was re-provisioned under the same tag with a new hash' (Throws {
            Save-CapturedPreset $pg
        } "*(BB)*applied from 'vtest' (AA)*")
    Put "$bs\.provisioned.json" '{"tag":"vtest","sha256":"AA"}'
    $script:Preset = 'other'
    Assert 'capture refuses a key other than the game''s own preset' (Throws {
            Save-CapturedPreset $pg
        } "*preset is 'fx'*")
    $script:Preset = 'fx'
    $pmf = "$(StateDir $pg)\manifest.json"
    $h0 = (@((LoadJson $pmf).files) | Where-Object Path -eq 'OptiScaler.ini').Sha256
    $pre = Tree $pg
    $ro = @(Restore-StockIni $pg)
    Assert 'reset without -ConfirmReset prints what it discards and writes nothing' (
        (SameTree (Tree $pg) $pre) -and
        @($ro | Where-Object { $_ -like '*`[DlssNr`] LocalTone: 0.300000 -> 0.5' }).Count -eq 1 -and
        @($ro | Where-Object { $_ -like '*`[DlssNr`] AutoCapture: true -> false' }).Count -eq 1 -and
        $ro[-1] -like 'nothing written*-ConfirmReset ????????????*'
    )
    $tok = ($ro[-1] -split ' ')[5]
    Put "$bs\.provisioned.json" '{"tag":"vnext","sha256":"AA"}'
    Assert 'reset refuses when the build was re-provisioned' (
        (Throws { Restore-StockIni $pg } "*now 'vnext'*") -and
        (SameTree (Tree $pg) $pre)
    )
    Put "$bs\.provisioned.json" '{"tag":"vtest","sha256":"AA"}'
    $saved = [IO.File]::ReadAllBytes($pgi)
    Add-Content -LiteralPath $pgi -Value 'SavedAgain=1'
    $script:ConfirmReset = $tok
    $pre2 = Tree $pg
    Assert 'reset refuses a confirmation for an ini saved again since the preview' (
        (Throws { Restore-StockIni $pg } '*changed since the preview*') -and
        (SameTree (Tree $pg) $pre2)
    )
    [IO.File]::WriteAllBytes($pgi, $saved)
    Restore-StockIni $pg | Out-Null
    $script:ConfirmReset = $null
    $post = Tree $pg
    Assert 'reset restores the stock ini plus the preset byte for byte and records its hash' (
        (Get-FileHash -LiteralPath $pgi -Algorithm SHA256).Hash -eq $h0 -and
        (@((LoadJson $pmf).files) | Where-Object Path -eq 'OptiScaler.ini').Sha256 -eq $h0 -and
        (IniVal $pgi 'DlssNr' -key 'AutoCapture') -eq 'false'
    )
    $pre.Remove('OptiScaler.ini'); $post.Remove('OptiScaler.ini')
    Assert 'reset writes no other file, and status is clean' ((SameTree $post $pre) -and -not (Get-Stat $pg).Bad)
    Assert 'reset of an unchanged ini writes nothing' (@(Restore-StockIni $pg)[-1] -like '*nothing to reset')
    Uninstall-Mod $pg | Out-Null
    Assert 'remove after a preset apply and a reset is byte-exact' (
        (SameTree (Tree $pg) $before) -and
        -not (Test-Path -LiteralPath "$(StateDir $pg)\manifest.json")
    )
    Install-Mod $pg | Out-Null
    Assert 'capture round-trips: the next apply writes the captured values' (
        (IniVal $pgi 'DlssNr' -key 'LocalTone') -eq '0.300000' -and
        (IniVal $pgi 'Menu' -key 'FpsShortcutKey') -eq '0x7d' -and
        (IniVal $pgi 'DlssNr' -key 'WhitePointScale') -eq '1.3'
    )
    Uninstall-Mod $pg | Out-Null
    Assert 'remove after the captured apply is byte-exact' (SameTree (Tree $pg) $before)
    $script:Preset = $null
    $rg = "$w\refuse\Win64"; Put "$rg\game.exe" 'exe'; Put "$rg\nvngx_dlss.dll" 'dlss'
    Assert 'capture refuses a game with no apply' (Throws { Save-CapturedPreset $rg } '*no completed apply*')
    $before = Tree $rg
    foreach ($t in @(
            @('ToggleKey', '0x7C', $true), @('ToggleKey', '0x7c', $true), @('ShortcutKey', '-1', $true),
            @('FGShortcutKey', 'auto', $true), @('FpsShortcutKey', '0xFE', $true)
            @('ToggleKey', '0x00', $false), @('ToggleKey', '0xFF', $false), @('ToggleKey', '124', $false),
            @('ToggleKey', 'F13', $false), @('ToggleKey', '0x100', $false)
            @('Enabled', 'True', $false), @('TransferStrength', 'abc', $false), @('SkinStructure', '-1.0', $true),
            @('Style', '-1', $false))) {
        Assert "value check: $($t[0])=$($t[1]) $(if ($t[2]) { 'passes' } else { 'refused' })" (
            [bool](Test-PresetValue $t[0] $t[1]) -ne $t[2]
        )
    }
    foreach ($t in @(
            @('Passes', '2', 'wilsjo2', $true), @('Pass2Style', '1', 'wilsjo2', $true),
            @('Pass3AutoMask', 'false', 'wilsjo2', $true), @('WorkingScale', '0.75', 'wilsjo2', $true)
            @('SkinColour', '0.5', 'wilsjo2', $true), # spellchecker:disable-line
            @('ResidualAcrossRR', 'true', 'wilsjo2', $true), @('ToggleKey', '0x7C', 'dagherbou', $true)
            @('Passes', '2', 'dagherbou', $false), @('WorkingScale', '0.75', 'dagherbou', $false),
            @('Passes', '1.5', 'wilsjo2', $false)
            @('DebugView', '1', 'wilsjo2', $false), @('ShowSkinMask', 'true', 'wilsjo2', $false),
            @('AutoCapture', 'false', 'wilsjo2', $false))) {
        Assert "per-build check: $($t[0])=$($t[1]) on $($t[2]) $(if ($t[3]) { 'passes' } else { 'refused' })" (
            [bool](Test-PresetValue $t[0] $t[1] -build $t[2]) -ne $t[3]
        )
    }
    Put "$tmp\presets\hk.json" '{"ini":[{"key":"ToggleKey","value":"F13"}]}'
    $script:Preset = 'hk'
    Assert 'hotkey that is not a VK code refused' (Throws { Install-Mod $rg } '*virtual-key code*')
    Put "$tmp\presets\dup.json" '{"ini":[{"key":"ShortcutKey","value":"0x7c"}]}'
    $script:Preset = 'dup'
    Assert 'a key bound to two actions across layers refused' (Throws {
            Install-Mod $rg
        } '*several actions*ToggleKey=0x7C (shipped-base)*')
    Put "$tmp\presets\ins.json" '{"ini":[{"key":"ToggleKey","value":"0x2D"}]}'
    $script:Preset = 'ins'
    Assert 'a hotkey on a default key the preset left unset is refused' (Throws {
            Install-Mod $rg
        } '*several actions*ToggleKey=0x2D (shipped) and `[Menu`] ShortcutKey=0x2D (default)*')
    Put "$tmp\data\presets\ins.json" '{"ini":[{"key":"ShortcutKey","value":"-1"}],"manual":[]}'
    Put "$tmp\presets\ins.json" '{"ini":[{"key":"ToggleKey","value":"0x2D"}],"manual":["stale step"]}'
    $ip = Get-Preset 'ins'
    Assert 'unbinding the default frees its key, and an empty local manual clears the shipped one' (
        $ip.manualSource -eq 'local' -and
        -not $ip.manual.Count
    )
    Put "$tmp\presets\bad.json" '{"ini":[{"key":"LogLevel","value":"0"}]}'
    $script:Preset = 'bad'
    Assert 'preset key off the allow-list refused' (Throws { Install-Mod $rg } '*not on the preset allow-list*')
    Put "$tmp\presets\cap.json" '{"ini":[{"key":"AutoCapture","value":"true"}]}'
    $script:Preset = 'cap'
    Assert 'AutoCapture=true in a preset refused' (Throws { Install-Mod $rg } '*AutoCapture is never settable*')
    Put "$tmp\presets\inj.json" '{"ini":[{"key":"Dx11Upscaler","value":"dlss_12\n[DlssNr]\nAutoCapture=true"}]}'
    $script:Preset = 'inj'
    Assert 'preset value carrying a newline refused' (Throws { Install-Mod $rg } '*plain token*')
    $script:Preset = '..\fx'
    Assert 'preset key with a path refused' (Throws { Install-Mod $rg } '*lowercase letters*')
    $script:Preset = $null
    Assert 'preset refusals write nothing' (
        (SameTree (Tree $rg) $before) -and
        -not (Test-Path -LiteralPath (StateDir $rg))
    )
    Put "$tmp\presets\w2.json" '{"ini":[{"key":"Passes","value":"2"},{"key":"Pass2Style","value":"1"}]}'
    $script:Preset = 'w2'
    Assert 'a wilsjo2-only preset key on another build refuses before any write' (
        (Throws { Install-Mod $rg } "*Passes (shipped layer)*only for -Build wilsjo2, not 'selftest'*") -and
        (SameTree (Tree $rg) $before) -and
        -not (Test-Path -LiteralPath (StateDir $rg))
    )
    $script:Build = 'wilsjo2'
    Ack $rg
    Install-Mod $rg | Out-Null
    Assert 'a wilsjo2-only preset key applies with -Build wilsjo2' (
        (IniVal "$rg\OptiScaler.ini" 'DlssNr' -key 'Passes') -eq '2' -and
        (IniVal "$rg\OptiScaler.ini" 'DlssNr' -key 'Pass2Style') -eq '1' -and
        (LoadJson "$(StateDir $rg)\manifest.json").build -eq 'wilsjo2'
    )
    Uninstall-Mod $rg | Out-Null
    Assert 'remove after a wilsjo2 apply is byte-exact' (SameTree (Tree $rg) $before)
    $script:Build = 'selftest'; $script:Preset = $null
}
