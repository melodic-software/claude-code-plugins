#Requires -Version 7

function Test-Discovery {
    param([string]$tmp)
    $sp = "$tmp\steam"; $l2 = "$tmp\lib2"
    $script:Reg['HKCU:\Software\Valve\Steam'] = @{ SteamPath = ($sp -replace '\\', '/') }
    Put "$sp\steamapps\libraryfolders.vdf" (
        "`"libraryfolders`"`n{`n`t`"0`"`n`t{`n`t`t`"path`"`t`t`"$($sp -replace '\\', '\\')`"`n`t}" +
        "`n`t`"1`"`n`t{`n`t`t`"path`"`t`t`"$($l2 -replace '\\', '\\')`"`n`t}`n}"
    )
    Put "$l2\steamapps\appmanifest_111.acf" (AppManifestText 111 "Tom Clancy`u{2019}s Ack Game" 'Ack Game')
    Put "$l2\steamapps\appmanifest_222.acf" (AppManifestText 222 'Clean Game' 'Clean Game')
    Put "$l2\steamapps\appmanifest_333.acf" (AppManifestText 333 'Listed Game' 'Listed')
    Put "$tmp\pd\Epic\EpicGamesLauncher\Data\Manifests\A1.item" (@{
            DisplayName = 'Epic Game'
            AppName = 'Ep'
            InstallLocation = "$tmp\epic\EpicGame"
        } |
            ConvertTo-Json)
    Put "$tmp\pd\Epic\UnrealEngineLauncher\LauncherInstalled.dat" (@{
            InstallationList = @(@{ AppName = 'EpicTwo'; InstallLocation = "$tmp\epic\Two" },
                @{ AppName = 'Ep'; InstallLocation = "$tmp\EPIC\EpicGame" })
        } |
            ConvertTo-Json -Depth 3)
    Put "$tmp\ea\EA SPORTS FC 26\__Installer\installerdata.xml" (
        '<DiPManifest><contentIDs><contentID>1</contentID></contentIDs></DiPManifest>'
    )
    Put "$tmp\pd\Origin\LocalContent\Old\OFB-1.mfst" (
        '?id=OFB-1&dipInstallPath=' +
        [uri]::EscapeDataString("$tmp\origin\Old Game\")
    )
    $un = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    $script:Reg["$un\Overwatch"] = @{
        DisplayName = 'Overwatch'
        InstallLocation = "$tmp\bnet\Overwatch"
        UninstallString = '"C:\Program Files (x86)\Battle.net\Battle.net.exe" --uid=prometheus'
    }
    $script:Reg["$un\Quoted"] = @{
        DisplayName = 'Quoted'
        InstallLocation = "`"$tmp\bnet\Quoted`""
        UninstallString = 'Battle.net.exe --uid=q'
    }
    $script:Reg["$un\Nameless"] = @{
        InstallLocation = "$tmp\bnet\Nameless Game"
        UninstallString = 'Battle.net.exe --uid=n'
    }
    $script:Reg["$un\Relative"] = @{
        DisplayName = 'Relative'
        InstallLocation = 'C:'
        UninstallString = 'Battle.net.exe --uid=r'
    }
    $script:Reg['HKLM:\SOFTWARE\WOW6432Node\ubisoft\Launcher\Installs\999'] = @{}
    $script:Reg["$un\Other"] = @{
        DisplayName = 'Other'
        InstallLocation = "$tmp\other"
        UninstallString = '"C:\Other\unins000.exe"'
    }
    $script:Reg['HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\0denied'] =
    [UnauthorizedAccessException]::new('fixture: access denied')
    # magic-id: allow GOG registry fixture game ID (https://learn.microsoft.com/en-us/windows/win32/sysinfo/registry)
    $script:Reg['HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\1207658924'] = @{
        gameName = 'The Witcher 3'
        path = "$tmp\gog\Witcher 3"
    }
    $script:Reg['HKLM:\SOFTWARE\WOW6432Node\ubisoft\Launcher\Installs\635'] = @{
        InstallDir = ("$tmp\ubi\Siege\" -replace '\\',
            '/')
    }
    $d1 = "$tmp\d1\"; $d2 = "$tmp\d2\"; $d3 = "$tmp\d3\"; $script:Drives = @($d1, $d2, $d3)
    New-Item -ItemType Directory -Force -Path $d3 | Out-Null
    [IO.File]::WriteAllBytes("$($d3).GamingRoot", [byte[]](
            @(0x52, 0x47, 0x42, 0x58) +
            [BitConverter]::GetBytes([uint32]0)
        ))
    $appx = {
        param($n)
        "<Package xmlns=`"http://schemas.microsoft.com/appx/manifest/foundation/" +
        "windows10`"><Properties><DisplayName>$n</DisplayName></Properties></Package>"
    }
    Put "$($d1)Games\Forza\Content\appxmanifest.xml" (& $appx 'Forza Fixture')
    [IO.File]::WriteAllBytes("$($d1).GamingRoot", [byte[]](
            @(0x52, 0x47, 0x42, 0x58) +
            [BitConverter]::GetBytes([uint32]1) +
            [Text.Encoding]::Unicode.GetBytes("Games`0")
        ))
    Put "$($d1)Program Files\ModifiableWindowsApps\Gears\appxmanifest.xml" (& $appx 'ms-resource:AppName')
    Put "$($d2).GamingRoot" 'garbage'
    Put "$($d2)XboxGames\Halo\appxmanifest.xml" (& $appx 'Halo Fixture')
    Put "$($d3)XboxGames\Zero\appxmanifest.xml" (& $appx 'Zero Fixture')
    foreach ($p in "$l2\steamapps\common\Ack Game", "$l2\steamapps\common\Clean Game",
        "$l2\steamapps\common\Listed", "$sp\steamapps\common\MainLib",
        "$tmp\epic\EpicGame", "$tmp\epic\Two", "$tmp\origin\Old Game", "$tmp\bnet\Overwatch", "$tmp\bnet\Quoted",
        "$tmp\bnet\Nameless Game", "$tmp\gog\Witcher 3", "$tmp\ubi\Siege") {
        New-Item -ItemType Directory -Force -Path $p | Out-Null
    }
    $script:Reg["$un\Gone"] = @{
        DisplayName = 'Gone Game'
        InstallLocation = "$tmp\bnet\Gone"
        UninstallString = 'Battle.net.exe --uid=g'
    }
    Put "$l2\steamapps\appmanifest_000.acf" 'locked'
    $lock = [IO.File]::Open("$l2\steamapps\appmanifest_000.acf", 'Open', 'Read', 'None')
    try { $found = Find-Game } finally { $lock.Dispose() }
    $has = {
        param($l, $nm, $d)
        [bool]@($found | Where-Object { $_.launcher -eq $l -and $_.name -eq $nm -and $_.installDir -eq $d }).Count
    }
    Assert 'discover Steam: registry, libraryfolders.vdf, appmanifest' (
        & $has 'Steam' "Tom Clancy`u{2019}s Ack Game" "$l2\steamapps\common\Ack Game"
    )
    Assert 'discover Epic: .item manifest' (& $has 'Epic Games Launcher' 'Epic Game' "$tmp\epic\EpicGame")
    Assert 'discover Epic: LauncherInstalled.dat' (& $has 'Epic Games Launcher' 'EpicTwo' "$tmp\epic\Two")
    Assert 'discover Epic: an install in both lists is listed once, with the .item name' (
        @($found |
                Where-Object {
                    $_.launcher -eq 'Epic Games Launcher' -and $_.installDir -eq "$tmp\epic\EpicGame"
                }).Count -eq 1 -and
        (& $has 'Epic Games Launcher' 'Epic Game' "$tmp\epic\EpicGame")
    )
    Assert 'discover EA app: installerdata.xml under an EA root' (
        & $has 'EA app' 'EA SPORTS FC 26' "$tmp\ea\EA SPORTS FC 26"
    )
    Assert 'discover Origin: .mfst dipInstallPath' (& $has 'Origin' 'Old Game' "$tmp\origin\Old Game")
    Assert 'discover Battle.net: Uninstall entries with --uid only' (
        (& $has 'Battle.net' 'Overwatch' "$tmp\bnet\Overwatch") -and
        -not @($found | Where-Object name -eq 'Other').Count
    )
    Assert 'discover: a record whose folder is gone is reported, not listed' (
        -not @($found | Where-Object name -eq 'Gone Game').Count -and
        @($script:Unchecked |
                Where-Object { $_ -like 'Battle.net: Gone Game is recorded at*does not exist' }).Count -eq 1
    )
    Assert 'discover: a record with no display name is named after its folder' (
        & $has 'Battle.net' 'Nameless Game' "$tmp\bnet\Nameless Game"
    )
    Assert 'discover: a quoted folder is unquoted; a drive-relative one is skipped' (
        (& $has 'Battle.net' 'Quoted' "$tmp\bnet\Quoted") -and
        -not @($found | Where-Object name -eq 'Relative').Count
    )
    Assert 'discover: a stale Ubisoft key does not stop the rest' (-not @($script:Unchecked |
                Where-Object { $_ -like 'Ubisoft*' }).Count)
    Assert 'discover GOG: GOG.com\Games registry' (& $has 'GOG Galaxy' 'The Witcher 3' "$tmp\gog\Witcher 3")
    Assert 'discover: a registry key that exists but cannot be read is reported' (@($script:Unchecked |
                Where-Object { $_ -like 'GOG Galaxy:*0denied unreadable*access denied' }).Count -eq 1)
    Assert 'discover Xbox: a .GamingRoot listing zero folders falls back to XboxGames' (
        (& $has 'Xbox app' 'Zero Fixture' "$($d3)XboxGames\Zero") -and
        @($script:Unchecked | Where-Object { $_ -like '*d3\.GamingRoot unreadable*out of range*' }).Count -eq 1
    )
    Assert 'discover: one unreadable record is reported and the next still loads' (@($script:Unchecked |
                Where-Object { $_ -like 'Steam:*appmanifest_000.acf unreadable*' }).Count -eq 1)
    Assert 'discover Ubisoft: InstallDir with forward slashes' (& $has 'Ubisoft Connect' 'Siege' "$tmp\ubi\Siege")
    Assert 'discover Xbox: .GamingRoot folder, manifest under Content' (
        & $has 'Xbox app' 'Forza Fixture' "$($d1)Games\Forza\Content"
    )
    Assert 'discover Xbox: ModifiableWindowsApps; an ms-resource name falls back to the folder' (
        & $has 'Xbox app' 'Gears' "$($d1)Program Files\ModifiableWindowsApps\Gears"
    )
    Assert 'discover Xbox: malformed .GamingRoot falls back to XboxGames and says so' (
        (& $has 'Xbox app' 'Halo Fixture' "$($d2)XboxGames\Halo") -and
        @($script:Unchecked | Where-Object { $_ -like '*d2\.GamingRoot unreadable*fell back*' }).Count -eq 1
    )
    Assert 'discover names what it cannot read (EA install list, Battle.net product.db)' (@($script:Unchecked |
                Where-Object { $_ -like 'EA app:*not read*' -or $_ -like 'Battle.net:*product.db*' }).Count -eq 2)
    Put "$sp\steamapps\appmanifest_777.acf" (AppManifestText 777 'Main Lib Game' 'MainLib')
    $vlock = [IO.File]::Open("$sp\steamapps\libraryfolders.vdf", 'Open', 'Read', 'None')
    try { $vf = Find-Game } finally { $vlock.Dispose() }
    Assert 'discover: a locked libraryfolders.vdf is reported and the main library still scans' (
        @($script:Unchecked | Where-Object { $_ -like 'Steam:*libraryfolders.vdf*unreadable*' }).Count -eq 1 -and
        @($vf | Where-Object name -eq 'Main Lib Game').Count -eq 1 -and
        -not @($vf | Where-Object name -eq 'Clean Game').Count
    )
    $lockSteam = LockDirectory "$l2\steamapps"
    $od = "$tmp\pd\Origin\LocalContent\Denied"; Put "$od\x.mfst" '?id=x'
    $lockOd = LockDirectory $od
    try { $null = Find-Game }
    finally { $lockSteam.Dispose(); $lockOd.Dispose() }
    Assert 'discover: a library that cannot be listed is reported' (@($script:Unchecked |
                Where-Object { $_ -like 'Steam: *lib2\steamapps unreadable*' }).Count -eq 1)
    $denied = @($script:Unchecked | Where-Object { $_ -like 'Origin: *LocalContent\Denied unreadable*' })
    Assert 'discover: a nested folder that cannot be listed is reported, and the rest still loads' ($denied.Count -eq 1)
    Put "$tmp\rc\a\nvngx_dlssnr.dll" 'held'; Put "$tmp\rc\b\nvngx_dlssnr.dll" 'fakemodel'; Put "$tmp\rc\c\x.txt" 'x'
    $dlock = [IO.File]::Open("$tmp\rc\a\nvngx_dlssnr.dll", 'Open', 'Read', 'None')
    $lockRc = LockDirectory "$tmp\rc\c"
    try { $script:ScanRoots = @("$tmp\rc"); $rc = (Get-Discovery) | ConvertFrom-Json }
    finally { $dlock.Dispose(); $lockRc.Dispose(); $script:ScanRoots = $null }
    Assert 'discover: a game subfolder the runtime scan cannot list is reported' (@($rc.unchecked |
                Where-Object { $_ -like 'runtime scan:*rc\c*unreadable*' }).Count -eq 1)
    Assert 'discover: an unreadable runtime candidate fails alone and the next is still reported' (
        @($rc.runtimeCandidates | Where-Object { -not $_.passes -and $_.reason -like 'unreadable*' }).Count -eq 1 -and
        @($rc.runtimeCandidates | Where-Object passes).Count -eq 1
    )
    try { $script:ScanRoots = @("$tmp\rc\c, $tmp\rc\b"); $rj = (Get-Discovery) | ConvertFrom-Json }
    finally { $script:ScanRoots = $null }
    Assert 'discover: scan roots joined into one string are each scanned' (
        "$($rj.runtimeCandidates.path)" -eq "$tmp\rc\b\nvngx_dlssnr.dll"
    )
    $dj = (Get-Discovery) | ConvertFrom-Json
    Assert 'discover verb prints every launcher' (@($dj.games.launcher | Sort-Object -Unique).Count -eq 8)
}
