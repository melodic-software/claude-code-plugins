#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Read-SharedText.ps1')
. (Join-Path $PSScriptRoot 'Resolve-SkillRoot.ps1')

function Get-MuteState {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $StateDir
    )

    $none = [pscustomobject]@{ schema_version = '1.0'; checks = [pscustomobject]@{} }
    $mutesPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(
        (Join-Path $StateDir 'mutes.json'))
    if (-not [System.IO.File]::Exists($mutesPath)) { return $none }

    try {
        $raw = Read-SharedText -Path $mutesPath
        if ([string]::IsNullOrWhiteSpace($raw)) { return $none }
        $schemaPath = Join-Path (Resolve-SkillRoot) 'catalog\schemas\mutes.schema.json'
        if (-not (Test-Json -Json $raw -SchemaFile $schemaPath -ErrorAction Stop)) {
            throw 'does not match mutes.schema.json.'
        }
        return ($raw | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        Write-Warning "Get-MuteState: '$mutesPath' unreadable or invalid, ignoring mutes. $($_.Exception.Message)"
        return $none
    }
}

function Get-MutedFindingKey {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)] [AllowNull()] $State,
        [Parameter(Mandatory = $true)] [string] $CheckId
    )

    $check = if ($null -ne $State -and $null -ne $State.PSObject.Properties['checks']) {
        $State.checks.PSObject.Properties[$CheckId]
    }
    $keys = [string[]]@(if ($null -ne $check) { $check.Value.muted_findings | ForEach-Object { $_.key } })
    Write-Output -NoEnumerate -InputObject $keys
}
