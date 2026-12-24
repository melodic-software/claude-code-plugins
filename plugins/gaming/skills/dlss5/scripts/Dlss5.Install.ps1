#Requires -Version 7

$ProxyNames = @('dxgi.dll', 'dbghelp.dll', 'winmm.dll', 'version.dll')
$Baseline = @(
    @{ Section = 'DlssNr'; Key = 'Enabled'; Value = 'true' }
    @{ Section = 'DlssNr'; Key = 'AutoCapture'; Value = 'false' }
    @{ Section = 'Log'; Key = 'LogToFile'; Value = 'true' }
    @{ Section = 'Log'; Key = 'LogLevel'; Value = '2' }
)
$script:FaultAfter = 0

function Save-Snapshot {
    param($root, $lb)
    $sp = Join-Path (StateDir $root) 'snapshot.json'
    $t = Tree $root
    SaveJson $sp ([pscustomobject]@{
            gameDir = $root; taken = (Get-Date).ToString('o'); launcherBuild = $lb
            dirs    = @($ModDirs | Where-Object { Test-Path -LiteralPath (Join-Path $root $_) -PathType Container })
            files   = @($t.Keys |
                    Sort-Object |
                    ForEach-Object { [pscustomobject]@{ Path = $_; Length = $t[$_].Length; Sha256 = $t[$_].Sha256 } })
        }) -depth 4
    "snapshot: $($t.Count) files -> $sp"
}

function Remove-EmptyModDir {
    [CmdletBinding(SupportsShouldProcess)]
    param($root, $snap)
    foreach ($d in $ModDirs) {
        $dp = Join-Path $root $d
        if (-not (Test-Path -LiteralPath $dp -PathType Container)) { continue }
        if ($snap.dirs -contains $d) { continue }
        if (Get-ChildItem -LiteralPath $dp -Recurse -File -Force) { continue }
        if ($PSCmdlet.ShouldProcess($dp)) { Remove-Item -LiteralPath $dp -Recurse -Force }
    }
}

