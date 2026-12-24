#Requires -Version 7.4

$script:PortFallbackMaxCalls = 20
$script:PortFallbackBudgetMs = 15000
$script:VersionSegment = '^\d+(\.\d+)+$'

function Get-FirewallReadState {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)] [System.Management.Automation.ErrorRecord] $ErrorRecord)

    if ($ErrorRecord.CategoryInfo.Category -eq 'PermissionDenied' -or
        $ErrorRecord.Exception -is [System.UnauthorizedAccessException]) { return 'denied' }
    return 'error'
}

function Get-VersionedProgramPattern {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)] [string] $Path)

    $segments = $Path -split '\\'
    $versioned = $false
    $pattern = foreach ($s in $segments) {
        if ($s -match $script:VersionSegment) { $versioned = $true; '*' } else { $s }
    }
    return $versioned ? ($pattern -join '\') : $null
}

function Test-RemotePath {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory = $true)] [string] $Path)

    if ($Path.StartsWith('\\') -or $Path.StartsWith('//')) { return $true }
    if ($Path -notmatch '^[A-Za-z]:') { return $false }
    try {
        return [System.IO.DriveInfo]::new($Path.Substring(0, 2)).DriveType -eq [System.IO.DriveType]::Network
    } catch {
        return $true
    }
}

function Get-ProgramState {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)] [string] $Path)

    if (Test-RemotePath -Path $Path) { return 'unknown' }
    $probeErrors = $null
    $exists = Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue -ErrorVariable probeErrors
    if ($exists) { return 'exists' }
    if (@($probeErrors).Count -gt 0) { return 'unknown' }
    return 'not-found'
}

function ConvertTo-PortField {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory = $true)] $Filter)

    [pscustomobject]@{
        Protocol  = [string]$Filter.Protocol
        LocalPort = (@($Filter.LocalPort) | ForEach-Object { [string]$_ }) -join ','
    }
}

function Get-FirewallRuleInventory {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $result = [pscustomobject]@{
        ReadState         = 'ok'
        PortReadState     = 'ok'
        PortFallbackReads = 0
        RuleCount         = 0
        ForeignCount      = 0
        Rules             = @()
    }

    try {
        $active = @(Get-NetFirewallRule -PolicyStore ActiveStore -TracePolicyStore -ErrorAction Stop)
        $defaultNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($d in @(Get-NetFirewallRule -PolicyStore SystemDefaults -ErrorAction Stop)) {
            [void]$defaultNames.Add([string]$d.Name)
        }
        $programs = @{}
        foreach ($f in @(Get-NetFirewallApplicationFilter -PolicyStore ActiveStore -All -ErrorAction Stop)) {
            $programs[[string]$f.InstanceID] = [string]$f.Program
        }
    } catch {
        $result.ReadState = Get-FirewallReadState -ErrorRecord $_
        return $result
    }

    $portErrors = $null
    $ports = @{}
    foreach ($p in @(Get-NetFirewallPortFilter -PolicyStore ActiveStore -All -ErrorAction SilentlyContinue `
                -ErrorVariable portErrors)) {
        $ports[[string]$p.InstanceID] = $p
    }
    if (@($portErrors).Count -gt 0) { $result.PortReadState = Get-FirewallReadState -ErrorRecord @($portErrors)[0] }

    $result.RuleCount = $active.Count
    $foreign = @($active | Where-Object {
            [string]$_.PolicyStoreSourceType -eq 'Local' -and -not $defaultNames.Contains([string]$_.Name)
        })
    $result.ForeignCount = $foreign.Count

    $budget = [System.Diagnostics.Stopwatch]::StartNew()
    $states = @{}
    $rules = foreach ($r in $foreign) {
        if ([string]$r.Enabled -ne 'True' -or [string]$r.Direction -ne 'Inbound' -or [string]$r.Action -ne 'Allow') {
            continue
        }
        $program = $programs[[string]$r.Name]
        if ([string]::IsNullOrWhiteSpace($program) -or $program -in @('Any', 'System')) { continue }

        $expanded = [System.Environment]::ExpandEnvironmentVariables($program)
        $pattern = Get-VersionedProgramPattern -Path $expanded
        $filter = $ports[[string]$r.Name]
        $port = $filter ? (ConvertTo-PortField -Filter $filter) : $null
        if ($null -eq $port -and $pattern -and
            $result.PortFallbackReads -lt $script:PortFallbackMaxCalls -and
            $budget.ElapsedMilliseconds -lt $script:PortFallbackBudgetMs) {
            $result.PortFallbackReads++
            try {
                $one = Get-NetFirewallPortFilter -AssociatedNetFirewallRule $r -ErrorAction Stop |
                    Select-Object -First 1
                if ($one) { $port = ConvertTo-PortField -Filter $one }
            } catch {
                Write-Verbose ('Get-FirewallRuleInventory: port filter for one rule unreadable ' +
                    "($($_.Exception.Message)).")
            }
        }

        $stateKey = $expanded.ToLowerInvariant()
        if (-not $states.ContainsKey($stateKey)) {
            $states[$stateKey] = if ($budget.ElapsedMilliseconds -lt $script:PortFallbackBudgetMs) {
                Get-ProgramState -Path $expanded
            } else {
                'unknown'
            }
        }

        [pscustomobject]@{
            Name           = [string]$r.Name
            DisplayName    = [string]$r.DisplayName
            Program        = $expanded
            ProgramPattern = $pattern
            ProgramState   = $states[$stateKey]
            Origin         = [string]$r.PolicyStoreSource
            Protocol       = if ($port) { $port.Protocol } else { $null }
            LocalPort      = if ($port) { $port.LocalPort } else { $null }
            PortRead       = $null -ne $port
            Profile        = [string]$r.Profile
            DisplayGroup   = [string]$r.DisplayGroup
        }
    }

    $result.Rules = @($rules)
    return $result
}
