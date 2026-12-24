#Requires -Version 7.4

function Build-MockVolume {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [char] $DriveLetter = [char]0,
        [ValidateSet('NTFS', 'ReFS', 'FAT32', 'exFAT', '')] [string] $FileSystem = 'NTFS',
        [string] $FileSystemLabel = '',
        [ValidateSet('Fixed', 'Removable', 'Network', 'CD-ROM')] [string] $DriveType = 'Fixed',
        [double] $SizeGB = 500,
        [double] $FreeGB = 100,
        [string] $UniqueId = '\\?\Volume{00000000-0000-0000-0000-000000000000}\'
    )
    [pscustomobject]@{
        DriveLetter     = if ($DriveLetter -eq [char]0) { $null } else { $DriveLetter }
        FileSystem      = $FileSystem
        FileSystemLabel = $FileSystemLabel
        DriveType       = $DriveType
        Size            = [long]($SizeGB * 1GB)
        SizeRemaining   = [long]($FreeGB * 1GB)
        UniqueId        = $UniqueId
    }
}

function Build-MockPartition {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateSet('Basic', 'System', 'Reserved', 'Recovery', 'ESP', 'MSR', 'IFS', 'Unknown')]
        [string] $Type = 'Basic',
        [char] $DriveLetter = [char]0,
        [int] $PartitionNumber = 1,
        [int] $DiskNumber = 0,
        [string] $UniqueId = '{00000000-0000-0000-0000-000000000000}'
    )
    [pscustomobject]@{
        Type            = $Type
        DriveLetter     = if ($DriveLetter -eq [char]0) { $null } else { $DriveLetter }
        PartitionNumber = $PartitionNumber
        DiskNumber      = $DiskNumber
        UniqueId        = $UniqueId
    }
}

function Build-MockPhysicalDisk {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string] $FriendlyName = 'Mock NVMe',
        [ValidateSet('SSD', 'HDD', 'SCM', 'Unspecified')] [string] $MediaType = 'SSD',
        [ValidateSet('Healthy', 'Warning', 'Unhealthy', 'Unknown')] [string] $HealthStatus = 'Healthy',
        [string[]] $OperationalStatus = @('OK')
    )
    [pscustomobject]@{
        FriendlyName      = $FriendlyName
        MediaType         = $MediaType
        HealthStatus      = $HealthStatus
        OperationalStatus = $OperationalStatus
    }
}

function Build-MockReliabilityCounter {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [int] $Temperature = 35,
        [int] $TemperatureMax = 70,
        [int] $Wear = 0,
        [long] $ReadErrorsTotal = 0,
        [long] $WriteErrorsTotal = 0
    )
    [pscustomobject]@{
        Temperature      = $Temperature
        TemperatureMax   = $TemperatureMax
        Wear             = $Wear
        ReadErrorsTotal  = $ReadErrorsTotal
        WriteErrorsTotal = $WriteErrorsTotal
    }
}

function Build-MockService {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $Name,
        [string] $DisplayName = '',
        [ValidateSet('Running', 'Stopped', 'Paused', 'StartPending', 'StopPending')]
        [string] $Status = 'Running',
        [ValidateSet('Automatic', 'AutomaticDelayedStart', 'Manual', 'Disabled', 'Boot', 'System')]
        [string] $StartType = 'Automatic'
    )
    [pscustomobject]@{
        Name        = $Name
        DisplayName = if ($DisplayName) { $DisplayName } else { $Name }
        Status      = $Status
        StartType   = $StartType
    }
}

function Build-MockEventLogRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $ProviderName,
        [Parameter(Mandatory)] [int] $Id,
        [ValidateSet('Critical', 'Error', 'Warning', 'Information', 'Verbose')]
        [string] $LevelDisplayName = 'Error',
        [datetime] $TimeCreated = (Get-Date),
        [string] $Message = '(mock message)'
    )
    [pscustomobject]@{
        ProviderName     = $ProviderName
        Id               = $Id
        LevelDisplayName = $LevelDisplayName
        TimeCreated      = $TimeCreated
        Message          = $Message
    }
}

function Build-MockDefenderComputerStatus {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [int] $AntivirusSignatureAge = 1,
        [bool] $RealTimeProtectionEnabled = $true,
        [bool] $IsTamperProtected = $true,
        [bool] $AMServiceEnabled = $true,
        [bool] $AntispywareEnabled = $true,
        [string] $AMRunningMode = 'Normal',
        [datetime] $QuickScanEndTime = (Get-Date).AddDays(-1),
        [datetime] $FullScanEndTime = (Get-Date).AddDays(-7)
    )
    [pscustomobject]@{
        AntivirusSignatureAge     = $AntivirusSignatureAge
        RealTimeProtectionEnabled = $RealTimeProtectionEnabled
        IsTamperProtected         = $IsTamperProtected
        AMServiceEnabled          = $AMServiceEnabled
        AntispywareEnabled        = $AntispywareEnabled
        AMRunningMode             = $AMRunningMode
        QuickScanEndTime          = $QuickScanEndTime
        FullScanEndTime           = $FullScanEndTime
    }
}

