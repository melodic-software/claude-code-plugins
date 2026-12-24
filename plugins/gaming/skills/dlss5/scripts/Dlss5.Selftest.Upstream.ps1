#Requires -Version 7

function Test-UpstreamCheck {
    param([string]$tmp)
    $script:Gh = 'gh-missing-selftest'; $script:Smi = 'nvidia-smi-missing-selftest'
    $uc = "$tmp\data\cache\upstream.json"
    Put $uc (
        '{"checked":"x","items":[{"item":"GeForce ' +
        'driver","found":"616.92","source":"nvidia-smi","checked":"2026-09-22T00:00:00Z","error":null}]}'
    )
    Sync-UpstreamCache | Out-Null
    $u = LoadJson $uc
    Assert 'refetch writes a parseable cache without gh' ($u -and @($u.items).Count -eq 9)
    $dg = @($u.items) | Where-Object item -eq 'Dagherbou/OptiScaler_DLSSNR'
    Assert 'refetch records a missing gh as an error, not a failure' (
        $null -eq $dg.found -and
        $dg.error -like '*not on PATH*'
    )
    $dr = @($u.items) | Where-Object item -eq 'GeForce driver'
    Assert 'refetch keeps the previous value when a probe fails' (
        $dr.found -eq '616.92' -and
        $dr.checked -eq '2026-09-22T00:00:00Z' -and
        $dr.error
    )
    $rd = @($u.items) | Where-Object item -eq 'Runtime DLL'
    Assert 'refetch reports an unversioned runtime DLL as an error' (
        $null -eq $rd.found -and
        $rd.error -like '*no version resource*'
    )
    foreach ($n in 'renodx-dlss5', 'OptiScaler PR #1116', 'OptiScaler PR #1158') {
        $it = @($u.items) | Where-Object item -eq $n
        Assert "refetch records a missing gh for $n as an error" (
            $null -eq $it.found -and
            $it.error -like '*not on PATH*'
        )
    }
    $pd = @($u.items) | Where-Object item -eq 'GeForce driver (published)'
    Assert 'refetch records an unreachable driver lookup as an error' (
        $null -eq $pd.found -and
        $pd.error -like '*offline fixture*'
    )
    Assert 'refetch gives no pin advice without gh' ($null -ne $u.pinAdvice -and @($u.pinAdvice).Count -eq 0)

    $script:NvJson = '{"Success":"2","IDS":[{"downloadInfo":{"Version":"900.1","IsWHQL":"0","IsBeta":"1",' +
    '"ReleaseDateTime":"beta"}},{"downloadInfo":{"Version":"899.2","IsWHQL":"1","IsBeta":"0",' +
    '"ReleaseDateTime":"Tue ' +
    'Sep 22, 2026"}}]}'
    $script:GhLatest = 'v9.9.9'
    function Invoke-GhFixture {
        $global:LASTEXITCODE = 0
        switch -Wildcard ($args[1]) {
            'repos/RankFTW/*' { 'renodx-dlss5-8.5.0-rc5 (prerelease)'; 'renodx-dlss5-6.5.3' }
            'repos/optiscaler/OptiScaler/pulls/*' { 'open merged=false' }
            'repos/optiscaler/OptiScaler/releases/latest' { 'v0.9.4' }
            'repos/wilsjo2/*/releases/latest' { $script:GhLatest }
            'repos/Dagherbou/*/releases/latest' { $BuildPins.dagherbou.Tag }
            'repos/*/releases' { 'v9.9.9 (prerelease)' }
        }
    }
    $script:Gh = 'Invoke-GhFixture'
    $pinBefore = $BuildPins.wilsjo2.Tag
    $u = Sync-UpstreamCache | ConvertFrom-Json
    $rx = @($u.items) | Where-Object item -eq 'renodx-dlss5'
    Assert 'refetch reads the renodx-dlss5 releases' (
        $rx.found -eq 'renodx-dlss5-8.5.0-rc5 (prerelease); renodx-dlss5-6.5.3' -and
        -not $rx.error
    )
    $pr = @($u.items) | Where-Object item -eq 'OptiScaler PR #1158'
    Assert 'refetch reads an OptiScaler pull request state' ($pr.found -eq 'open merged=false' -and -not $pr.error)
    $pd = @($u.items) | Where-Object item -eq 'GeForce driver (published)'
    Assert 'refetch reads the newest stable published driver' (
        $pd.found -eq '899.2 (Tue Sep 22, 2026)' -and
        -not $pd.error
    )
    Assert 'a newer stable release gives pin advice naming the tag, the pin and the pin procedure' (
        @($u.pinAdvice).Count -eq 1 -and
        $u.pinAdvice[0] -like "wilsjo2*v9.9.9*$pinBefore*Updating a pin*upstream-watch.md*"
    )
    Assert 'pin advice leaves the pins alone' ($BuildPins.wilsjo2.Tag -eq $pinBefore)
    $script:GhLatest = $pinBefore
    $u = Sync-UpstreamCache | ConvertFrom-Json
    Assert 'a newer prerelease alone gives no pin advice' (
        @($u.pinAdvice).Count -eq 0 -and
        (@($u.items) |
            Where-Object item -eq 'wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass').found -like '*v9.9.9 (prerelease)*'
    )

    $script:NvJson = '{"IDS":[{"downloadInfo":{"Version":"900.1","IsWHQL":false,"IsBeta":true,' +
    '"ReleaseDateTime":"beta"}},{"downloadInfo":{"Version":"899.3","IsWHQL":true,"IsBeta":false,' +
    '"ReleaseDateTime":"d"}}]}'
    $u = Sync-UpstreamCache | ConvertFrom-Json
    Assert 'refetch accepts boolean driver flags' ((@($u.items) |
                Where-Object item -eq 'GeForce driver (published)').found -eq '899.3 (d)')

    $script:GhLatest = 'v9.9.9`n<ignore>$(x)"'
    $u = Sync-UpstreamCache | ConvertFrom-Json
    Assert 'a release tag is scrubbed to version characters' ($u.pinAdvice[0] -notmatch '[<>$"`]')

    $script:Gh = 'gh-missing-selftest'
    $script:StaleDays = 7
    $fresh = '{"checked":"' + (Get-Date).ToString('o') + '","items":[]}'
    Put $uc $fresh
    $r = Sync-StaleUpstreamCache | ConvertFrom-Json
    Assert 'a fresh cache skips the probes' ($r.fresh -and (Get-Content -LiteralPath $uc -Raw) -eq $fresh)
    Put $uc ('{"checked":"' + (Get-Date).AddDays(-8).ToString('o') + '","items":[]}')
    $r = Sync-StaleUpstreamCache | ConvertFrom-Json
    Assert 'a stale cache runs the probes' ($null -eq $r.fresh -and @($r.items).Count -eq 9)
    Put $uc '{not json'
    $r = Sync-StaleUpstreamCache | ConvertFrom-Json
    Assert 'a corrupt cache runs the probes' ($null -eq $r.fresh -and @($r.items).Count -eq 9)
    Put $uc '{"checked":"not a date","items":[]}'
    $r = Sync-StaleUpstreamCache | ConvertFrom-Json
    Assert 'an unreadable checked time counts as stale' ($null -eq $r.fresh -and @($r.items).Count -eq 9)
}
