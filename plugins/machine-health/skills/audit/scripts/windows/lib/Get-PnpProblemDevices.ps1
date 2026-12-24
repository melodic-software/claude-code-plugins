#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Invoke-NativeCommand.ps1')

function Get-PnpProblemDevice {
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    $invoked = Invoke-NativeCommand -Name 'pnputil' -ArgumentList @('/enum-devices', '/problem')
    if ($invoked.status -eq 'Absent') {
        Write-Verbose 'Get-PnpProblemDevice: pnputil not on PATH.'
        return @()
    }
    if ($invoked.status -eq 'Failed') {
        Write-Verbose "Get-PnpProblemDevice: pnputil invocation failed. $($invoked.error)"
        return @()
    }
    $raw = $invoked.output
    if (-not $raw) { return @() }

    $blocks = @($raw -split '(?m)^Instance ID:' | Select-Object -Skip 1 | Where-Object { $_.Trim() })
    $out = [System.Collections.Generic.List[pscustomobject]]::new()

    foreach ($block in $blocks) {
        $text = 'Instance ID:' + $block
        $fields = @{}
        foreach ($line in $text -split "`r?`n") {
            if ($line -match '^\s*(?<k>[^:]+?):\s*(?<v>.*?)\s*$') {
                $fields[$Matches['k']] = $Matches['v']
            }
        }
        if (-not $fields.ContainsKey('Instance ID')) { continue }

        $code = $fields['Problem Code'] -match '(\d+)' ? [int]$Matches[1] : 0
        $out.Add([pscustomobject]@{
                instance_id        = $fields['Instance ID']
                device_description = $fields['Device Description']
                class_name         = $fields['Class Name']
                manufacturer       = $fields['Manufacturer Name']
                problem_code       = $code
                problem_status     = $fields['Problem Status']
            })
    }
    return $out.ToArray()
}
