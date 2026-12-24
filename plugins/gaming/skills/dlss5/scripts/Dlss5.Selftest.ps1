#Requires -Version 7

. "$PSScriptRoot/Dlss5.SelftestSupport.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Apply.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Presets.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Candidates.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Discovery.ps1"
. "$PSScriptRoot/Dlss5.Selftest.AntiCheat.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Refresh.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Provision.ps1"
. "$PSScriptRoot/Dlss5.Selftest.Upstream.ps1"

function Invoke-Selftest {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('dlss5-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $tmp = (Get-Item -LiteralPath $tmp).FullName.TrimEnd('\')
    Push-Location $tmp
    $script:Reg = @{}; $script:ProgramData = "$tmp\pd"; $script:EaRoots = @("$tmp\ea"); $script:Drives = @()
    $script:AwacySha = 'a' * 40
    $script:AwacyGames = '[{"name":"EA SPORTS FC™ 26","anticheats":["EA ' +
    'anticheat"],"status":"Denied","storeIds":{}},{"name":"Listed Game","anticheats":["Easy ' +
    'Anti-Cheat"],"status":"Supported","storeIds":{"steam":"333"}},{"name":"Clean ' +
    'Game","anticheats":[],"status":"Supported","storeIds":{"steam":"222"}}]'
    $script:SteamPages = @{}; $script:NvJson = $null
    $script:HttpGet = {
        param($url, $headers)
        if ($url -like 'https://api.github.com/*') { return "{`"sha`":`"$($script:AwacySha)`"}" }
        if ($url -like 'https://gfwsl.geforce.com/*' -and $script:NvJson) { return $script:NvJson }
        if ($url -like 'https://raw.githubusercontent.com/*') { return $script:AwacyGames }
        if ($url -match '/app/(\d+)/' -and $script:SteamPages[$Matches[1]] -and $headers.Cookie -eq $SteamCookie) {
            return $script:SteamPages[$Matches[1]]
        }
        throw "offline fixture: $url"
    }
    try {
        $docs = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Gaming\dlss5'
        Assert 'empty DataDir uses the default' ((Resolve-DataDir '') -eq $docs)
        Assert 'literal ${user_config.data_dir} uses the default' (
            (Resolve-DataDir '${user_config.data_dir}') -eq $docs
        )
        Assert 'no legacy state passes' (-not (Throws { Assert-NoLegacyState "$tmp\docs" } '*'))
        New-Item -ItemType Directory -Force -Path "$tmp\docs\Gaming\state" | Out-Null
        Assert 'empty legacy state passes' (-not (Throws { Assert-NoLegacyState "$tmp\docs" } '*'))
        $move = "*Move runtime\, state\, builds\, cache\ and LEDGER.md from $tmp\docs\Gaming into " +
        "$tmp\docs\Gaming\dlss5*"
        New-Item -ItemType Directory -Force -Path "$tmp\docs\Gaming\state\g_1" | Out-Null
        Assert 'legacy state with no new state refuses and names the move' (Throws {
                Assert-NoLegacyState "$tmp\docs"
            } $move)
        Assert 'legacy refusal creates nothing' (-not (Test-Path -LiteralPath "$tmp\docs\Gaming\dlss5"))
        New-Item -ItemType Directory -Force -Path "$tmp\docs\Gaming\dlss5\state" | Out-Null
        Assert 'legacy state beside an empty new state still refuses' (Throws {
                Assert-NoLegacyState "$tmp\docs"
            } $move)
        New-Item -ItemType Directory -Force -Path "$tmp\docs\Gaming\dlss5\state\g_1" | Out-Null
        Assert 'state at the new default passes' (-not (Throws { Assert-NoLegacyState "$tmp\docs" } '*'))
        Assert 'relative DataDir resolves to absolute' ((Resolve-DataDir 'rel') -eq "$tmp\rel")
        Assert 'trailing backslash trimmed' ((Resolve-DataDir "$tmp\x\") -eq "$tmp\x")
        Assert 'runtime_source with a query string refused' (Throws {
                Resolve-Source 'https://example.com/nvngx_dlssnr.dll?token=x'
            } '*query string*')
        Assert 'runtime_source rejects a non-https URL' (Throws {
                Resolve-Source 'http://example.com/nvngx_dlssnr.dll'
            } '*https*')
        Assert 'Win64 twins get distinct GameKeys' ((GameKey "$tmp\a\Win64") -ne (GameKey "$tmp\b\Win64"))

        $script:DataDir = "$tmp\data"
        $script:RuntimeDll = "$tmp\nvngx_dlssnr.dll"
        Put $script:RuntimeDll 'fakemodel'
        $script:ModelHash = (Get-FileHash -LiteralPath $script:RuntimeDll -Algorithm SHA256).Hash
        $bs = "$tmp\data\builds\selftest"
        Put "$bs\OptiScaler.dll" 'fakeproxy'
        Put "$bs\OptiScaler\plugin.dll" 'plug'
        Put "$bs\Licenses\LICENSE.txt" 'lic'
        $ini = "[Upscalers]`nEnabled=auto`nDx11Upscaler=auto`n[Log]`nLogToFile=auto`nLogLevel=auto`n[Hotfix]`n" +
        "RestoreComputeSignature=auto`nRestoreGraphicSignature=auto`n" +
        "[Menu]`nShortcutKey=auto`nFpsShortcutKey=auto`nFpsCycleShortcutKey=auto`nFGShortcutKey=auto`n" +
        "[DlssNr]`nToggleKey=auto`nEnabled=auto`nAutoCapture=auto`n" +
        (@($PresetKeys.Keys |
                Where-Object { $PresetKeys[$_].Section -eq 'DlssNr' -and $_ -notin 'ToggleKey', 'Enabled' } |
                ForEach-Object { "$_=auto`n" }) -join '')
        [IO.File]::WriteAllText("$bs\OptiScaler.ini", ($ini -replace "`n", "`r`n"), [Text.UTF8Encoding]::new($true))
        Put "$bs\.provisioned.json" '{"tag":"vtest","sha256":"AA"}'
        $BuildFiles['selftest'] = @('OptiScaler.dll', 'OptiScaler.ini', 'OptiScaler', 'Licenses')
        $script:Build = 'selftest'; $script:Proxy = 'dxgi.dll'; $script:RestoreComputeSignature = $true
        $BuildPins['selftest'] = @{ Tag = 'vtest'; Sha256 = 'AA' }
        Copy-Item -LiteralPath $bs -Destination "$tmp\data\builds\wilsjo2" -Recurse
        $entry = [Management.Automation.Language.Parser]::ParseFile($EntryScript, [ref]$null, [ref]$null)
        $bp = $entry.ParamBlock.Parameters |
            Where-Object { $_.Name.VariablePath.UserPath -eq 'Build' }
        Assert 'the default build is wilsjo2' ($bp.DefaultValue.Value -eq 'wilsjo2')

        Test-ApplyAndRemove $tmp
        Test-PresetLayer $tmp
        Test-Candidate $tmp
        Test-Discovery $tmp
        Test-AntiCheat $tmp
        Test-GameUpdateRefresh $tmp
        Test-Provisioning $tmp
        Test-UpstreamCheck $tmp
    } finally {
        Pop-Location
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($script:fails) { "SELFTEST FAILED ($script:fails)" } else { 'SELFTEST OK' }
}