function Install-Mod {
    param($root, $refreshing)
    $sd = StateDir $root
    if (-not $refreshing -and
        ((Test-Path -LiteralPath "$sd\manifest.json") -or (Test-Path -LiteralPath "$sd\pending.json"))) {
        throw 'already applied, run remove first'
    }
    $files = $BuildFiles[$Build]
    if (-not $files) { throw "unknown build '$Build' (have: $($BuildFiles.Keys -join ', '))" }
    if ($Proxy -notin $ProxyNames) { throw "unknown proxy '$Proxy' (have: $($ProxyNames -join ', '))" }

    if ($root -match '\\WindowsApps(\\|$)') { throw $WindowsApps }
    if (-not (Get-ChildItem -LiteralPath $root -Filter *.exe -File)) {
        throw "no *.exe in $root; pass the directory that holds the game executable"
    }
    if ((Get-Bitness @(Get-ExeFact $root)) -eq '32-bit') { throw $Pe32Only }
    $opts = [IO.EnumerationOptions]@{ RecurseSubdirectories = $true; IgnoreInaccessible = $true; AttributesToSkip = 0 }
    $n = @([IO.Directory]::EnumerateFiles($root, '*', $opts) | Select-Object -First (2001 + $refreshing.Count)).Count
    if ($n -gt 2000 + $refreshing.Count -and -not $Force) {
        throw "over 2000 files under $root; is this a game or library root rather than the exe directory? Pass " +
        '-Force only after the user confirms it is the exe directory'
    }
    if (-not (Find-Upscaler $root)) { throw $NoUpscaler }
    if ("$($script:DataDir)\".StartsWith("$root\", 'OrdinalIgnoreCase')) {
        throw "data_dir $($script:DataDir) is inside $root; state files would land in the tree the snapshot " +
        'restores. Move data_dir outside the game directory'
    }
    $pr = Get-Preset $Preset
    foreach ($e in @($pr.ini)) {
        if ($e -and ($err = Test-PresetValue $e.key $e.value -build $Build)) {
            throw "preset key $($e.key) ($($e.source) layer): $err. Remove it from that layer or apply another " +
            'build; nothing was changed'
        }
    }

    $src = BuildDir $Build
    $marker = Get-BuildMarker $Build; $tag = $marker.tag
    $plan = [Collections.ArrayList]::new()
    foreach ($item in $files) {
        $p = Join-Path $src $item
        if (-not (Test-Path -LiteralPath $p)) { throw "missing build file: $p (run /gaming:setup apply)" }
        if (Test-Path -LiteralPath $p -PathType Container) {
            foreach ($f in Get-ChildItem -LiteralPath $p -Recurse -File) {
                [void]$plan.Add(@{ From = $f.FullName; To = $f.FullName.Substring($src.Length + 1) })
            }
        } else {
            $to = if ($item -eq 'OptiScaler.dll') { $Proxy } else { $item }
            [void]$plan.Add(@{ From = $p; To = $to })
        }
    }
    [void]$plan.Add(@{ From = $script:RuntimeDll; To = 'nvngx_dlssnr.dll' })
    $hit = @($plan |
            Where-Object { $_.To -notin $refreshing -and (Test-Path -LiteralPath (Join-Path $root $_.To)) } |
            ForEach-Object { $_.To })
    if ($hit) { throw "destination collision, nothing copied: $($hit -join ', ')" }
    $rt = Test-Runtime $script:RuntimeDll
    if (-not $rt.Ok) { throw "runtime DLL refused: $($rt.Reason)" }
    $launch = Get-Launcher $root
    $acr = Get-AntiCheat $root $launch (SteamAppId $root)
    $ack = Assert-Acknowledged $acr $launch.name
    if ($refreshing) { return }
    $probe = Join-Path $root ('.dlss5-write-probe-' + [guid]::NewGuid().ToString('N'))
    try { [IO.File]::WriteAllBytes($probe, [byte[]]@()) }
    catch { throw "$root is not writable ($($_.Exception.Message)); nothing was changed" }
    finally { Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $probe) {
        throw "write probe $probe could not be removed; nothing was installed. Delete it, then rerun"
    }

    New-Item -ItemType Directory -Force -Path $sd | Out-Null
    $lb = Get-LauncherBuild $root
    Save-Snapshot $root $lb
    $added = @($plan | ForEach-Object { $_.To } | Sort-Object)
    $pp = Join-Path $sd 'pending.json'
    $done = [Collections.ArrayList]::new()
    $savePending = {
        SaveJson $pp ([pscustomobject]@{
                gameDir = $root
                build = $Build
                files = @($done | ForEach-Object { [pscustomobject]@{ Path = $_ } })
            }) -depth 4
    }
    & $savePending
    try {
        foreach ($e in $plan) {
            if ($script:FaultAfter -and $done.Count -ge $script:FaultAfter) { throw 'injected copy fault' }
            $d = Join-Path $root $e.To
            Initialize-ParentDir $d
            [void]$done.Add($e.To); & $savePending
            Copy-Item -LiteralPath $e.From -Destination $d
        }
        $wanted = @(
            $Baseline
            foreach ($e in @($pr.ini)) {
                if ($e) { @{ Section = $e.section; Key = $e.key; Value = $e.value; Required = $true } }
            }
            if ($RestoreComputeSignature) {
                @{ Section = 'Hotfix'; Key = 'RestoreComputeSignature'; Value = 'true' }
            }
        )
        $edits = [ordered]@{}
        foreach ($e in $wanted) { $edits["$($e.Section)/$($e.Key)"] = $e }
        Edit-Ini (Join-Path $root 'OptiScaler.ini') @($edits.Values)
    } catch {
        $copied = @($done | ForEach-Object { Join-Path $root $_ })
        $copied | ForEach-Object { Remove-Item -LiteralPath $_ -Force -ErrorAction SilentlyContinue }
        Remove-EmptyModDir $root (Get-Snapshot $root)
        if (-not ($copied | Where-Object { Test-Path -LiteralPath $_ })) { Remove-Item -LiteralPath $pp -Force }
        throw
    }

    $applied = @($edits.Values |
            ForEach-Object { [pscustomobject]@{ section = $_.Section; key = $_.Key; value = $_.Value } })
    $drv = try { Get-DriverVersion } catch { 'unknown' }
    SaveJson (Join-Path $sd 'manifest.json') ([pscustomobject]@{
            gameDir = $root
            build = $Build
            tag = $tag
            buildSha256 = $marker.sha256
            proxy = $Proxy
            applied = (Get-Date).ToString('o')
            driver = $drv
            launcher = $launch; launcherBuild = $lb; antiCheat = $acr; acknowledgement = $ack
            restoreComputeSignature = [bool]$RestoreComputeSignature
            iniEdits = $applied
            preset = $pr
            runtimeHash = $rt.Hash; runtimeKnown = $rt.Known
            files = @($added | ForEach-Object {
                    [pscustomobject]@{ Path = $_; Sha256 = FileSha256 (Join-Path $root $_) } })
        }) -depth 8
    Remove-Item -LiteralPath $pp -Force

    "applied $Build $tag (proxy $Proxy, driver $drv) -> $root"
    "launcher $($launch.launcher); anti-cheat $($acr.status)$(if ($ack) { "; risk acknowledged as '$($ack.typed)'" })"
    $added | ForEach-Object { "  + $_" }
    if ($pr.ini -or $pr.manual) {
        "preset $(if ($pr.key) { "$($pr.key) ($($pr.title))" } else { '(bases only)' }):"
        $pr.ini | ForEach-Object { "  ini [$($_.section)] $($_.key)=$($_.value)  ($($_.source))" }
        if ($pr.manual) { "  manual settings ($($pr.manualSource)):"; $pr.manual | ForEach-Object { "    - $_" } }
    }
}

