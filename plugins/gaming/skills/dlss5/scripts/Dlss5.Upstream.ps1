#Requires -Version 7

$script:Gh = 'gh'; $script:Smi = 'nvidia-smi'
function Probe($item, $source, [scriptblock]$get) {
    try {
        $v = & $get
        if (-not $v) { throw 'no value returned' }
        [pscustomobject]@{ item = $item; found = $v; source = $source; checked = (Get-Date).ToString('o'); error = $null }
    } catch { [pscustomobject]@{ item = $item; found = $null; source = $source; checked = $null; error = $_.Exception.Message } }
}
function Tool($name) { if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { throw "$name not on PATH" }; $name }
function Get-DriverVersion { $smi = Tool $script:Smi; (& $smi --query-gpu=driver_version '--format=csv,noheader' | Select-Object -First 1).Trim() }
function GhApi($path, $jq) {
    $gh = Tool $script:Gh
    $o = & $gh api $path --jq $jq 2>&1
    if ($LASTEXITCODE) { throw "gh api $path failed: $($o | Select-Object -First 1)" }
    (@($o | Select-Object -First 5) -join '; ') -replace '[^A-Za-z0-9._+ ();=#:/-]', ''
}
$ForkRepos = @{ dagherbou = 'Dagherbou/OptiScaler_DLSSNR'; wilsjo2 = 'wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass' }
$NvDriverUrl = 'https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psid=131&pfid=1066&osID=135&languageCode=1033&beta=0&isWHQL=1&dltype=-1&dch=1&upCRD=0&qnf=0&sort1=1&numberOfResults=5'
function Get-PinAdvice {
    foreach ($k in $ForkRepos.Keys | Sort-Object) {
        try { $tag = GhApi "repos/$($ForkRepos[$k])/releases/latest" '.tag_name' } catch { continue }
        $new = TagVer $tag; $cur = TagVer $BuildPins[$k].Tag
        if ($new -and $cur -and $new -gt $cur) {
            "$k has a newer stable release $tag; the pin is $($BuildPins[$k].Tag). Nothing was changed: a pin change is a plugin release, so follow Updating a pin in reference/upstream-watch.md"
        }
    }
}
function Do-Refetch {
    $cp = Join-Path $script:DataDir 'cache\upstream.json'
    $prev = @{}; try { foreach ($i in @((LoadJson $cp).items)) { if ($i) { $prev[$i.item] = $i } } } catch { }
    $fmt = '"\(.tag_name)\(if .prerelease then " (prerelease)" else "" end)"'
    $rel = ".[] | $fmt"
    $items = @(
        foreach ($k in $ForkRepos.Keys | Sort-Object) { $r = $ForkRepos[$k]; Probe $r 'gh api releases' { GhApi "repos/$r/releases" $rel } }
        Probe 'renodx-dlss5' 'gh api releases' { GhApi 'repos/RankFTW/rhi-repo/releases?per_page=100' ('.[] | select(.tag_name | startswith("renodx-dlss5-")) | ' + $fmt) }
        Probe 'optiscaler/OptiScaler' 'gh api releases/latest' { GhApi 'repos/optiscaler/OptiScaler/releases/latest' '.tag_name' }
        foreach ($n in 1116, 1158) {
            Probe "OptiScaler PR #$n" 'gh api pulls' { GhApi "repos/optiscaler/OptiScaler/pulls/$n" '"\(.state) merged=\(.merged)"' }
        }
        Probe 'GeForce driver' 'nvidia-smi' { Get-DriverVersion }
        Probe 'GeForce driver (published)' 'NVIDIA driver lookup' {
            $d = ((& $script:HttpGet $NvDriverUrl) | ConvertFrom-Json).IDS.downloadInfo | Where-Object { $_.IsWHQL -in '1', 1, $true -and $_.IsBeta -in '0', 0, $false } | Select-Object -First 1
            if ($d.Version) { "$($d.Version) ($($d.ReleaseDateTime))" }
        }
        Probe 'Runtime DLL' 'file version' {
            if (-not (Test-Path -LiteralPath $script:RuntimeDll)) { throw "missing: $($script:RuntimeDll)" }
            $v = FileVer $script:RuntimeDll
            if (-not $v) { throw "no version resource: $($script:RuntimeDll)" }
            "$v"
        }
    ) | ForEach-Object {
        $p = $prev[$_.item]
        if ($_.error -and $p -and $p.found) { $_.found = $p.found; $_.checked = $p.checked }
        $_
    }
    $out = [pscustomobject]@{ checked = (Get-Date).ToString('o'); items = $items; pinAdvice = @(Get-PinAdvice) } | ConvertTo-Json -Depth 4
    New-ParentDir $cp
    Set-Content -LiteralPath $cp -Value $out -Encoding utf8
    $out
}

function Do-RefetchThrottled {
    try {
        $c = (LoadJson (Join-Path $script:DataDir 'cache\upstream.json')).checked
        if ($c -and ([datetime]$c) -gt (Get-Date).AddDays(-$StaleDays)) { return ([pscustomobject]@{ fresh = $true; checked = "$c" } | ConvertTo-Json -Compress) }
    } catch { }
    try { Do-Refetch } catch { [pscustomobject]@{ skipped = $true; error = $_.Exception.Message } | ConvertTo-Json -Compress }
}
