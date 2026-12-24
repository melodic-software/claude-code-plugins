#Requires -Version 7

$AntiCheatTokens = @('EasyAntiCheat', 'EasyAntiCheat_EOS', 'BattlEye', 'BEService', 'ACE')
$AwacyRepo = 'AreWeAntiCheatYet/AreWeAntiCheatYet'
$SteamCookie = 'birthtime=0; wants_mature_content=1; lastagecheckage=1-0-1900'

function IsAntiCheatName {
    param($name)
    $b = [IO.Path]::GetFileNameWithoutExtension($name)
    foreach ($t in $AntiCheatTokens) { if ($b -eq $t -or $b -like "${t}_*" -or $b -like "${t}-*") { return $true } }
    $false
}
function Find-AntiCheat {
    param($root)
    $err = $null
    $steam = $root -match '^(.*\\steamapps\\common\\[^\\]+)'
    $top = if ($steam) { $Matches[1] } else { $root }
    $items = @(
        Get-ChildItem -LiteralPath $top -Recurse -Depth 4 -Force -ErrorAction SilentlyContinue -ErrorVariable err
        if (-not $steam) {
            $p = $root
            for ($i = 0; $i -lt 4; $i++) {
                $p = Split-Path $p -Parent
                if (-not $p -or $p.Length -le 3) { break }
                Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue -ErrorVariable +err
            }
        }
    )
    $script:AcScanGaps = @($err |
            ForEach-Object { "on-disk scan: $(ErrorPath $_ '') unreadable: $($_.Exception.Message)" })
    @($items | Where-Object { IsAntiCheatName $_.Name } | ForEach-Object FullName | Sort-Object -Unique)
}