function Get-Stat {
    param($root)
    $sn = Get-Snapshot $root
    if (-not $sn) { throw "no snapshot for $root; nothing has been applied here" }
    $snap = @{}; foreach ($e in @($sn.files)) { $snap[$e.Path] = $e.Sha256 }
    $mj = Get-Manifest $root
    $man = @{}; if ($mj) { foreach ($e in @($mj.files)) { $man[$e.Path] = $e.Sha256 } }
    $now = Tree $root
    $added = @(); $mod = @(); $rem = @(); $mMiss = @(); $mMod = @()
    foreach ($k in $now.Keys) {
        if ($snap.ContainsKey($k)) {
            if ($snap[$k] -ne $now[$k].Sha256) { $mod += $k }
        } else {
            $kind = if ($man.ContainsKey($k)) { 'manifest' } elseif (IsByproduct $k) { 'byproduct' } else { 'unknown' }
            $added += [pscustomobject]@{ Path = $k; Kind = $kind }
        }
    }
    foreach ($k in $snap.Keys) { if (-not $now.ContainsKey($k)) { $rem += $k } }
    foreach ($k in $man.Keys) {
        if (-not $now.ContainsKey($k)) { $mMiss += $k }
        elseif ($man[$k] -and $k -ne 'OptiScaler.ini' -and $man[$k] -ne $now[$k].Sha256) { $mMod += $k }
    }
    [pscustomobject]@{
        Added = @($added | Sort-Object Path); Modified = @($mod | Sort-Object); Removed = @($rem | Sort-Object)
        ManifestMissing = @($mMiss | Sort-Object); ManifestModified = @($mMod | Sort-Object)
        Pending = [bool]($mj -and -not $mj.applied)
        Bad = [bool]($mod.Count + $rem.Count + $mMiss.Count + $mMod.Count)
    }
}
function Show-Stat {
    param($s, [switch]$NoManifest)
    if ($s.Pending) { 'INTERRUPTED APPLY: pending.json present; run remove to roll it back' }
    "ADDED ($($s.Added.Count))"; $s.Added | ForEach-Object { "  $($_.Path)  [$($_.Kind)]" }
    "MODIFIED ($($s.Modified.Count))"; $s.Modified | ForEach-Object { "  $_" }
    "REMOVED ($($s.Removed.Count))"; $s.Removed | ForEach-Object { "  $_" }
    if (-not $NoManifest) {
        if ($s.ManifestMissing) {
            "MANIFEST FILES MISSING ($($s.ManifestMissing.Count))"; $s.ManifestMissing | ForEach-Object { "  $_" }
        }
        if ($s.ManifestModified) {
            "MANIFEST FILES CHANGED ($($s.ManifestModified.Count))"; $s.ManifestModified | ForEach-Object { "  $_" }
        }
    }
}

