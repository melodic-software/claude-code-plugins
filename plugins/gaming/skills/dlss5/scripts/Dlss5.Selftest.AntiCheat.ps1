#Requires -Version 7

function Test-AntiCheat {
    param([string]$tmp)
    $l2 = "$tmp\lib2"
    $wg = "$tmp\gog\Witcher 3\bin\x64"; Put "$wg\witcher3.exe" 'exe'; Put "$wg\nvngx_dlss.dll" 'dlss'
    $wa = (Get-Assessment $wg) | ConvertFrom-Json
    Assert 'assess names the launcher and game from the GOG record; best case unknown' (
        $wa.launcher -eq 'GOG Galaxy' -and
        $wa.gameName -eq 'The Witcher 3' -and
        $wa.antiCheat.status -eq 'unknown' -and
        $wa.acknowledgementRequired
    )
    Assert 'assess reports discovery gaps (Battle.net product.db) apart from the anti-cheat block' (
        @($wa.discoveryGaps | Where-Object { $_ -like 'Battle.net:*product.db*' }).Count -eq 1 -and
        -not @($wa.antiCheat.unchecked | Where-Object { $_ -like 'Battle.net:*' }).Count
    )
    $eg = "$tmp\m\EgsGame\Binaries"; Put "$tmp\m\EgsGame\.egstore\x.manifest" 'm'; Put "$eg\g.exe" 'exe'
    Assert 'assess names Epic from the .egstore marker' (((Get-Assessment $eg) |
                ConvertFrom-Json).launcher -eq 'Epic Games Launcher')
    $bg = "$tmp\bnet\Overwatch\_retail_"; Put "$bg\Overwatch.exe" 'exe'
    $bn = (Get-Assessment $bg) | ConvertFrom-Json
    Assert 'Battle.net title is a signal citing EULA 1.C.i and 1.C.ii' (
        $bn.launcher -eq 'Battle.net' -and
        $bn.antiCheat.status -eq 'signals' -and
        @($bn.antiCheat.signals | Where-Object { $_ -like '*EULA sections 1.C.i and 1.C.ii*' }).Count -eq 1
    )
    $fc = "$tmp\ea\EA SPORTS FC 26"; Put "$fc\FC26.exe" 'exe'
    $fa = (Get-Assessment $fc) | ConvertFrom-Json
    Assert 'AWACY match by name ignores the trademark glyph' (
        $fa.launcher -eq 'EA app' -and
        $fa.antiCheat.status -eq 'signals' -and
        @($fa.antiCheat.signals |
                Where-Object {
                    $_ -like 'AreWeAntiCheatYet (commit aaaaaaa) lists EA SPORTS FC*26: EA anticheat'
                }).Count -eq 1
    )
    $lg = "$l2\steamapps\common\Listed"; Put "$lg\l.exe" 'exe'
    $script:SteamPages['333'] = '<div class="apphub_AppName">Listed Game</div>'
    Assert 'AWACY match by Steam app id' (@(((Get-Assessment $lg) | ConvertFrom-Json).antiCheat.signals |
                Where-Object { $_ -like '*lists Listed Game: Easy Anti-Cheat' }).Count -eq 1)

    $script:SteamPages['111'] = '<div class="apphub_AppName">Tom Clancy&#8217;s Ack Game</div><div ' +
    'class="anticheat_section ' +
    'DRM_notice"><div class="anticheat_name">Easy Anti-Cheat</div></div>'
    $ag = "$l2\steamapps\common\Ack Game\bin"; Put "$ag\ack.exe" 'exe'; Put "$ag\nvngx_dlss.dll" 'dlss'
    $lock = [IO.File]::Open("$l2\steamapps\appmanifest_000.acf", 'Open', 'Read', 'None')
    try {
        Assert 'Steam app id lookup skips another game''s locked manifest' ((SteamAppId $ag) -eq '111')
    } finally {
        $lock.Dispose()
    }
    $aa = (Get-Assessment $ag) | ConvertFrom-Json
    Assert 'Steam store anti-cheat section is a signal' (
        $aa.launcher -eq 'Steam' -and
        $aa.steamAppId -eq '111' -and
        $aa.antiCheat.steam.storeName -eq "Tom Clancy`u{2019}s Ack Game" -and
        @($aa.antiCheat.signals |
                Where-Object { $_ -eq 'Steam store page discloses anti-cheat: Easy Anti-Cheat' }).Count -eq 1
    )
    $before = Tree $ag
    $script:AcceptAntiCheatRisk = $null
    Assert 'ack required: a signal refuses without an acknowledgement' (Throws {
            Install-Mod $ag
        } "*anti-cheat status 'signals'*-AcceptAntiCheatRisk*")
    AcknowledgeAs 'Ack Game' $aa.antiCheat.reviewId
    Assert 'ack mismatched: another name refuses' (Throws { Install-Mod $ag } '*does not match the game name*')
    $script:AcceptAntiCheatRisk = "tom clancy's ack game"; $script:AntiCheatReviewId = 'stale'
    Assert 'ack with a stale review id refuses' (Throws { Install-Mod $ag } '*changed since the review*')
    $script:AntiCheatReviewId = $aa.antiCheat.reviewId
    $script:AcceptAntiCheatRisk = "tom clancy's ack game"; $script:AntiCheatResearch = ' '
    Assert 'ack without research refuses' (Throws { Install-Mod $ag } '*-AntiCheatResearch*')
    $script:AntiCheatResearch = 'No ban reports found'; $script:AntiCheatSources = @('http://insecure.example')
    Assert 'ack without an https source refuses' (Throws { Install-Mod $ag } '*-AntiCheatSources*')
    Assert 'ack refusals write nothing' (
        (SameTree (Tree $ag) $before) -and
        -not (Test-Path -LiteralPath (StateDir $ag))
    )
    $script:AntiCheatSources = @('https://example.com/r, https://example.com/s')
    Install-Mod $ag | Out-Null
    $am = LoadJson "$(StateDir $ag)\manifest.json"
    Assert 'ack accepted: manifest records the typed name, research, sources, date, signals and AWACY commit' (
        $am.acknowledgement.typed -eq "tom clancy's ack game" -and
        $am.acknowledgement.research -eq 'No ban reports found' -and
        "$($am.acknowledgement.sources)" -eq 'https://example.com/r https://example.com/s' -and
        $am.acknowledgement.date -and
        $am.antiCheat.status -eq 'signals' -and
        $am.antiCheat.awacy.commit -eq $script:AwacySha -and
        $am.launcher.launcher -eq 'Steam'
    )
    Uninstall-Mod $ag | Out-Null
    Assert 'remove after an acknowledged apply is byte-exact' (
        (SameTree (Tree $ag) $before) -and
        -not (Test-Path -LiteralPath "$(StateDir $ag)\manifest.json")
    )

    $script:SteamPages['222'] = '<div class="apphub_AppName">Clean Game</div>'
    $cg = "$l2\steamapps\common\Clean Game"; Put "$cg\clean.exe" 'exe'; Put "$cg\nvngx_dlss.dll" 'dlss'
    $cga = (Get-Assessment $cg) | ConvertFrom-Json
    Assert 'Steam with nothing disclosed anywhere: none-disclosed, no acknowledgement, caveat stated' (
        $cga.antiCheat.status -eq 'none-disclosed' -and
        -not $cga.acknowledgementRequired -and
        $cga.antiCheat.note -like '*not proof of no anti-cheat*'
    )
    New-Item -ItemType Directory -Force -Path "$cg\locked" | Out-Null
    $lockCg = LockDirectory "$cg\locked"
    try {
        $cgl = (Get-Assessment $cg) | ConvertFrom-Json
    } finally {
        $lockCg.Dispose(); Remove-Item -LiteralPath "$cg\locked" -Force
    }
    Assert 'a game folder the on-disk scan cannot list makes the status unknown' (
        $cgl.antiCheat.status -eq 'unknown' -and
        @($cgl.antiCheat.unchecked | Where-Object { $_ -like 'on-disk scan:*locked*unreadable*' }).Count -eq 1
    )
    $script:SteamPages['444'] = '<div class="apphub_AppName">Unlisted Game</div>'
    Put "$l2\steamapps\appmanifest_444.acf" (AppManifestText 444 'Unlisted Game' 'Unlisted')
    $ul = "$l2\steamapps\common\Unlisted"; Put "$ul\u.exe" 'exe'
    $ula = (Get-Assessment $ul) | ConvertFrom-Json
    Assert 'Steam with a clean page but no AWACY entry is unknown, not none-disclosed' (
        $ula.antiCheat.status -eq 'unknown' -and
        @($ula.antiCheat.unchecked | Where-Object { $_ -like '*no entry for Steam app id 444*' }).Count -eq 1
    )
    $script:AwacyGames = $script:AwacyGames.TrimEnd(']') +
    ',{"name":"Unlisted Game","anticheats":[],"storeIds":{"steam":"999"}}]'
    Assert 'a same-named AWACY entry under another app id leaves a Steam game unknown' (((Get-Assessment $ul) |
                ConvertFrom-Json).antiCheat.status -eq 'unknown')
    $script:SteamPages['222'] = '<div id="agecheck">'
    Assert 'Steam age gate is unknown, not none-disclosed' (((Get-Assessment $cg) |
                ConvertFrom-Json).antiCheat.status -eq 'unknown')
    $script:SteamPages['222'] = '<div class="apphub_AppName">Clean Game</div>'
    $ok = $script:HttpGet
    $script:HttpGet = {
        param($url, $headers)
        if ($url -like 'https://api.github.com/*') { throw 'offline' }; & $ok $url $headers
    }
    $ua = (Get-Assessment $cg) | ConvertFrom-Json
    Assert 'AWACY fetch failure: unknown, never none-disclosed' (
        $ua.antiCheat.status -eq 'unknown' -and
        $null -eq $ua.antiCheat.awacy.commit -and
        @($ua.antiCheat.unchecked | Where-Object { $_ -like 'AreWeAntiCheatYet: fetch failed*' }).Count -eq 1
    )
    $script:AcceptAntiCheatRisk = $null
    Assert 'AWACY fetch failure: apply refuses without an acknowledgement' (Throws {
            Install-Mod $cg
        } "*anti-cheat status 'unknown'*AreWeAntiCheatYet*")
    $script:HttpGet = $ok
    $ta = "$tmp\twinA\Twin\Win64"; $tb = "$tmp\twinB\Twin\Win64"
    foreach ($t in $ta, $tb) { Put "$t\twin.exe" 'exe'; Put "$t\nvngx_dlss.dll" 'dlss' }
    $taa = (Get-Assessment $ta) | ConvertFrom-Json
    AcknowledgeAs $taa.gameName $taa.antiCheat.reviewId
    Assert 'ack bound to the game: a same-named twin elsewhere refuses' (
        $taa.gameName -eq ((Get-Assessment $tb) | ConvertFrom-Json).gameName -and
        (Throws { Install-Mod $tb } '*changed since the review*') -and
        -not (Test-Path -LiteralPath (StateDir $tb))
    )
    AcknowledgeAs 'Clean Game' $ua.antiCheat.reviewId
    $script:SteamPages['222'] = '<div id="agecheck">'
    Assert 'ack bound to the review: a different unchecked source refuses' (Throws {
            Install-Mod $cg
        } '*changed since the review*Steam store page*')
    $script:SteamPages['222'] = '<div class="apphub_AppName">Clean Game</div><div class="anticheat_section"><div ' +
    'class="anticheat_name">BattlEye</div></div>'
    $before = Tree $cg
    Assert 'ack bound to the review: a signal found after it refuses and writes nothing' (
        (Throws { Install-Mod $cg } '*changed since the review*BattlEye*') -and
        (SameTree (Tree $cg) $before) -and
        -not (Test-Path -LiteralPath (StateDir $cg))
    )
    $script:SteamPages['222'] = '<div class="apphub_AppName">Clean Game</div>'
}
