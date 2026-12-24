#Requires -Version 7

$ModelHash = 'E16BCF15E16E13F527491CDF7845B2FE6521A738D8F7C9C721866A8496E1FC8E'
$MinRuntimeVersion = [version]'310.8.0.0'
$BuildFiles = @{
    dagherbou = @('OptiScaler.dll', 'OptiScaler.ini', 'OptiScaler', 'Licenses', 'nvngx.dll_dlssnr.dll')
    wilsjo2   = @('OptiScaler.dll', 'OptiScaler.ini', 'OptiScaler', 'Licenses')
}
$BuildPins = @{
    dagherbou = @{
        Tag = 'v0.2.0-patch1'; Asset = 'OptiScaler-DLSSNR-v0.2.0-onimusha-fix.zip'
        Url = 'https://github.com/Dagherbou/OptiScaler_DLSSNR/releases/download/v0.2.0-patch1/OptiScaler-DLSSNR-v0.2.0-onimusha-fix.zip'
        Sha256 = '5DB547216FA8A7DBD8AB0A193DA1E3BCE0EA4BD71F91189AFA4ED2EDE8BB9561'
    }
    wilsjo2   = @{
        Tag = 'v0.8.3'; Asset = 'OptiScaler-NR-v0.8.3.zip'
        Url = 'https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/releases/download/v0.8.3/OptiScaler-NR-v0.8.3.zip'
        Sha256 = '3F2D26FB136D964A394BF50896D082156173153A2A55B88E1995277B4DABE3C8'
    }
}
function BuildDir($build) { Join-Path $script:DataDir "builds\$build" }
function Load-BuildMarker($build) { LoadJson (Join-Path (BuildDir $build) '.provisioned.json') }
function Test-Runtime($path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @{ Ok = $false; Reason = "missing: $path" } }
    $h = FileSha256 $path
    if ($h -eq $script:ModelHash) { return @{ Ok = $true; Hash = $h; Known = $true } }
    $sig = Get-AuthenticodeSignature -LiteralPath $path
    $ver = FileVer $path
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'CN=NVIDIA Corporation' -or -not $ver -or $ver -lt $MinRuntimeVersion) {
        return @{ Ok = $false; Hash = $h; Reason = "unknown hash $h without a valid NVIDIA signature at $MinRuntimeVersion or later" }
    }
    if (-not $AllowUnknownRuntime) {
        return @{ Ok = $false; Hash = $h; Reason = "unknown hash $h (NVIDIA-signed, version $ver); pass -AllowUnknownRuntime to accept it" }
    }
    @{ Ok = $true; Hash = $h; Known = $false }
}

function Get-StockIni($mj, [switch]$Strict) {
    if ($Strict -and (-not $mj.tag -or -not $mj.buildSha256)) { throw "this manifest predates recorded build tags, so the stock ini it was applied from is unknown; remove and re-apply to use reset. Nothing was written" }
    $stock = Join-Path $script:DataDir "builds\$($mj.build)\OptiScaler.ini"
    if (-not (Test-Path -LiteralPath $stock -PathType Leaf)) { throw "missing stock ini $stock (run /gaming:setup apply). Nothing was written" }
    $m = LoadJson (Join-Path $script:DataDir "builds\$($mj.build)\.provisioned.json")
    if (($mj.tag -and $m.tag -ne $mj.tag) -or ($mj.buildSha256 -and $m.sha256 -ne $mj.buildSha256)) {
        throw "the $($mj.build) build is now '$($m.tag)' ($($m.sha256)), but this game was applied from '$($mj.tag)' ($($mj.buildSha256)), so its stock ini no longer matches. Nothing was written"
    }
    $stock
}

function TagVer($tag) { $v = $null; if ([version]::TryParse(($tag -replace '^v' -replace '-.*$'), [ref]$v)) { $v } }

function Get-PinState($mj) {
    $pin = $BuildPins["$($mj.build)"]
    if (-not $mj.tag -or -not $mj.buildSha256) { return "installed build: $($mj.build), tag unknown, re-apply to record" }
    if (-not $pin) { return "installed build: $($mj.build) $($mj.tag), which this plugin version no longer pins" }
    if ($mj.tag -eq $pin.Tag -and $mj.buildSha256 -eq $pin.Sha256) { return "installed build: $($mj.build) $($mj.tag), the current pin" }
    $a = TagVer $mj.tag; $b = TagVer $pin.Tag
    $ok = $a -and $b -and $a -ne $b
    $what = "$($mj.build) $($mj.tag) ($($mj.buildSha256)) installed, $($pin.Tag) ($($pin.Sha256)) pinned"
    if ($ok -and $a -lt $b) { "installed build is older than the current pin: $what. Update steps: reference/upstream-watch.md" }
    elseif ($ok) { "installed build is newer than the current pin: $what. This plugin version is older than the one that applied it" }
    else { "installed build differs from the current pin: $what. Check the pin history before re-applying" }
}

