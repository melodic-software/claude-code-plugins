#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Invoke-Discovery.ps1'

    function Build-Probe {
        param(
            [string] $Dimension,
            [bool] $Detected,
            [string] $SuggestedCheckId,
            [string] $Rationale = 'test',
            [bool] $Straightforward = $true
        )
        [pscustomobject]@{
            dimension          = $Dimension
            detected           = $Detected
            suggested_check_id = $SuggestedCheckId
            rationale          = $Rationale
            straightforward    = $Straightforward
        }
    }

    function Build-CatalogEntry {
        param([string] $Id)
        [pscustomobject]@{ id = $Id }
    }
}

Describe 'Invoke-Discovery' -Tag 'lib' {
    It 'returns no proposals when catalog already covers every detection' {
        $catalog = @(Build-CatalogEntry 'container-disk-usage')
        $probes = @(Build-Probe -Dimension 'Container runtimes' -Detected $true `
                -SuggestedCheckId 'container-disk-usage')

        $out = @(Invoke-Discovery -Catalog $catalog -ProbeResults $probes)
        $out.Count | Should -Be 0
    }

    It 'returns a proposal when detection is not in catalog' {
        $catalog = @()
        $probes = @(Build-Probe -Dimension 'Container runtimes' -Detected $true `
                -SuggestedCheckId 'container-disk-usage')

        $out = @(Invoke-Discovery -Catalog $catalog -ProbeResults $probes)
        $out.Count | Should -Be 1
        $out[0].dimension | Should -Be 'Container runtimes'
    }

    It 'skips probes where nothing is detected' {
        $probes = @(Build-Probe -Dimension 'Container runtimes' -Detected $false `
                -SuggestedCheckId 'container-disk-usage')
        $out = @(Invoke-Discovery -Catalog @() -ProbeResults $probes)
        $out.Count | Should -Be 0
    }

    It 'caps proposals at MaxProposals' {
        $probes = @(
            Build-Probe -Dimension 'A' -Detected $true -SuggestedCheckId 'a'
            Build-Probe -Dimension 'B' -Detected $true -SuggestedCheckId 'b'
            Build-Probe -Dimension 'C' -Detected $true -SuggestedCheckId 'c'
            Build-Probe -Dimension 'D' -Detected $true -SuggestedCheckId 'd'
            Build-Probe -Dimension 'E' -Detected $true -SuggestedCheckId 'e'
        )
        $out = @(Invoke-Discovery -Catalog @() -ProbeResults $probes -MaxProposals 3)
        $out.Count | Should -Be 3
    }
}

Describe 'Get-DiscoveryMarkdown' -Tag 'lib' {
    It 'returns placeholder when no proposals' {
        Get-DiscoveryMarkdown -Proposals @() | Should -Match 'No new checks proposed'
    }

    It 'renders each proposal as a bullet with straightforward/needs-approval tag' {
        $proposals = @(
            [pscustomobject]@{
                dimension = 'Docker'; suggested_check_id = 'docker'
                rationale = 'r1'; straightforward = $true
            }
            [pscustomobject]@{
                dimension = 'X'; suggested_check_id = 'x'
                rationale = 'r2'; straightforward = $false
            }
        )
        $md = Get-DiscoveryMarkdown -Proposals $proposals
        $md | Should -Match 'straightforward'
        $md | Should -Match 'needs approval'
        $md | Should -Match '`docker`'
    }
}
