#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Test-IsElevated.ps1')

$script:DefenderPreferenceNamespace = 'root/Microsoft/Windows/Defender'
$script:DefenderPreferenceClass = 'MSFT_MpPreference'

function Test-DefenderExclusionEntryShape {
    param([AllowEmptyString()] [string] $Entry)
    if ([System.IO.Path]::IsPathRooted($Entry) -or $Entry.StartsWith('%')) { return $true }
    $invalid = [System.IO.Path]::GetInvalidFileNameChars() | Where-Object { $_ -notin '*', '?' }
    foreach ($segment in $Entry -split '[\\/]') {
        if ($segment.IndexOfAny([char[]]$invalid) -ge 0) { return $false }
    }
    return $true
}

function Get-DefenderExclusionState {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $state = [pscustomobject]@{ ReadState = 'masked'; Paths = @(); Extensions = @(); Processes = @() }
    if (-not (Test-IsElevated)) { return $state }

    try {
        $pref = Get-CimInstance -Namespace $script:DefenderPreferenceNamespace `
            -ClassName $script:DefenderPreferenceClass -ErrorAction Stop
    } catch {
        $denied = $_.Exception -is [System.UnauthorizedAccessException] -or
        "$($_.Exception.PSObject.Properties['NativeErrorCode']?.Value)" -eq 'AccessDenied'
        $state.ReadState = $denied ? 'denied' : 'error'
        Write-Verbose "Get-DefenderExclusionState: $($_.Exception.Message)"
        return $state
    }
    if ($null -eq $pref) {
        $state.ReadState = 'error'
        return $state
    }

    $lists = foreach ($name in 'ExclusionPath', 'ExclusionExtension', 'ExclusionProcess') {
        , [string[]]@($pref.$name | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }
    foreach ($list in $lists) {
        if ($list.Count -eq 1 -and -not (Test-DefenderExclusionEntryShape $list[0])) { return $state }
    }

    $state.ReadState = 'ok'
    $state.Paths = $lists[0]
    $state.Extensions = $lists[1]
    $state.Processes = $lists[2]
    return $state
}
