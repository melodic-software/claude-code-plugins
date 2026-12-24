#Requires -Version 7

function Save-CapturedPreset {
    param($root)
    $mj = Get-Manifest $root
    if (-not $mj.applied) {
        throw "no completed apply for $root; capture reads a game the mod is applied to. Nothing was written"
    }
    $own = $mj.preset.key ?? (Find-Preset $root)
    if ($Preset -and $own -and $Preset -cne $own) {
        throw "this game's preset is '$own'; capture writes that one, not '$Preset'. Nothing was written"
    }
    $key = $own ?? $Preset
    if (-not $key) {
        throw 'no preset matches this game; pass -Preset <key> to name a new local preset. Nothing was written'
    }
    $layers = @(Get-PresetLayer $key)
    if (-not $own -and @($layers | Where-Object source -in 'shipped', 'local').Count) {
        throw "preset '$key' exists and does not match this game; pick another key. Nothing was written"
    }
    $stock = Get-StockIni $mj
    if (-not $mj.tag) {
        "note: this manifest predates recorded build tags; the diff assumes $($mj.build) is unchanged since the apply"
    }
    $want = Read-Ini $stock
    foreach ($e in @($mj.iniEdits)) { if ($e) { $want["$($e.section)/$($e.key)"] = $e.value } }
    $now = Read-Ini (Join-Path $root 'OptiScaler.ini')
    $old = @($layers | Where-Object source -eq 'local').json | Select-Object -First 1
    $ini = [ordered]@{}; foreach ($e in @($old.ini)) { if ($e) { $ini["$($e.key)"] = $e } }
    $oldIni = @{}; foreach ($k in $ini.Keys) { $oldIni[$k] = $ini[$k] }
    $took = [ordered]@{}; $left = @()
    foreach ($k in $now.Keys | Sort-Object) {
        $sec, $name = $k -split '/', 2
        $v = $now[$k]
        $allowed = $name -cin $PresetKeys.Keys -and $PresetKeys[$name].Section -ceq $sec
        if ($v -ceq $want[$k] -or
            (
                (NormVal $v) -ceq (NormVal $want[$k]) -and
                -not ($allowed -and (Test-PresetValue $name $v -build $mj.build))
            )) {
            continue
        }
        $err = if ($name -eq 'AutoCapture') {
            'never captured. Set it back to false: it writes frame captures into the game folder'
        } elseif ($PresetKeys[$name].Section -cne $sec) { 'not on the preset allow-list' }
        else { Test-PresetValue $name $v -build $mj.build }
        if ($err) { $left += "[$sec] $name=$v ($err)"; continue }
        $ini[$name] = [pscustomobject]@{
            key = $name
            value = $v
            why = "captured $(Get-Date -Format 'yyyy-MM-dd') from the overlay's Save Settings"
        }
        $took[$name] = "[$sec] $name=$v"
    }
    $lower = @($layers | Where-Object source -ne 'local')
    $cur = Merge-Ini $layers
    $lf = Join-Path $script:DataDir "presets\$key.json"
    $merged = {
        Merge-Ini (
            $lower +
            [pscustomobject]@{ source = 'local'; file = $lf; json = [pscustomobject]@{ ini = @($ini.Values) } }
        )
    }
    do {
        $hit = $false
        foreach ($grp in Get-HotkeyDup (& $merged)) {
            foreach ($h in @($grp.Group | Where-Object { $_.key -cin $took.Keys })) {
                $hit = $true
                $others = @($grp.Group | Where-Object key -cne $h.key | ForEach-Object text) -join ' and '
                $c = $cur[$h.key]
                $keeps = if ($c -and $c.value -ne 'auto') {
                    "$($c.value) ($($c.source))"
                } else {
                    "$($HotkeyDefaults[$h.key]) (default)"
                }
                $left += "$($took[$h.key]) (conflict: the game's ini binds the same key as $others; the preset keeps " +
                "$($h.key)=$keeps. Rebind one of them, then capture again)"
                if ($oldIni.Contains($h.key)) { $ini[$h.key] = $oldIni[$h.key] } else { $ini.Remove($h.key) }
                $took.Remove($h.key)
            }
        }
    } while ($hit)
    $dup = Get-HotkeyDup (& $merged)
    if ($dup) {
        "note: the preset layers already bind one key to several actions ($(Format-HotkeyDup $dup)); apply " +
        'refuses until one is rebound'
    }
    if (-not $took.Count) {
        'nothing captured: no allow-listed key differs from what apply wrote, or every one conflicts'
    } else {
        $j = if ($old) {
            $old
        } elseif (@($layers | Where-Object source -eq 'shipped').Count) {
            [pscustomobject]@{}
        } else {
            [pscustomobject]@{
                title = (Get-Launcher $root).name
                match = if ($app = SteamAppId $root) {
                    @{ steamAppId = $app }
                } else {
                    @{
                        exe = @(Get-ChildItem -LiteralPath $root -Filter *.exe -File |
                                Sort-Object Length -Descending |
                                Select-Object -First 1 |
                                ForEach-Object Name)
                    }
                }
            }
        }
        $j | Add-Member -Force -NotePropertyName ini -NotePropertyValue @($ini.Values)
        Initialize-ParentDir $lf
        SaveJson $lf $j -depth 6
        "captured $($took.Count) key(s) into local preset '$key' -> $lf"
        if ($j.match.exe) { "  matches on $($j.match.exe); check it is the game's executable" }
        $took.Values | ForEach-Object { "  $_" }
    }
    if ($left) { 'not captured:'; $left | ForEach-Object { "  $_" } }
}

