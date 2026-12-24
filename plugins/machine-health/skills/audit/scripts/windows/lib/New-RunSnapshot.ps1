#Requires -Version 7.4

function New-RunSnapshot {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'false-positive: builds an in-memory object; changes no system state.')]
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory = $true)] [string] $RunId,
        [Parameter(Mandatory = $true)] [string] $HostName,
        [Parameter(Mandatory = $true)] [string] $OsVersion,
        [Parameter(Mandatory = $true)] [bool] $Elevated,
        [Parameter(Mandatory = $true)] [string] $RunMode,
        [Parameter(Mandatory = $true)] [bool] $DryRun,
        [AllowEmptyCollection()] [object[]] $Checks = @(),
        [AllowEmptyCollection()] [object[]] $Remediations = @(),
        [AllowEmptyCollection()] [object[]] $DiscoveredChecks = @(),
        [AllowEmptyCollection()] [string[]] $UrlsCalled = @(),
        [double] $DurationSeconds = 0,
        [string] $RunStamp,
        [string] $ReportPath,
        [string] $PagePath,
        [int] $CadenceDeferredCount = 0,
        [AllowEmptyCollection()] [string[]] $NewFindingKeys = @(),
        [string] $DiscoveryPath
    )

    $snapshot = [ordered]@{
        run_id             = $RunId
        hostname           = $HostName
        os                 = 'windows'
        os_version         = $OsVersion
        elevated           = $Elevated
        run_mode           = $RunMode
        dry_run            = $DryRun
        powershell_version = $PSVersionTable.PSVersion.ToString()
        checks             = @($Checks)
        remediations       = @($Remediations)
        discovered_checks  = @($DiscoveredChecks)
        urls_called        = @($UrlsCalled)
        duration_seconds   = $DurationSeconds
        run_stamp          = $RunStamp ? $RunStamp : $null
        report_path        = $ReportPath ? $ReportPath : $null
        page_path          = $PagePath ? $PagePath : $null
        cadence_deferred_count = $CadenceDeferredCount
    }
    if ($DiscoveryPath) {
        $snapshot['new_finding_keys'] = $NewFindingKeys
        $snapshot['discovery_path'] = $DiscoveryPath
    }
    return $snapshot
}

function Get-SnapshotField {
    param($Object, [string] $Name)
    if ($Object -is [System.Collections.IDictionary]) { return $Object.Contains($Name) ? $Object[$Name] : $null }
    if ($Object -isnot [pscustomobject]) { return $null }
    $prop = $Object.PSObject.Properties[$Name]
    $prop ? $prop.Value : $null
}

function Get-CheckItemKey {
    [CmdletBinding()]
    [OutputType([object[]])]
    param([AllowNull()] $Check, [switch] $UnmutedOnly)

    $keys = [System.Collections.Generic.List[string]]::new()
    $items = Get-SnapshotField (Get-SnapshotField $Check 'detail') 'items'
    foreach ($item in @($items)) {
        $key = Get-SnapshotField $item 'key'
        if ($key -isnot [string] -or -not $key) { continue }
        if ($UnmutedOnly -and (Get-SnapshotField $item 'muted') -eq $true) { continue }
        $keys.Add($key)
    }
    return , $keys
}

function Get-NewFindingKey {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)] [string] $PreviousPath,
        [AllowEmptyCollection()] [object[]] $Checks = @()
    )

    try {
        $previous = [System.IO.File]::ReadAllText($PreviousPath) | ConvertFrom-Json -ErrorAction Stop
    } catch {
        return [string[]]@()
    }
    $baseline = @{}
    foreach ($check in @(Get-SnapshotField $previous 'checks')) {
        $id = Get-SnapshotField $check 'id'
        $detail = Get-SnapshotField $check 'detail'
        $listed = $detail -is [pscustomobject] -and $null -ne $detail.PSObject.Properties['items']
        if ($id -isnot [string] -or -not $listed -or (Get-SnapshotField $check 'severity') -eq 'SKIPPED') { continue }
        $baseline[$id] = [System.Collections.Generic.HashSet[string]]::new([string[]](Get-CheckItemKey $check))
    }
    $new = [System.Collections.Generic.List[string]]::new()
    foreach ($check in $Checks) {
        $id = Get-SnapshotField $check 'id'
        if ($id -isnot [string] -or -not $baseline.ContainsKey($id)) { continue }
        foreach ($key in (Get-CheckItemKey $check -UnmutedOnly)) {
            if (-not $baseline[$id].Contains($key) -and -not $new.Contains($key)) { $new.Add($key) }
        }
    }
    return [string[]]$new.ToArray()
}
