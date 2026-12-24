#Requires -Version 7

function Test-ApplyAndRemove {
    param([string]$tmp)
    $w = "$tmp\w\x\y"
    $g = "$w\g\Win64"
    Put "$g\game.exe" 'exe'; Put "$g\data\pak.bin" 'pak'; Put "$g\dbghelp.dll" 'stock'; Put "$g\nvngx_dlss.dll" 'dlss'
    New-Item -ItemType Directory -Force -Path "$g\OptiScalerProfiles" | Out-Null
    $script:DataDir = "$g\state"
    Assert 'data_dir inside the game dir refuses' (Throws { Install-Mod $g } '*inside*')
    $script:DataDir = "$tmp\data"
    Assert 'data_dir refusal writes nothing' (-not (Test-Path -LiteralPath "$g\state"))
    Ack $g
    Install-Mod $g | Out-Null
    $sd = StateDir $g
    Assert 'apply with no prior snapshot snapshots first' (Test-Path -LiteralPath "$sd\snapshot.json")
    Assert 'state lands under DataDir' (
        $sd.StartsWith("$tmp\data\state\") -and
        (Test-Path -LiteralPath "$sd\manifest.json")
    )
    Assert 'nothing written under the script dir' (-not (Get-ChildItem -LiteralPath $PSScriptRoot -Directory))
    Assert 'no pending.json after success' (-not (Test-Path -LiteralPath "$sd\pending.json"))
    Assert 'manifest records the build tag from .provisioned.json' (
        (LoadJson "$sd\manifest.json").tag -eq 'vtest' -and
        (LoadJson "$sd\manifest.json").buildSha256 -eq 'AA'
    )
    $gm = LoadJson "$sd\manifest.json"
    Assert 'pin state: a manifest on its build''s pin is current' (
        (Get-PinState $gm) -like '*selftest vtest, the current pin'
    )
    $BuildPins['selftest'].Tag = 'vnext'
    Assert 'pin state: a manifest off its build''s pin is reported, in assess too' (
        ((Get-PinState $gm) -like (
            'installed build differs from the current pin: selftest vtest (AA) installed, ' +
            'vnext (AA) pinned*'
        )) -and
        (((Get-Assessment $g) | ConvertFrom-Json).installedBuild -like 'installed build differs from the current pin*')
    )
    $pv = { param($tag, $sha) Get-PinState ([pscustomobject]@{ build = 'selftest'; tag = $tag; buildSha256 = $sha }) }
    $BuildPins['selftest'] = @{ Tag = 'v0.9.0'; Sha256 = 'CC' }
    Assert 'pin state: a lower version tag is older than the current pin' (
        (& $pv 'v0.8.3' 'AA') -like (
            'installed build is older than the current pin: selftest v0.8.3 (AA) installed, v0.9.0 ' +
            '(CC) pinned*'
        )
    )
    Assert 'pin state: a higher version tag is newer, never older' (
        (& $pv 'v0.10.1' 'AA') -like 'installed build is newer than the current pin*'
    )
    Assert 'pin state: the same tag with another hash only differs' (
        (& $pv 'v0.9.0' 'AA') -like 'installed build differs from the current pin*(AA) installed*(CC) pinned*'
    )
    $BuildPins['selftest'] = @{ Tag = 'vtest'; Sha256 = 'AA' }
    Assert 'pin state: an empty tag (before 0.5.0) is unknown' ((Get-PinState ([pscustomobject]@{
                    build = 'wilsjo2'
                    tag = ''
                })) -like '*unknown, re-apply to record')
    $gi = "$g\OptiScaler.ini"
    Assert 'proxy dxgi.dll placed' (Test-Path -LiteralPath "$g\dxgi.dll")
    Assert 'model nvngx_dlssnr.dll placed' (Test-Path -LiteralPath "$g\nvngx_dlssnr.dll")
    Assert 'subdir file copied' (Test-Path -LiteralPath "$g\OptiScaler\plugin.dll")
    Assert '[DlssNr] Enabled=true' ((IniVal $gi 'DlssNr' -key 'Enabled') -eq 'true')
    Assert '[Upscalers] Enabled still auto' ((IniVal $gi 'Upscalers' -key 'Enabled') -eq 'auto')
    Assert '[DlssNr] AutoCapture=false' ((IniVal $gi 'DlssNr' -key 'AutoCapture') -eq 'false')
    Assert '[Log] LogToFile=true' ((IniVal $gi 'Log' -key 'LogToFile') -eq 'true')
    Assert '[Log] LogLevel=2' ((IniVal $gi 'Log' -key 'LogLevel') -eq '2')
    Assert '[Hotfix] RestoreComputeSignature=true' ((IniVal $gi 'Hotfix' -key 'RestoreComputeSignature') -eq 'true')
    $untouched = IniVal $gi 'Hotfix' -key 'RestoreGraphicSignature'
    Assert 'no preset: RestoreGraphicSignature untouched' ($untouched -eq 'auto')
    $by = [IO.File]::ReadAllBytes($gi)
    Assert 'BOM preserved' ($by[0] -eq 0xEF -and $by[1] -eq 0xBB -and $by[2] -eq 0xBF)
    $raw = [Text.Encoding]::UTF8.GetString($by)
    Assert 'CRLF preserved' (($raw -match "`r`n") -and ($raw -notmatch "(?<!`r)`n"))

    foreach ($b in 'OptiScaler.log', 'OptiScaler.asi', 'dlssnr-capture\x.png', 'OptiScalerProfiles\p.ini') {
        Put "$g\$b" 'by'
        Assert "byproduct: $b" (@((Get-Stat $g).Added |
                    Where-Object { $_.Path -eq $b -and $_.Kind -eq 'byproduct' }).Count -eq 1)
    }
    $s = Get-Stat $g
    Assert 'no unknown added files' (@($s.Added | Where-Object Kind -eq 'unknown').Count -eq 0)
    Assert 'status clean after apply' (-not $s.Bad)
    Add-Content -LiteralPath $gi -Value 'Saved=1'
    Assert 'OptiScaler.ini drift is expected, not bad' (-not (Get-Stat $g).Bad)
    Put "$g\dxgi.dll" 'tampered'
    Assert 'changed manifest file is bad' ((Get-Stat $g).Bad)
    Put "$g\dxgi.dll" 'fakeproxy'

    Assert 're-apply fails: already applied' (Throws { Install-Mod $g } '*already applied*')
    $sj = Get-Content -LiteralPath "$sd\snapshot.json" -Raw
    ($sj | ConvertFrom-Json | ForEach-Object { $_.gameDir = 'X:\elsewhere'; $_ } | ConvertTo-Json -Depth 4) |
        Set-Content -LiteralPath "$sd\snapshot.json"
    Assert 'recorded gameDir mismatch refuses' (Throws { Get-Stat $g } '*refusing*')
    Set-Content -LiteralPath "$sd\snapshot.json" -Value $sj -NoNewline

    Uninstall-Mod $g | Out-Null
    $snap = @{}; foreach ($e in @((Get-Snapshot $g).files)) { $snap[$e.Path] = @{ Sha256 = $e.Sha256 } }
    Assert 'tree restored byte-identical to snapshot' (SameTree (Tree $g) $snap)
    Assert 'mod dirs removed' (
        -not (Test-Path -LiteralPath "$g\OptiScaler") -and
        -not (Test-Path -LiteralPath "$g\dlssnr-capture")
    )
    Assert 'pre-existing empty mod dir kept' (Test-Path -LiteralPath "$g\OptiScalerProfiles" -PathType Container)
    Assert 'manifest deleted, snapshot kept' (
        -not (Test-Path -LiteralPath "$sd\manifest.json") -and
        (Test-Path -LiteralPath "$sd\snapshot.json")
    )
}
