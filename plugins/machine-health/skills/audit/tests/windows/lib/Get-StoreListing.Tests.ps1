#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }
<#
.DESCRIPTION
The response fixtures are the shapes both stores' update endpoints returned on
2026-12-01 for a listed id and an unlisted one, trimmed to the attributes the
function reads.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Get-StoreListing.ps1'

    $script:Edge = 'https://edge.microsoft.com/extensionwebstorebase/v1/crx'
    $script:Listed = 'lfochlioelphaglamdcakfjemolpichk'
    $script:Unlisted = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $script:Response = @"
<?xml version="1.0" encoding="UTF-8"?>
<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">
<app appid="$script:Listed" status="ok"><updatecheck status="ok" version="18.3.0"/></app>
<app appid="$script:Unlisted" status="error-unknownApplication"/>
</gupdate>
"@
}

Describe 'Get-StoreListing' -Tag 'lib' {
    It 'reads listed, unlisted and absent ids from one batched update check' {
        Mock Invoke-AllowlistedWeb { [pscustomobject]@{ Content = $script:Response } }
        $absent = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'

        $r = Get-StoreListing -UpdateUrl $script:Edge -ExtId $script:Listed, $script:Unlisted, $absent `
            -LogPath 'C:\run.log'

        $r[$script:Listed] | Should -Be 'listed'
        $r[$script:Unlisted] | Should -Be 'unlisted'
        $r[$absent] | Should -Be 'unknown'
        Should -Invoke Invoke-AllowlistedWeb -Times 1 -Exactly -ParameterFilter {
            $Uri.StartsWith("$script:Edge?") -and
            $Uri -match 'x=id%3Dlfochlioelphaglamdcakfjemolpichk%26v%3D0\.0\.0\.0%26uc' -and
            $LogPath -eq 'C:\run.log'
        }
    }

    It 'reports every id unknown when the request fails' {
        Mock Invoke-AllowlistedWeb { throw 'network down' }
        (Get-StoreListing -UpdateUrl $script:Edge -ExtId $script:Listed)[$script:Listed] | Should -Be 'unknown'
    }

    It 'queries nothing for an endpoint not on its list, or an id that is not a store id' -ForEach @(
        @{ Url = 'https://updates.example.test/crx'; Id = 'lfochlioelphaglamdcakfjemolpichk' }
        @{ Url = 'https://edge.microsoft.com/extensionwebstorebase/v1/crx'; Id = 'not-an-id&x=evil' }
    ) {
        Mock Invoke-AllowlistedWeb { throw 'should not be called' }
        (Get-StoreListing -UpdateUrl $Url -ExtId $Id)[$Id] | Should -Be 'unknown'
        Should -Invoke Invoke-AllowlistedWeb -Times 0 -Exactly
    }
}