function Install-Build($build, $zip, $pin) {
    $h = FileSha256 $zip
    if ($h -ne $pin.Sha256) { throw "hash mismatch for $($pin.Asset): got $h, expected $($pin.Sha256); nothing extracted" }
    $allow = $BuildFiles[$build]
    $dest = BuildDir $build
    $stage = "$dest.staging"
    Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $a = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($e in $a.Entries) {
            $rel = $e.FullName -replace '/', '\'
            if (-not $e.Name -or ($rel -split '\\')[0] -notin $allow) { continue }
            $to = [IO.Path]::GetFullPath((Join-Path $stage $rel))
            if (-not $to.StartsWith("$stage\")) { throw "zip entry escapes the build dir: $($e.FullName)" }
            New-ParentDir $to
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to)
        }
    } catch { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue; throw }
    finally { $a.Dispose() }
    $missing = @($allow | Where-Object { -not (Test-Path -LiteralPath (Join-Path $stage $_)) })
    if ($missing) { Remove-Item -LiteralPath $stage -Recurse -Force; throw "zip lacks allow-listed entries: $($missing -join ', ')" }
    SaveJson (Join-Path $stage '.provisioned.json') ([pscustomobject]@{ tag = $pin.Tag; asset = $pin.Asset; url = $pin.Url; sha256 = $h; provisioned = (Get-Date).ToString('o') })
    if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction Stop }
    Move-Item -LiteralPath $stage -Destination $dest
    "provisioned $build ($($pin.Tag)) -> $dest"
}
function Do-ProvisionBuild($build) {
    $pin = $BuildPins[$build]
    if (-not $pin) { throw "unknown build '$build' (have: $($BuildPins.Keys -join ', '))" }
    $marker = Load-BuildMarker $build
    if ($marker -and $marker.sha256 -eq $pin.Sha256) { return "already provisioned: $build ($($pin.Tag))" }
    $zip = TempFile '.zip'
    try {
        Invoke-WebRequest -Uri $pin.Url -OutFile $zip
        Install-Build $build $zip $pin
    } finally { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue }
}

function Get-InstallDirs($games) { @($games | ForEach-Object installDir | Sort-Object -Unique) }
function Find-RuntimeCandidates($roots) {
    $script:ScanGaps = @()
    @($roots | Where-Object { Test-Path -LiteralPath $_ -PathType Container } | ForEach-Object {
            $err = $null
            Get-ChildItem -LiteralPath $_ -Recurse -Filter 'nvngx_dlssnr.dll' -File -Force -ErrorAction SilentlyContinue -ErrorVariable err
            foreach ($x in $err) { $script:ScanGaps += "runtime scan: $(ErrorPath $x '') unreadable: $($x.Exception.Message)" }
        } | Sort-Object FullName -Unique)
}
function Place-Runtime($file, $kind, $from) {
    $dest = Join-Path $script:DataDir 'runtime\nvngx_dlssnr.dll'
    New-ParentDir $dest
    Copy-Item -LiteralPath $file -Destination $dest -Force
    $rt = Test-Runtime $dest
    SaveJson (Join-Path $script:DataDir 'runtime\.provisioned.json') ([pscustomobject]@{ source = $kind; from = $from; sha256 = $rt.Hash; known = $rt.Known; provisioned = (Get-Date).ToString('o') })
    "runtime placed from $kind ($from) -> $dest"
}
function Do-ProvisionRuntime {
    $rt = Test-Runtime $script:RuntimeDll
    if ($rt.Ok) { return "runtime ok: $($script:RuntimeDll)" }
    if ($script:RuntimeDllConfigured) { throw "configured runtime_dll refused: $($rt.Reason). Fix or unset runtime_dll." }
    $cands = Find-RuntimeCandidates @($script:ScanRoots ?? (Get-InstallDirs @(Find-Games)))
    $notes = @($script:ScanGaps)
    $ok = @()
    foreach ($c in $cands) {
        $t = try { Test-Runtime $c.FullName } catch { @{ Ok = $false; Reason = "unreadable: $($_.Exception.Message)" } }
        if ($t.Ok) { $ok += [pscustomobject]@{ Path = $c.FullName; Known = $t.Known; Version = (FileVer $c.FullName) ?? [version]'0.0' } }
        else { $notes += "scan candidate refused: $($c.FullName): $($t.Reason)" }
    }
    $best = $ok | Sort-Object @{ e = { -not $_.Known } }, @{ e = { $_.Version }; Descending = $true } | Select-Object -First 1
    if ($best) { return Place-Runtime $best.Path 'local scan' $best.Path }
    $src = Resolve-Source $script:RuntimeSource
    if ($src) {
        if ($src -notmatch '^https://') {
            $t = Test-Runtime $src
            if ($t.Ok) { return Place-Runtime $src 'runtime_source' $src }
            $notes += "runtime_source refused: $($t.Reason)"
        } else {
            $tmp = TempFile '.dll'
            try {
                Invoke-WebRequest -Uri $src -OutFile $tmp
                $t = Test-Runtime $tmp
                if ($t.Ok) { return Place-Runtime $tmp 'runtime_source' $src }
                $notes += "runtime_source refused: $($t.Reason)"
            } catch { $notes += "runtime_source download failed ($src): $($_.Exception.Message)" }
            finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        }
    }
    $msg = @('no DLSS 5 runtime found. Remedies:'
        '  1. set runtime_dll to your own nvngx_dlssnr.dll'
        '  2. install a DLSS 5 title (it ships data\streamline\nvngx_dlssnr.dll or similar), then rerun'
        '  3. set runtime_source to a copy you control (https:// URL or path)') + $notes
    throw ($msg -join "`n")
}
