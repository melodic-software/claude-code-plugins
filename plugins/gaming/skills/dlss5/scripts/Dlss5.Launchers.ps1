#Requires -Version 7

$script:Reg = $null
$script:ProgramData = $env:ProgramData
$script:EaRoots = @(Join-Path $env:ProgramFiles 'EA Games')
$script:Drives = $null

function Acf { param($t, $key) if ($t -match "`"$key`"\s+`"([^`"]*)`"") { $Matches[1] } }
function SteamAcf {
    param($root)
    if ($root -notmatch '^(.*\\steamapps)\\common\\([^\\]+)') { return }
    $dir = $Matches[2]
    $library = @{ LiteralPath = $Matches[1]; Filter = 'appmanifest_*.acf'; ErrorAction = 'SilentlyContinue' }
    foreach ($acf in Get-ChildItem @library -File) {
        $t = try { Get-Content -LiteralPath $acf.FullName -Raw -Encoding utf8 } catch { continue }
        if ((Acf $t 'installdir') -eq $dir -and (Acf $t 'appid') -match '^\d+$') {
            return @{
                appid = (Acf $t 'appid')
                name = (Acf $t 'name')
                buildid = (Acf $t 'buildid')
                lastUpdated = (Acf $t 'LastUpdated')
            }
        }
    }
}
function SteamAppId { param($root) (SteamAcf $root).appid }
function Get-LauncherBuild {
    param($root)
    $a = SteamAcf $root
    if ($a.buildid) {
        [pscustomobject]@{ launcher = 'Steam'; appId = $a.appid; buildId = $a.buildid; lastUpdated = $a.lastUpdated }
    }
}

function Get-ReadError {
    param($err)
    foreach ($x in $err) { if ($x.Exception -isnot [Management.Automation.ItemNotFoundException]) { $x } }
}
function RegProps {
    param($key)
    if ($null -ne $script:Reg) { $v = $script:Reg[$key]; if ($v -is [Exception]) { throw $v }; return $v }
    $err = $null
    $p = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue -ErrorVariable err
    foreach ($x in Get-ReadError $err) { throw $x.Exception }
    if (-not $p) { return }
    $h = @{}
    foreach ($x in $p.PSObject.Properties) {
        if ($x.Name -notin 'PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider') { $h[$x.Name] = $x.Value }
    }
    $h
}
function RegKids {
    param($key)
    if ($null -ne $script:Reg) {
        return @($script:Reg.Keys |
                Where-Object { $_.StartsWith("$key\") -and $_.Substring($key.Length + 1) -notmatch '\\' } |
                Sort-Object)
    }
    $err = $null
    @(Get-ChildItem -LiteralPath $key -ErrorAction SilentlyContinue -ErrorVariable err |
            ForEach-Object { "$key\$($_.PSChildName)" })
    foreach ($x in Get-ReadError $err) {
        $script:Unchecked += "registry: $($x.TargetObject) unreadable: $($x.Exception.Message)"
    }
}
function Game {
    param($launcher, $name, $dir, $source)
    $dir = "$dir".Trim().Trim('"') -replace '/', '\'
    if (-not $dir -or $dir.Contains([char]0) -or -not [IO.Path]::IsPathFullyQualified($dir)) { return }
    $d = [IO.Path]::GetFullPath($dir)
    if ($d.Length -gt 3) { $d = $d.TrimEnd('\') }
    $n = "$name".Trim(); if (-not $n) { $n = Split-Path $d -Leaf }
    [pscustomobject]@{ launcher = $launcher; name = $n; installDir = $d; source = $source }
}
function Record {
    param($label, [scriptblock]$body)
    try { & $body } catch { $script:Unchecked += "${label} unreadable: $($_.Exception.Message)" }
}
function ErrorPath {
    param($err, $fallback)
    foreach ($named in @($err.TargetObject, $err.CategoryInfo.TargetName)) { if ("$named") { return "$named" } }
    $msg = "$($err.Exception.Message)"
    if ($msg -match "'([A-Za-z]:\\[^']+)'") { return $Matches[1] }
    if ($msg -match '"([A-Za-z]:\\[^"]+)"') { return $Matches[1] }
    return "$fallback"
}
function ListDir {
    param($label, $path, [hashtable]$opts = @{})
    $pattern = $opts.Filter ?? '*'; $o = @{} + $opts; $o.Remove('Filter')
    $err = $null
    Get-ChildItem -LiteralPath $path @o -Force -ErrorAction SilentlyContinue -ErrorVariable err |
        Where-Object Name -like $pattern
    foreach ($x in Get-ReadError $err) {
        $script:Unchecked += "${label}: $(ErrorPath $x $path) unreadable: $($x.Exception.Message)"
    }
}
function Find-SteamGame {
    $steam = (RegProps 'HKCU:\Software\Valve\Steam').SteamPath
    if (-not $steam) { $script:Unchecked += 'Steam: no SteamPath under HKCU\Software\Valve\Steam'; return }
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    $libs = @($steam)
    if (Test-Path -LiteralPath $vdf) {
        $libs += @(Record "Steam: $vdf (only the main library is scanned)" {
                [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"') |
                    ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' }
            })
    }
    foreach ($lib in @($libs | ForEach-Object { Join-Path ($_ -replace '/', '\') 'steamapps' } | Sort-Object -Unique)) {
        foreach ($acf in ListDir 'Steam' $lib -opts @{ Filter = 'appmanifest_*.acf'; File = $true }) {
            Record "Steam: $($acf.FullName)" {
                $t = Get-Content -LiteralPath $acf.FullName -Raw -Encoding utf8
                if ($i = Acf $t 'installdir') {
                    Game 'Steam' (Acf $t 'name') -dir (Join-Path $lib "common\$i") -source $acf.Name
                }
            }
        }
    }
}
function Find-EpicGame {
    $dir = (RegProps 'HKCU:\Software\Epic Games\EOS').ModSdkMetadataDir
    if (-not $dir) { $dir = Join-Path $script:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests' }
    $items = @(foreach ($f in ListDir 'Epic Games Launcher' $dir -opts @{ Filter = '*.item'; File = $true }) {
            Record "Epic Games Launcher: $($f.FullName)" {
                $j = LoadJson $f.FullName
                Game 'Epic Games Launcher' ($j.DisplayName ?? $j.AppName) -dir $j.InstallLocation -source $f.Name
            }
        })
    $items
    $dat = Join-Path $script:ProgramData 'Epic\UnrealEngineLauncher\LauncherInstalled.dat'
    Record "Epic Games Launcher: $dat" {
        foreach ($e in @((LoadJson $dat).InstallationList)) {
            if ($e) {
                Game 'Epic Games Launcher' $e.AppName -dir $e.InstallLocation -source 'LauncherInstalled.dat' |
                    Where-Object { $_.installDir -notin $items.installDir }
            }
        }
    }
}
function Find-EaGame {
    $script:Unchecked += "EA app: the encrypted install list is not read; scanned $(@($script:EaRoots) -join ', ') " +
    'for __Installer\installerdata.xml. An EA game elsewhere is recognized when assess is pointed at it'
    foreach ($r in @($script:EaRoots)) {
        foreach ($d in ListDir 'EA app' $r -opts @{ Directory = $true }) {
            Record "EA app: $($d.FullName)" {
                if (Test-Path -LiteralPath (Join-Path $d.FullName '__Installer\installerdata.xml')) {
                    Game 'EA app' $d.Name -dir $d.FullName -source '__Installer\installerdata.xml'
                }
            }
        }
    }
    $content = Join-Path $script:ProgramData 'Origin\LocalContent'
    foreach ($f in ListDir 'Origin' $content -opts @{ Recurse = $true; Filter = '*.mfst'; File = $true }) {
        Record "Origin: $($f.FullName)" {
            $q = [Web.HttpUtility]::ParseQueryString((Get-Content -LiteralPath $f.FullName -Raw).Trim().TrimStart('?'))
            $p = $q['dipInstallPath']
            if ($p) { Game 'Origin' (Split-Path $p.TrimEnd('\') -Leaf) -dir $p -source $f.Name }
        }
    }
}
function Find-BattleNetGame {
    $script:Unchecked += 'Battle.net: Uninstall registry entries only; product.db is not parsed, and the client ' +
    'writes no entry for some games'
    foreach ($u in 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall') {
        foreach ($k in RegKids $u) {
            Record "Battle.net: $k" {
                $p = RegProps $k
                if ("$($p.UninstallString)" -match 'Battle\.net.*--uid=') {
                    Game 'Battle.net' $p.DisplayName -dir $p.InstallLocation -source 'Uninstall registry'
                }
            }
        }
    }
}
function Find-GogGame {
    foreach ($k in RegKids 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games') {
        Record "GOG Galaxy: $k" {
            $p = RegProps $k; Game 'GOG Galaxy' $p.gameName -dir $p.path -source 'GOG.com\Games registry'
        }
    }
}
function Find-UbisoftGame {
    foreach ($u in 'HKLM:\SOFTWARE\WOW6432Node\ubisoft\Launcher\Installs', 'HKLM:\SOFTWARE\ubisoft\Launcher\Installs') {
        foreach ($k in RegKids $u) {
            Record "Ubisoft Connect: $k" {
                $d = "$((RegProps $k).InstallDir)" -replace '/', '\'
                if ($d.Trim()) {
                    $leaf = Split-Path $d.TrimEnd('\') -Leaf
                    Game 'Ubisoft Connect' $leaf -dir $d -source 'ubisoft\Launcher\Installs registry'
                }
            }
        }
    }
}
function Read-GamingRoot {
    param($path)
    $b = [IO.File]::ReadAllBytes($path)
    if ($b.Length -lt 8 -or [BitConverter]::ToUInt32($b, 0) -ne 0x58424752) { throw 'file magic does not match' }
    $n = [BitConverter]::ToUInt32($b, 4)
    if ($n -ge 255 -or $n -eq 0) { throw "folder count $n is out of range" }
    $names = @([Text.Encoding]::Unicode.GetString($b, 8, $b.Length - 8).Split([char]0) |
            Where-Object { $_ } |
            Select-Object -First $n)
    if ($names.Count -ne $n) { throw "expected $n folder names, read $($names.Count)" }
    $names | ForEach-Object { Join-Path (Split-Path $path -Parent) $_ }
}
function Find-XboxGame {
    $drives = $script:Drives ?? @([IO.DriveInfo]::GetDrives() |
            Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } |
            ForEach-Object { $_.RootDirectory.FullName })
    foreach ($d in $drives) {
        $roots = @()
        $gr = Join-Path $d '.GamingRoot'
        $parsed = $false
        if (Test-Path -LiteralPath $gr -PathType Leaf) {
            try { $roots += Read-GamingRoot $gr; $parsed = $true }
            catch {
                $script:Unchecked += "Xbox app: $gr unreadable ($($_.Exception.Message)); fell back to " +
                "$(Join-Path $d 'XboxGames')"
            }
        }
        if (-not $parsed) { $roots += Join-Path $d 'XboxGames' }
        $roots += Join-Path $d 'Program Files\ModifiableWindowsApps'
        foreach ($r in $roots) {
            foreach ($g in ListDir 'Xbox app' $r -opts @{ Directory = $true }) {
                Record "Xbox app: $($g.FullName)" {
                    $m = @((Join-Path $g.FullName 'appxmanifest.xml'),
                        (Join-Path $g.FullName 'Content\appxmanifest.xml')) |
                        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
                        Select-Object -First 1
                    if ($m) {
                        $n = try {
                            "$(([xml](Get-Content -LiteralPath $m -Raw)).Package.Properties.DisplayName)"
                        } catch {
                            ''
                        }
                        if (-not $n -or $n -like 'ms-resource:*') { $n = $g.Name }
                        Game 'Xbox app' $n -dir (Split-Path $m -Parent) -source 'appxmanifest.xml'
                    }
                }
            }
        }
    }
}
function Find-Game {
    $script:Unchecked = @()
    $all = @(foreach ($f in 'Find-SteamGame', 'Find-EpicGame', 'Find-EaGame', 'Find-BattleNetGame', 'Find-GogGame',
            'Find-UbisoftGame', 'Find-XboxGame') {
            try { & $f } catch { $script:Unchecked += "$($f -replace '^Find-|Game$'): $($_.Exception.Message)" }
        })
    foreach ($g in $all) {
        if (Test-Path -LiteralPath $g.installDir -PathType Container) { $g }
        else { $script:Unchecked += "$($g.launcher): $($g.name) is recorded at $($g.installDir), which does not exist" }
    }
}
$GenericLeaves = @('Win64', 'x64', 'bin', 'Binaries', 'Retail', 'Content', 'Game')
function Get-Launcher {
    param($root)
    if ($root -match '\\WindowsApps(\\|$)') {
        return Game 'Xbox app' (Split-Path $root -Leaf) -dir $root -source 'WindowsApps path'
    }
    $hit = Find-Game |
        Where-Object { "$root\".StartsWith("$($_.installDir)\", 'OrdinalIgnoreCase') } |
        Sort-Object { $_.installDir.Length } -Descending |
        Select-Object -First 1
    if ($hit) { return $hit }
    for ($p = $root; $p -and $p.Length -gt 3; $p = Split-Path $p -Parent) {
        if ($p -match '\\steamapps\\common\\[^\\]+$') {
            return Game 'Steam' ((SteamAcf $p).name ?? (Split-Path $p -Leaf)) -dir $p -source 'steamapps\common path'
        }
        if (Test-Path -LiteralPath (Join-Path $p '.egstore') -PathType Container) {
            return Game 'Epic Games Launcher' (Split-Path $p -Leaf) -dir $p -source '.egstore'
        }
        if (Test-Path -LiteralPath (Join-Path $p '__Installer\installerdata.xml')) {
            return Game 'EA app' (Split-Path $p -Leaf) -dir $p -source '__Installer\installerdata.xml'
        }
        if (Get-ChildItem -LiteralPath $p -Filter 'goggame-*.info' -File -ErrorAction SilentlyContinue) {
            return Game 'GOG Galaxy' (Split-Path $p -Leaf) -dir $p -source 'goggame-*.info'
        }
        if (Test-Path -LiteralPath (Join-Path $p 'appxmanifest.xml')) {
            return Game 'Xbox app' (Split-Path $p -Leaf) -dir $p -source 'appxmanifest.xml'
        }
    }
    $p = Get-GameRoot $root
    while ((Split-Path $p -Leaf) -in $GenericLeaves -and (Split-Path $p -Parent).Length -gt 3) {
        $p = Split-Path $p -Parent
    }
    Game 'unknown' (Split-Path $p -Leaf) -dir $p -source 'no launcher record or marker'
}