function Get-GameUpdate {
    param($root, $mj, $s)
    $was = $mj.launcherBuild; $now = Get-LauncherBuild $root
    if (-not $was.buildId -or -not $now.buildId -or $was.buildId -eq $now.buildId) { return }
    $drift = @($s.Modified) + @($s.Removed)
    $miss = $s.ManifestMissing.Count
    if (-not $drift.Count -or $s.ManifestModified.Count -or ($miss -and $miss -lt @($mj.files).Count)) { return }
    $seen = @("$($was.buildId)>$($now.buildId)") + @($drift | Sort-Object | ForEach-Object {
            $f = Join-Path $root $_
            "$_ $(if (Test-Path -LiteralPath $f -PathType Leaf) { FileSha256 $f } else { 'removed' })"
        })
    $token = ShortHash ($seen -join "`n") 12
    [pscustomobject]@{
        Token = $token
        Text  = "game updated by $($now.launcher) (build $($was.buildId) -> $($now.buildId)) since the apply: only " +
        'game files drifted, none of the mod''s. The manifest is kept. To remove the mod and apply it again ' +
        "on a fresh snapshot with the same build, proxy and preset, run remove -ConfirmRefresh $token once " +
        'the user has seen this drift and said yes'
    }
}
function Assert-Refresh {
    param($root, $mj, $gu)
    if (-not $mj.applied) {
        throw 'refusing refresh: an interrupted apply left pending.json; run remove without -ConfirmRefresh. ' +
        'Nothing was changed'
    }
    if (-not $gu) {
        throw 'refusing refresh: this is not a launcher game update (a recorded build that changed, with only game ' +
        'files drifted). Run remove, show the user the drift, and use -Finish only on their request. Nothing ' +
        'was changed'
    }
    if ($ConfirmRefresh -ne $gu.Token) {
        throw "refusing refresh: the drift changed since the user saw it (confirmed '$ConfirmRefresh', now " +
        "'$($gu.Token)'). Rerun status and show the new drift. Nothing was changed"
    }
    $script:Build = $mj.build
    $script:Proxy = $mj.proxy
    $script:Preset = $mj.preset.key
    $script:RestoreComputeSignature = [bool]$mj.restoreComputeSignature
    $src = BuildDir $Build
    $miss = @(@($BuildFiles[$Build]) + '.provisioned.json' |
            Where-Object { -not $_ -or -not (Test-Path -LiteralPath (Join-Path $src $_)) })
    if (-not $BuildFiles[$Build] -or $miss) {
        throw "refusing refresh: build $Build is not fully provisioned under $src (missing: $($miss -join ', ')); " +
        'run /gaming:setup apply. Nothing was changed'
    }
    try {
        Install-Mod $root @($mj.files.Path)
    } catch {
        throw "refusing refresh: $($_.Exception.Message). Nothing was changed"
    }
}

function Uninstall-Mod {
    param($root)
    $sd = StateDir $root
    $mj = Get-Manifest $root
    if (-not $mj) { throw "no manifest for $root, nothing to remove" }
    $s0 = Get-Stat $root
    $gu = Get-GameUpdate $root $mj -s $s0
    if ($ConfirmRefresh) { Assert-Refresh $root $mj -gu $gu }
    $del = @($mj.files | ForEach-Object Path) + @($s0.Added | Where-Object Kind -eq 'byproduct' | ForEach-Object Path)
    foreach ($p in $del) {
        $f = Join-Path $root $p
        if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force }
    }
    $unknown = @($s0.Added | Where-Object Kind -eq 'unknown' | ForEach-Object Path)
    if ($unknown) { 'kept (unknown, not ours):'; $unknown | ForEach-Object { "  ? $_" } }
    Remove-EmptyModDir $root (Get-Snapshot $root)
    $s = Get-Stat $root
    Show-Stat $s -NoManifest
    if (($s.Modified.Count -or $s.Removed.Count) -and -not $Finish -and -not $ConfirmRefresh) {
        if ($gu) { $gu.Text }
        else {
            $ln = $mj.launcher.launcher
            $fix = if ($ln -eq 'Steam') { 'Run Steam > Verify integrity of game files' }
            elseif ($ln -and $ln -ne 'unknown') { "Verify or repair the game's files in $ln" }
            else { "Verify or repair the game's files in the launcher it came from" }
            "$fix, then remove again (or remove -Finish to drop the manifest as is)"
        }
    } else {
        'manifest.json', 'pending.json' |
            ForEach-Object { Remove-Item -LiteralPath (Join-Path $sd $_) -Force -ErrorAction SilentlyContinue }
        'removed: manifest deleted, snapshot kept'
        if ($ConfirmRefresh) { Install-Mod $root }
    }
}