function Build-MockBattery {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string] $Name = 'Mock Battery',
        [string] $Chemistry = 'LIon',
        [int] $Status = 2,
        [int] $EstimatedChargeRemaining = 100
    )
    [pscustomobject]@{
        Name                     = $Name
        Chemistry                = $Chemistry
        Status                   = $Status
        EstimatedChargeRemaining = $EstimatedChargeRemaining
    }
}

function Build-MockDriver {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $DeviceName,
        [string] $DriverVersion = '1.0.0.0',
        [datetime] $DriverDate = (Get-Date).AddYears(-1),
        [string] $Manufacturer = 'Mock Vendor',
        [bool] $IsSigned = $true
    )
    [pscustomobject]@{
        DeviceName    = $DeviceName
        DriverVersion = $DriverVersion
        DriverDate    = $DriverDate
        Manufacturer  = $Manufacturer
        IsSigned      = $IsSigned
    }
}

function Build-MockReliabilityStabilityMetric {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [datetime] $TimeGenerated = (Get-Date).Date,
        [double] $SystemStabilityIndex = 9.5
    )
    [pscustomobject]@{
        TimeGenerated        = $TimeGenerated
        SystemStabilityIndex = $SystemStabilityIndex
    }
}

function Build-MockReliabilityRecord {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string] $SourceName = 'Application Error',
        [int] $EventIdentifier = 1000,
        [string] $ProductName = 'MockApp',
        [datetime] $TimeGenerated = (Get-Date).AddHours(-1),
        [string] $Message = '(mock crash)'
    )
    [pscustomobject]@{
        SourceName      = $SourceName
        EventIdentifier = $EventIdentifier
        ProductName     = $ProductName
        TimeGenerated   = $TimeGenerated
        Message         = $Message
    }
}

function Build-MockEnvironmentKey {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable] $Entries
    )

    $map = [hashtable]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in $Entries.Keys) { $map[$k] = $Entries[$k] }

    $key = [pscustomobject]@{
        _entries      = $map
        GetValueCalls = [System.Collections.Generic.List[string]]::new()
    }
    $key | Add-Member -MemberType ScriptMethod -Name GetValueNames -Value {
        @($this._entries.Keys | ForEach-Object { [string]$_ })
    } -Force
    $key | Add-Member -MemberType ScriptMethod -Name GetValueKind -Value {
        param($Name)
        if (-not $this._entries.ContainsKey($Name)) {
            throw "Property $Name does not exist."
        }
        return $this._entries[$Name].Kind
    } -Force
    $key | Add-Member -MemberType ScriptMethod -Name GetValue -Value {
        param($Name, $Default)
        $this.GetValueCalls.Add([string]$Name)
        if (-not $this._entries.ContainsKey($Name)) { return $Default }
        return $this._entries[$Name].Value
    } -Force
    return $key
}

function Build-MockNativeResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $Name,
        [ValidateSet('Ok', 'NonZero', 'Absent', 'Failed')] [string] $Status = 'Ok',
        [string] $Output = ''
    )
    [pscustomobject]@{
        status    = $Status
        source    = if ($Status -eq 'Absent') { 'absent' } else { $Name }
        exit_code = switch ($Status) { 'Ok' { 0 } 'NonZero' { 1 } default { $null } }
        output    = $Output
        error     = if ($Status -eq 'Failed') { "$Name failed" } else { $null }
    }
}

function Build-MockCatalogEntry {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([hashtable] $Overrides = @{})
    $entry = [ordered]@{
        id               = 'chezmoi-drift'
        category         = 'config'
        os               = @('windows')
        script           = 'scripts/windows/checks/Test-ChezmoiDrift.ps1'
        severity_rules   = 'reference/windows/check-catalog.md#custom'
        needs_admin      = $false
        enabled          = $true
        deprecated       = $false
        added_on         = '2026-08-01'
        crash_count      = 0
        identical_streak = 0
    }
    foreach ($k in $Overrides.Keys) { $entry[$k] = $Overrides[$k] }
    [pscustomobject]$entry
}

function Initialize-MachineHealthTempDir {
    [CmdletBinding()]
    [OutputType([string])]
    param([string] $Prefix = 'machine-health-test')
    $path = Join-Path ([System.IO.Path]::GetTempPath()) ("$Prefix-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $path -Force | Out-Null
    return $path
}

function Remove-MachineHealthTempDir {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param([Parameter(Mandatory)] [string] $Path)
    if ($Path -and (Test-Path -LiteralPath $Path)) {
        if ($PSCmdlet.ShouldProcess($Path, 'Remove temp directory')) {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
