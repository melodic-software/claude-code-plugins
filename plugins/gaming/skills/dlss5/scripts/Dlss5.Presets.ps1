#Requires -Version 7

$PresetKeys = @{
    Dx11Upscaler = @{ Section = 'Upscalers'; Type = 'token' }
    RestoreComputeSignature = @{ Section = 'Hotfix'; Type = 'bool' }
    RestoreGraphicSignature = @{ Section = 'Hotfix'; Type = 'bool' }
    ShortcutKey = @{ Section = 'Menu'; Type = 'vk' }; FpsShortcutKey = @{ Section = 'Menu'; Type = 'vk' }
    FpsCycleShortcutKey = @{ Section = 'Menu'; Type = 'vk' }; FGShortcutKey = @{ Section = 'Menu'; Type = 'vk' }
}
$NrKeys = @{
    vk     = @('ToggleKey')
    bool   = 'Enabled', 'AutoMask'
    number = 'TransferStrength', 'ColourStrength', # spellchecker:disable-line
    'WhitePointScale', 'MaxRatio', 'Intensity', 'LocalStructure', 'LocalTone', 'SkinStructure'
    uint   = 'Preset', 'Style'
}
$W2Keys = @{
    bool   = 'SkinProtection', 'SkinToneEnabled', 'RunBeforeSR', 'FinishedPicture', 'HdrTransfer', 'DeferredDLSS',
    'ResidualAcrossRR', 'Pass2AutoMask', 'Pass3AutoMask'
    number = 'SkinDetail', 'SkinColour', 'EnvironmentDetail', 'EnvironmentColour', # spellchecker:disable-line
    'ResidualAcrossRRBlend', 'WorkingScale', 'Pass2Intensity', 'Pass2LocalStructure', 'Pass2LocalTone',
    'Pass2SkinStructure', 'Pass3Intensity', 'Pass3LocalStructure', 'Pass3LocalTone',
    'Pass3SkinStructure'
    uint   = 'Passes', 'PrivateUpscaler', 'Pass2Preset', 'Pass2Style', 'Pass3Preset', 'Pass3Style'
}
foreach ($t in $NrKeys.Keys) { foreach ($k in $NrKeys[$t]) { $PresetKeys[$k] = @{ Section = 'DlssNr'; Type = $t } } }
foreach ($t in $W2Keys.Keys) {
    foreach ($k in $W2Keys[$t]) { $PresetKeys[$k] = @{ Section = 'DlssNr'; Type = $t; Builds = @('wilsjo2') } }
}
$HotkeyDefaults = [ordered]@{
    ShortcutKey = '0x2D'
    FpsShortcutKey = '0x21'
    FpsCycleShortcutKey = '0x22'
    FGShortcutKey = '0x23'
    ToggleKey = '-1'
}
$PresetTypes = @{
    token = '\A[A-Za-z0-9_.]+\z'; bool = '\A(true|false|auto)\z'; number = '\A(auto|-?\d+(\.\d+)?)\z'
    uint = '\A(auto|\d+)\z'; vk = '\A(auto|-1|0x[0-9A-Fa-f]{1,2})\z'
}
$script:PresetDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\presets'))

