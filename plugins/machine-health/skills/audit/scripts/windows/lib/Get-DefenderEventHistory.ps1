#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'New-DefenderExclusionItem.ps1')

$script:DefenderEventLogName = 'Microsoft-Windows-Windows Defender/Operational'
$script:DefenderEventIds = @(1116, 1117, 5007)

$script:DefenderRemediatingActionIds = @(1, 2, 3, 10)

$script:DefenderMissingField = '(not recorded)'

$script:DefenderTextMaxLength = 260

function ConvertTo-DefenderText {
    param([AllowNull()] [AllowEmptyString()] [string] $Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $clean = [regex]::Replace($Text, '[\p{Cc}\p{Cf}]', ' ')
    if ($clean.Length -gt $script:DefenderTextMaxLength) { $clean = $clean.Substring(0, $script:DefenderTextMaxLength) }
    return $clean
}

function Get-DefenderEventData {
    param([Parameter(Mandatory)] $Record)
    $data = @{}
    foreach ($node in @(([xml]$Record.ToXml()).Event.EventData.Data)) {
        if ($node -and $node.Name) { $data[$node.Name] = $node.InnerText }
    }
    return $data
}

function ConvertFrom-DefenderExclusionValue {
    param([AllowEmptyString()] [string] $Text)
    $keys = $script:DefenderExclusionTypes.Keys -join '|'
    if ($Text -match "\\Exclusions\\(?<kind>$keys)\\(?<value>.+) = \S+$") {
        return [pscustomobject]@{ Type = $script:DefenderExclusionTypes[$Matches.kind]; Value = $Matches.value }
    }
    return $null
}

function Get-DefenderEventHistory {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $readState = 'ok'
    $records = @()
    try {
        $records = @(Get-WinEvent -FilterHashtable @{
                LogName = $script:DefenderEventLogName
                Id      = $script:DefenderEventIds
            } -ErrorAction Stop)
    } catch [System.UnauthorizedAccessException] {
        $readState = 'denied'
    } catch {
        $readState = $_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*' ? 'absent' : 'error'
        Write-Verbose "Get-DefenderEventHistory: $($_.FullyQualifiedErrorId)"
    }

    $oldest = $null
    try {
        $oldest = (Get-WinEvent -LogName $script:DefenderEventLogName -Oldest -MaxEvents 1 `
                -ErrorAction Stop).TimeCreated
    } catch {
        Write-Verbose "Get-DefenderEventHistory: oldest record unreadable. $($_.Exception.Message)"
    }

    $detected = @{}
    $actions = [System.Collections.Generic.List[object]]::new()
    $changes = @{}
    $skipped = 0
    foreach ($record in $records) {
        try {
            $data = Get-DefenderEventData -Record $record
            switch ($record.Id) {
                1116 {
                    $threatId = $data['Threat ID'] ? $data['Threat ID'] : $script:DefenderMissingField
                    $resource = $data['Path'] ? (ConvertTo-DefenderText $data['Path']) : $script:DefenderMissingField
                    $detectionId = $data['Detection ID']
                    if (-not $detectionId) { $detectionId = ([datetime]$record.TimeCreated).ToString('o') }
                    $groupKey = "$threatId|$resource|$detectionId"
                    $prior = $detected[$groupKey]
                    if ($null -eq $prior -or $record.TimeCreated -gt $prior.DetectedAt) {
                        $detected[$groupKey] = [pscustomobject]@{
                            ThreatId        = $threatId
                            ThreatName      = ConvertTo-DefenderText $data['Threat Name']
                            Resource        = $resource
                            DetectionId     = $detectionId
                            DetectedAt      = [datetime]$record.TimeCreated
                            ActionSucceeded = $null
                        }
                    }
                }
                1117 {
                    $actions.Add([pscustomobject]@{
                            ThreatId    = $data['Threat ID']
                            DetectionId = $data['Detection ID']
                            Succeeded   = [int]$data['Action ID'] -in $script:DefenderRemediatingActionIds
                        })
                }
                5007 {
                    $added = ConvertFrom-DefenderExclusionValue -Text $data['New Value']
                    $removed = ConvertFrom-DefenderExclusionValue -Text $data['Old Value']
                    $entry = $added ?? $removed
                    $changeKey = $entry ? "$($entry.Type)|$($entry.Value)".ToLowerInvariant() : $null
                    if ($entry -and
                        ($null -eq $changes[$changeKey] -or $record.TimeCreated -gt $changes[$changeKey].ChangedAt)) {
                        $changes[$changeKey] = [pscustomobject]@{
                            Type      = $entry.Type
                            Value     = $entry.Value
                            Change    = $added ? 'added' : 'removed'
                            ChangedAt = [datetime]$record.TimeCreated
                        }
                    }
                }
            }
        } catch {
            $skipped++
            Write-Verbose "Get-DefenderEventHistory: skipped a record. $($_.Exception.Message)"
        }
    }
    if ($skipped -gt 0) { $readState = 'error' }

    foreach ($detection in $detected.Values) {
        $paired = @($actions | Where-Object {
                $_.DetectionId -and $_.DetectionId -eq $detection.DetectionId -and $_.ThreatId -eq $detection.ThreatId
            })
        if ($paired.Count -gt 0) { $detection.ActionSucceeded = [bool]($paired | Where-Object Succeeded) }
    }

    return [pscustomobject]@{
        ReadState        = $readState
        LogOldestRecord  = $oldest
        SkippedRecords   = $skipped
        Detections       = @($detected.Values | Sort-Object DetectedAt -Descending)
        ExclusionChanges = @($changes.Values | Sort-Object ChangedAt -Descending)
    }
}