function NormName { param($s) "$s".ToLowerInvariant() -replace '[^\p{L}\p{N}]', '' }
function Get-AntiCheat {
    param($root, $launch, $appId)
    $signals = @(Find-AntiCheat $root | ForEach-Object { "on disk: $_" })
    $unchecked = @($script:AcScanGaps)
    if ($launch.launcher -eq 'Battle.net') {
        $signals += 'Battle.net title: Blizzard EULA sections 1.C.i and 1.C.ii bar modifying the Platform and ' +
        'unauthorized software that changes its functionality (full text in reference/anticheat-posture.md)'
    }
    $aw = [ordered]@{ repo = $AwacyRepo; commit = $null; entries = @(); error = $null }
    try {
        $sha = ((& $script:HttpGet "https://api.github.com/repos/$AwacyRepo/commits/HEAD") | ConvertFrom-Json).sha
        if ("$sha" -notmatch '\A[0-9a-f]{40}\z') { throw 'no commit SHA in the GitHub response' }
        $all = (& $script:HttpGet "https://raw.githubusercontent.com/$AwacyRepo/$sha/games.json") | ConvertFrom-Json
        if (-not @($all).Count) { throw 'games.json is empty' }
        $aw.commit = $sha
        $awacy = "AreWeAntiCheatYet (commit $($sha.Substring(0, 7)))"
        $n = NormName $launch.name
        # AreWeAntiCheatYet status is Linux compatibility (Supported, Running, Broken ...), not presence.
        # https://areweanticheatyet.com/
        $aw.entries = @($all |
                Where-Object {
                    ($appId -and "$($_.storeIds.steam)" -eq $appId) -or ($n -and (NormName $_.name) -eq $n)
                } |
                ForEach-Object {
                    [pscustomobject]@{
                        name = $_.name
                        steam = "$($_.storeIds.steam)"
                        anticheats = @($_.anticheats | Where-Object { $_ })
                    }
                })
        if ($appId -and -not @($aw.entries | Where-Object steam -eq $appId)) {
            $unchecked += "${awacy}: no entry for Steam app id $appId, so this source is unknown"
        } elseif (-not $aw.entries) { $unchecked += "${awacy}: no entry for this title, so this source is unknown" }
        foreach ($e in $aw.entries) {
            if ($e.anticheats) { $signals += "$awacy lists $($e.name): $($e.anticheats -join ', ')" }
        }
    } catch {
        $aw.error = $_.Exception.Message
        $unchecked += "AreWeAntiCheatYet: fetch failed ($($aw.error)), so this source is unknown"
    }
    $st = $null
    if ($appId) {
        $st = [ordered]@{
            appId = $appId
            url = "https://store.steampowered.com/app/$appId/?l=english"
            storeName = $null
            anticheats = @()
            error = $null
        }
        try {
            $t = & $script:HttpGet $st.url @{ Cookie = $SteamCookie }
            if ($t -match 'agecheck') { throw 'the age gate came back instead of the store page' }
            if ($t -notmatch 'apphub_AppName">([^<]*)') { throw 'no store page for this app id' }
            $st.storeName = [Net.WebUtility]::HtmlDecode($Matches[1])
            if ($t -match 'anticheat_section') {
                $st.anticheats = @([regex]::Matches($t, 'class="anticheat_name"[^>]*>\s*([^<]+?)\s*<') |
                        ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups[1].Value) })
                $signals += 'Steam store page discloses anti-cheat: ' +
                "$(if ($st.anticheats) { $st.anticheats -join ', ' } else { '(section present, names unreadable)' })"
            }
        } catch { $st.error = $_.Exception.Message; $unchecked += "Steam store page: $($st.error)" }
    } elseif ($launch.launcher -eq 'Steam') {
        $unchecked += 'Steam: no appmanifest names this folder, so the store page was not read'
    } else {
        $unchecked += "$($launch.launcher): no first-party per-game anti-cheat disclosure exists for this launcher"
    }
    $status = if ($signals) { 'signals' } elseif ($unchecked) { 'unknown' } else { 'none-disclosed' }
    $fp = (
        @("game $($root.ToLowerInvariant()) $($launch.launcher) $appId", $status) +
        @($signals | ForEach-Object { $_ -replace ' \(commit [0-9a-f]{7}\)' } | Sort-Object) +
        @($unchecked |
                ForEach-Object { 'unchecked ' + (($_ -replace ' \(commit [0-9a-f]{7}\)') -split ':')[0] } |
                Sort-Object -Unique)
    ) -join "`n"
    [pscustomobject]@{
        status = $status; signals = $signals; unchecked = $unchecked
        reviewId = ShortHash $fp 12
        note = if ($status -eq 'none-disclosed') {
            'Steam requires disclosure of kernel-mode anti-cheat only; user-mode and server-side anti-cheat need ' +
            'not be disclosed. AreWeAntiCheatYet has an entry for the title listing no anti-cheat, and nothing ' +
            'matched on disk. This is not proof of no anti-cheat.'
        }
        awacy = [pscustomobject]$aw; steam = if ($st) { [pscustomobject]$st }
    }
}
function Assert-Acknowledged {
    param($acr, $name)
    if ($acr.status -eq 'none-disclosed') { return }
    $found = "anti-cheat status '$($acr.status)'. Signals: " +
    "$(if ($acr.signals) { $acr.signals -join '; ' } else { 'none' }). Not checked: " +
    "$(if ($acr.unchecked) { $acr.unchecked -join '; ' } else { 'none' })"
    if (-not $AcceptAntiCheatRisk) {
        throw "refusing: $found. Installing anyway is at the user's own risk and needs -AcceptAntiCheatRisk " +
        "'$name' with -AntiCheatResearch and -AntiCheatSources; nothing was changed"
    }
    if (-not (NormName $name) -or (NormName $AcceptAntiCheatRisk) -ne (NormName $name)) {
        throw "refusing: acknowledgement '$AcceptAntiCheatRisk' does not match the game name '$name'; nothing was " +
        'changed'
    }
    if ($AntiCheatReviewId -ne $acr.reviewId) {
        throw "refusing: the anti-cheat result changed since the review (reviewed '$AntiCheatReviewId', now " +
        "'$($acr.reviewId)'). $found. Rerun assess and the review; nothing was changed"
    }
    # pwsh -File passes an array parameter as one string.
    # https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_pwsh
    $src = @($AntiCheatSources -split ',\s*(?=https?://)' | ForEach-Object Trim | Where-Object { $_ })
    if (-not "$AntiCheatResearch".Trim() -or
        -not $src -or
        @($src | Where-Object { $_ -notmatch '^https://\S+$' }).Count) {
        throw 'refusing: an acknowledgement needs -AntiCheatResearch (the ban and block research summary) and ' +
        '-AntiCheatSources with one or more https:// URLs; nothing was changed'
    }
    [pscustomobject]@{
        typed = $AcceptAntiCheatRisk
        gameName = $name
        reviewId = $acr.reviewId
        date = (Get-Date).ToString('o')
        research = $AntiCheatResearch.Trim()
        sources = $src
    }
}
