#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'ConvertFrom-FileTimeBinary.ps1')

$script:StartupApprovedRoot = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'

$script:StartupApprovedKey = @{
    'hkcu'          = 'HKCU:\{0}\Run'
    'hklm'          = 'HKLM:\{0}\Run'
    'hklm-wow64'    = 'HKLM:\{0}\Run32'
    'user-folder'   = 'HKCU:\{0}\StartupFolder'
    'common-folder' = 'HKLM:\{0}\StartupFolder'
}

$script:StartupApprovedState = @{
    2 = 'enabled'
    3 = 'disabled'
    4 = 'enabled'
}

$script:StartupApprovedTimeOffset = 4

$script:StartupApprovedSkippedProperty = @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')

function Read-StartupApproved {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('hkcu', 'hklm', 'hklm-wow64', 'user-folder', 'common-folder')]
        [string] $Scope
    )

    $path = $script:StartupApprovedKey[$Scope] -f $script:StartupApprovedRoot
    $entries = @{}
    try {
        $values = Get-ItemProperty -LiteralPath $path -ErrorAction Stop
    } catch [System.Management.Automation.ItemNotFoundException] {
        return [pscustomobject]@{ ReadState = 'absent'; Entries = $entries }
    } catch [System.UnauthorizedAccessException], [System.Security.SecurityException] {
        return [pscustomobject]@{ ReadState = 'denied'; Entries = $entries }
    } catch {
        Write-Verbose "Read-StartupApproved: $path unreadable. $($_.Exception.Message)"
        return [pscustomobject]@{ ReadState = 'error'; Entries = $entries }
    }

    foreach ($property in @($values | ForEach-Object { $_.PSObject.Properties })) {
        if ($property.Name -in $script:StartupApprovedSkippedProperty) { continue }
        if ($property.Value -isnot [byte[]] -or $property.Value.Length -eq 0) { continue }
        $entries[$property.Name] = ConvertFrom-StartupApprovedValue -Bytes $property.Value
    }
    return [pscustomobject]@{ ReadState = 'ok'; Entries = $entries }
}

function ConvertFrom-StartupApprovedValue {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory = $true)] [byte[]] $Bytes)

    $first = [int]$Bytes[0]
    $state = $script:StartupApprovedState[$first]
    if (-not $state) {
        return [pscustomobject]@{ State = 'unknown'; RawByte = $first; DisabledAt = $null }
    }

    $disabledAt = $null
    if ($state -eq 'disabled') {
        $disabledAt = ConvertFrom-FileTimeBinary -Bytes $Bytes -Offset $script:StartupApprovedTimeOffset
    }
    return [pscustomobject]@{ State = $state; RawByte = $null; DisabledAt = $disabledAt }
}