function Test-PresetValue {
    param($key, $value, $build)
    if ($key -eq 'AutoCapture') { return 'AutoCapture is never settable by a preset' }
    if ("$key" -cnotin $PresetKeys.Keys) {
        return "'$key' is not on the preset allow-list ($(($PresetKeys.Keys | Sort-Object) -join ', '))"
    }
    $b = $PresetKeys[$key].Builds
    if ($build -and $b -and $build -notin $b) {
        return "'$key' is on the preset allow-list only for -Build $($b -join ', '), not '$build'"
    }
    $t = $PresetKeys[$key].Type
    $want = @{
        token = 'a plain token (letters, digits, _ and .)'
        bool = 'true, false or auto'
        number = 'a number or auto'
        uint = 'a whole number or auto'
        vk = 'a virtual-key code 0x01 to 0xFE, -1 (unbound) or auto'
    }[$t]
    if ("$value" -cnotmatch $PresetTypes[$t] -or
        ("$value" -like '0x*' -and [Convert]::ToInt32("$value".Substring(2), 16) -notin 1..254)) {
        return "value for $key must be ${want}: '$value'"
    }
}
function Read-PresetFile {
    param($p)
    $j = LoadJson $p
    foreach ($e in @($j.ini)) { if ($e -and ($err = Test-PresetValue $e.key $e.value)) { throw "preset ${p}: $err" } }
    if ($j.proxy -and $j.proxy -notin $ProxyNames) {
        throw "preset $p proxy '$($j.proxy)' is not one of $($ProxyNames -join ', ')"
    }
    $j
}
function Get-PresetLayer {
    param($key)
    if ($key -and $key -cnotmatch '\A[a-z0-9-]+\z') {
        throw "preset key must be lowercase letters, digits and hyphens: '$key'"
    }
    $local = Join-Path $script:DataDir 'presets'
    $files = [ordered]@{
        'shipped-base' = Join-Path $script:PresetDir '_base.json'
        shipped = if ($key) { Join-Path $script:PresetDir "$key.json" }
        'local-base' = Join-Path $local '_base.json'; local = if ($key) { Join-Path $local "$key.json" }
    }
    foreach ($src in $files.Keys) {
        $f = $files[$src]
        if ($f -and (Test-Path -LiteralPath $f -PathType Leaf)) {
            [pscustomobject]@{ source = $src; file = $f; json = Read-PresetFile $f }
        }
    }
}
function Merge-Preset {
    param($key, $layers)
    if (-not $layers) { return }
    $p = [ordered]@{
        key = if ($key) { $key }
        title = $null
        proxy = $null
        ini = @()
        manual = @()
        manualSource = $null
        sources = @()
        recheck = $null
        from = @()
    }
    $ini = Merge-Ini $layers
    foreach ($l in $layers) {
        $j = $l.json
        foreach ($f in 'title', 'proxy', 'recheck') { if ($null -ne $j.$f) { $p[$f] = $j.$f } }
        if ($null -ne $j.manual) { $p.manual = @($j.manual | Where-Object { $_ }); $p.manualSource = $l.source }
        $p.sources += @($j.sources | Where-Object { $_ })
        $p.from += "$($l.source) $($l.file)"
    }
    $p.ini = @($ini.Values)
    $dup = Get-HotkeyDup $ini
    if ($dup) { throw "preset binds one key to several actions: $(Format-HotkeyDup $dup)" }
    [pscustomobject]$p
}
function Merge-Ini {
    param($layers)
    $ini = [ordered]@{}
    foreach ($l in $layers) {
        foreach ($e in @($l.json.ini)) {
            if ($e) {
                $ini["$($e.key)"] = [pscustomobject]@{
                    section = $PresetKeys["$($e.key)"].Section
                    key = "$($e.key)"
                    value = "$($e.value)"
                    why = $e.why
                    source = $l.source
                }
            }
        }
    }
    $ini
}
function Get-HotkeyBinding {
    param($ini, $key)
    $e = $ini[$key]
    if ($e -and $e.value -ne 'auto') { $e } else { @{ value = $HotkeyDefaults[$key]; source = 'default' } }
}
function Get-HotkeyDup {
    param($ini)
    $eff = foreach ($k in $HotkeyDefaults.Keys) {
        $e = Get-HotkeyBinding $ini $k
        if ($e.value -like '0x*') {
            [pscustomobject]@{
                key = $k
                code = [Convert]::ToInt32($e.value.Substring(2), 16)
                text = "[$($PresetKeys[$k].Section)] $k=$($e.value) ($($e.source))"
            }
        }
    }
    @($eff | Group-Object code | Where-Object Count -gt 1)
}
function Format-HotkeyDup {
    param($dup)
    ($dup | ForEach-Object { ($_.Group.text | Sort-Object) -join ' and ' }) -join '; '
}
function Get-Preset {
    param($key)
    $layers = @(Get-PresetLayer $key)
    if ($key -and -not @($layers | Where-Object source -in 'shipped', 'local').Count) {
        throw "no preset '$key': neither $(Join-Path $script:PresetDir "$key.json") nor " +
        "$(Join-Path $script:DataDir "presets\$key.json") exists"
    }
    Merge-Preset $key $layers
}
function Find-Preset {
    param($root, $app = (SteamAppId $root))
    foreach ($d in (Join-Path $script:DataDir 'presets'), $script:PresetDir) {
        foreach ($f in Get-ChildItem -LiteralPath $d -Filter '*.json' -File -ErrorAction SilentlyContinue) {
            $m = (LoadJson $f.FullName).match
            if (($app -and "$($m.steamAppId)" -eq $app) -or
                @(@($m.exe) | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) })) {
                return $f.BaseName
            }
        }
    }
}

function Edit-Ini {
    param($path, $edits)
    $b = [IO.File]::ReadAllBytes($path)
    $hadBom = $b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF
    $lines = [IO.File]::ReadAllText($path) -split "`n"
    $sec = ''; $seen = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[([^\]]+)\]') { $sec = $Matches[1]; continue }
        foreach ($e in $edits) {
            if ($e.Section -eq $sec -and $lines[$i] -match "^\s*$($e.Key)\s*=") {
                $lines[$i] = $lines[$i] -replace "^(\s*$($e.Key)\s*=)[^\r]*", "`${1}$($e.Value)"
                $seen["$($e.Section)/$($e.Key)"] = $true
                break
            }
        }
    }
    foreach ($e in $edits) {
        if ($seen["$($e.Section)/$($e.Key)"]) { continue }
        if ($e.Key -eq 'AutoCapture') {
            throw "ini key not found: [$($e.Section)] AutoCapture; refusing to leave frame capture on"
        }
        if ($e.Required) {
            throw "ini key not found: [$($e.Section)] $($e.Key); the preset cannot be applied to this build"
        }
        Write-Warning "ini key not found, not set: [$($e.Section)] $($e.Key)=$($e.Value)"
    }
    [IO.File]::WriteAllText($path, ($lines -join "`n"), [Text.UTF8Encoding]::new($hadBom))
}
function Read-Ini {
    param($path)
    $v = @{}; $sec = ''
    foreach ($l in ([IO.File]::ReadAllText($path) -split "`n")) {
        if ($l -match '^\s*\[([^\]]+)\]') { $sec = $Matches[1]; continue }
        if ($l -match '^\s*([^;#=\s][^=]*?)\s*=\s*(.*?)\s*$') { $v["$sec/$($Matches[1])"] = $Matches[2] }
    }
    $v
}
function NormVal {
    param($v)
    $v = "$v".Trim(); $d = 0.0
    if ($v -match '\A0x([0-9a-f]{1,8})\z') { return [string][Convert]::ToInt64($Matches[1], 16) }
    if ([double]::TryParse($v, 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return [string]$d }
    $v
}
