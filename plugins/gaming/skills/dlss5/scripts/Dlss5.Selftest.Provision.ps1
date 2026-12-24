#Requires -Version 7

function Test-Provisioning {
    param([string]$tmp)
    $w = "$tmp\w\x\y"
    $script:RuntimeDll = "$tmp\other.dll"; Put $script:RuntimeDll 'unknown-runtime'
    Assert 'unknown-hash runtime refused' (Throws { Install-Mod "$w\f\Win64" } '*runtime DLL refused*')

    $aa = (Get-Assessment "$tmp\ac\a\b\c") | ConvertFrom-Json
    Assert 'assess reports on-disk anti-cheat as a signal needing acknowledgement' (
        $aa.antiCheat.status -eq 'signals' -and
        $aa.acknowledgementRequired -and
        @($aa.antiCheat.signals | Where-Object { $_ -like 'on disk:*EasyAntiCheat' }).Count -eq 1
    )
    $ca = (Get-Assessment "$w\c\Win64") | ConvertFrom-Json
    Assert 'assess lists dxgi.dll collision, not as a free proxy' (
        'dxgi.dll' -in $ca.proxyCollisions -and
        'dxgi.dll' -notin $ca.freeProxies
    )
    $np = "$w\noproxy\Win64"
    Put "$np\game.exe" 'exe'
    Put "$np\nvngx_dlss.dll" 'dlss'
    foreach ($x in $ProxyNames) { Put "$np\$x" 'own' }
    $npa = (Get-Assessment $np) | ConvertFrom-Json
    Assert 'assess: every proxy name taken is unknown with a reason' (
        $npa.verdict -eq 'unknown' -and
        @($npa.refusals | Where-Object { $_ -like 'no free proxy name*' }).Count -eq 1
    )
    $k = "$w\clean\Win64"; Put "$k\game.exe" 'exe'; Put "$k\nvngx_dlss.dll" 'dlss'
    $ka = (Get-Assessment $k) | ConvertFrom-Json
    Assert 'assess: clean fixture from no known launcher is eligible, anti-cheat unknown' (
        $ka.verdict -eq 'eligible' -and
        $ka.launcher -eq 'unknown' -and
        $ka.gameName -eq 'clean' -and
        $ka.antiCheat.status -eq 'unknown' -and
        $ka.acknowledgementRequired
    )
    Assert 'assess creates no state dir' (-not (Test-Path -LiteralPath (StateDir $k)))

    $zs = "$tmp\zipsrc"
    Put "$zs\OptiScaler.dll" 'p'
    Put "$zs\OptiScaler.ini" 'i'
    Put "$zs\OptiScaler\x.dll" 'x'
    Put "$zs\Licenses\L.txt" 'l'
    Put "$zs\setup_windows.bat" 'pause'; Put "$zs\README.md" 'r'; Put "$zs\docs\a.md" 'd'
    Compress-Archive -Path "$zs\*" -DestinationPath "$tmp\fx.zip"
    $pin = @{
        Tag = 't1'
        Asset = 'fx.zip'
        Url = 'local'
        Sha256 = (Get-FileHash -LiteralPath "$tmp\fx.zip" -Algorithm SHA256).Hash
    }
    Install-Build 'selftest' "$tmp\fx.zip" $pin | Out-Null
    $bd = "$tmp\data\builds\selftest"
    Assert 'provision extracts the allow-list' (
        (Test-Path -LiteralPath "$bd\OptiScaler\x.dll") -and
        (Test-Path -LiteralPath "$bd\Licenses\L.txt") -and
        (Test-Path -LiteralPath "$bd\OptiScaler.dll")
    )
    Assert 'provision skips setup_windows.bat' (
        -not (Test-Path -LiteralPath "$bd\setup_windows.bat") -and
        -not (Test-Path -LiteralPath "$bd\README.md") -and
        -not (Test-Path -LiteralPath "$bd\docs")
    )
    Assert 'provision marker names the verified hash' ((LoadJson "$bd\.provisioned.json").sha256 -eq $pin.Sha256)
    $BuildFiles['selftest2'] = $BuildFiles['selftest']
    Assert 'provision wrong hash throws' (Throws {
            Install-Build 'selftest2' "$tmp\fx.zip" @{ Asset = 'fx.zip'; Sha256 = '00' }
        } '*hash mismatch*')
    Assert 'provision wrong hash extracts nothing' (
        -not (Test-Path -LiteralPath "$tmp\data\builds\selftest2") -and
        -not (Test-Path -LiteralPath "$tmp\data\builds\selftest2.staging")
    )

    $script:RuntimeDll = "$tmp\data\runtime\nvngx_dlssnr.dll"
    $script:RuntimeDllConfigured = $false
    $script:RuntimeSource = $null
    $lib = "$tmp\lib\steamapps\common"; $script:ScanRoots = @($lib)
    Put "$lib\X\data\streamline\nvngx_dlssnr.dll" 'unsigned'
    Assert 'runtime scan refuses unsigned candidate' (Throws {
            Install-Runtime
        } '*scan candidate refused*X\data\streamline*')
    Assert 'refused candidate places nothing' (-not (Test-Path -LiteralPath $script:RuntimeDll))
    Put "$lib\Y\nvngx_dlssnr.dll" 'fakemodel'
    Install-Runtime | Out-Null
    Assert 'runtime scan places a known-hash candidate' (
        (Test-Runtime $script:RuntimeDll).Known -and
        (LoadJson "$tmp\data\runtime\.provisioned.json").source -eq 'local scan'
    )
    Remove-Item -LiteralPath "$tmp\data\runtime" -Recurse -Force
    $script:ScanRoots = @()
    Assert 'no scan roots and no source prints all three remedies' (Throws {
            Install-Runtime
        } '*runtime_dll*install a DLSS 5 title*runtime_source*')
    $script:RuntimeSource = 'https://example.com/nvngx_dlssnr.dll?token=x'
    Assert 'provision -Runtime refuses a query-string source before any fetch' (Throws {
            Install-Runtime
        } '*query string*')
    Put "$tmp\src\nvngx_dlssnr.dll" 'fakemodel'; $script:RuntimeSource = "$tmp\src\nvngx_dlssnr.dll"
    Install-Runtime | Out-Null
    Assert 'runtime_source path is placed' (
        (LoadJson "$tmp\data\runtime\.provisioned.json").source -eq 'runtime_source'
    )

    $BuildFiles['noac'] = @('OptiScaler.dll', 'OptiScaler.ini')
    Put "$tmp\data\builds\noac\OptiScaler.dll" 'p'
    Put "$tmp\data\builds\noac\OptiScaler.ini" "[DlssNr]`nEnabled=auto`n"
    $script:Build = 'noac'
    $n = "$w\noac\Win64"; Put "$n\game.exe" 'exe'; Put "$n\nvngx_dlss.dll" 'dlss'
    $before = Tree $n
    Ack $n
    Assert 'missing AutoCapture key aborts apply' (Throws { Install-Mod $n } '*AutoCapture*')
    Assert 'aborted apply leaves the tree byte-identical' (
        (SameTree (Tree $n) $before) -and
        -not (Test-Path -LiteralPath "$(StateDir $n)\manifest.json")
    )
}