function Restore-StockIni {
    param($root)
    $mj = Get-Manifest $root
    if (-not $mj.applied) {
        throw "no completed apply for $root; reset rewrites the OptiScaler.ini an apply installed. Nothing was written"
    }
    $own = @($mj.files | Where-Object { $_.Path -eq 'OptiScaler.ini' })
    if (-not $own) { throw 'the manifest does not own OptiScaler.ini; refusing to write it. Nothing was written' }
    $edits = @($mj.iniEdits |
            Where-Object { $_ } |
            ForEach-Object { @{ Section = $_.section; Key = $_.key; Value = $_.value; Required = $true } })
    if (-not $edits) {
        throw 'this manifest predates recorded ini edits; remove and re-apply to use reset. Nothing was written'
    }
    $stock = Get-StockIni $mj -Strict
    $gi = Join-Path $root 'OptiScaler.ini'
    $tmp = Join-Path (StateDir $root) 'reset.ini'
    try {
        Copy-Item -LiteralPath $stock -Destination $tmp -Force
        Edit-Ini $tmp $edits
        $hash = FileSha256 $tmp
        $giHash = if (Test-Path -LiteralPath $gi) { FileSha256 $gi }
        if ($giHash -eq $hash) {
            return 'OptiScaler.ini already matches the stock ini plus the recorded preset; nothing to reset'
        }
        $token = if ($giHash) { $giHash.Substring(0, 12).ToLowerInvariant() } else { 'absent' }
        if ($ConfirmReset -and $ConfirmReset -ne $token) {
            throw "OptiScaler.ini changed since the preview (previewed '$ConfirmReset', now '$token'); rerun reset " +
            'without -ConfirmReset and show the user the new list. Nothing was written'
        }
        $cur = if ($giHash) { Read-Ini $gi } else { @{} }
        $new = Read-Ini $tmp
        'reset discards these OptiScaler.ini values (now -> stock plus preset):'
        $diff = foreach ($k in @(@($cur.Keys) + @($new.Keys) | Sort-Object -Unique)) {
            if ($cur[$k] -cne $new[$k]) {
                $sec, $name = $k -split '/', 2
                "  [$sec] ${name}: $(if ($cur.ContainsKey($k)) { $cur[$k] } else { '(absent)' }) -> " +
                "$(if ($new.ContainsKey($k)) { $new[$k] } else { '(absent)' })"
            }
        }
        if ($diff) { $diff } else { '  (no value changes; comments or formatting only)' }
        if (-not $ConfirmReset) {
            return "nothing written: rerun with -ConfirmReset $token once the user has confirmed"
        }
        Copy-Item -LiteralPath $tmp -Destination $gi -Force
        $own[0].Sha256 = $hash
        $mj | Add-Member -Force -NotePropertyName reset -NotePropertyValue (Get-Date).ToString('o')
        SaveJson (Join-Path (StateDir $root) 'manifest.json') $mj -depth 8
        "reset: $gi rewritten to the stock $($mj.build) $($mj.tag) ini plus the recorded preset; manifest updated"
    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}
