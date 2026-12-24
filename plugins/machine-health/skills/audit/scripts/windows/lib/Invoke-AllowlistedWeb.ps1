#Requires -Version 7.4

$script:EgressAllowlist = @(
    'cisa.gov'
    'www.cisa.gov'
    'update.microsoft.com'
    '*.update.microsoft.com'
    'windowsupdate.com'
    '*.windowsupdate.com'
    'catalog.update.microsoft.com'
    '*.winget.microsoft.com'
    'cdn.winget.microsoft.com'
    'pkgmgr.blob.core.windows.net'
    'edge.microsoft.com'
    'clients2.google.com'
)

function Test-EgressHostAllowed {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string] $HostName
    )

    $h = $HostName.ToLowerInvariant()
    foreach ($pattern in $script:EgressAllowlist) {
        $p = $pattern.ToLowerInvariant()
        if ($p -eq $h) { return $true }
        if ($p.StartsWith('*.') -and $h.EndsWith($p.Substring(1))) {
            return $true
        }
    }
    return $false
}

function Invoke-AllowlistedWeb {
    [CmdletBinding()]
    [OutputType([Microsoft.PowerShell.Commands.BasicHtmlWebResponseObject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Uri,
        [string] $LogPath,
        [int] $TimeoutSec = 30,
        [string] $OutFile
    )

    try {
        $parsed = [System.Uri]$Uri
    } catch {
        $msg = "Invoke-AllowlistedWeb: malformed URI '$Uri': $($_.Exception.Message)"
        Write-EgressLogLine -LogPath $LogPath -Kind 'FAIL' -Uri $Uri -Message $msg
        throw $msg
    }

    if (-not (Test-EgressHostAllowed -HostName $parsed.Host)) {
        $msg = "Invoke-AllowlistedWeb: host '$($parsed.Host)' not on egress allowlist."
        Write-EgressLogLine -LogPath $LogPath -Kind 'DENY' -Uri $Uri -Message $msg
        throw $msg
    }

    Write-EgressLogLine -LogPath $LogPath -Kind 'GET' -Uri $Uri

    $webParams = @{
        Uri         = $Uri
        TimeoutSec  = $TimeoutSec
        ErrorAction = 'Stop'
    }
    if ($OutFile) { $webParams['OutFile'] = $OutFile }

    try {
        return Invoke-WebRequest @webParams
    } catch {
        Write-EgressLogLine -LogPath $LogPath -Kind 'FAIL' -Uri $Uri -Message $_.Exception.Message
        throw
    }
}

function Write-EgressLogLine {
    [CmdletBinding()]
    param(
        [string] $LogPath,
        [Parameter(Mandatory = $true)] [ValidateSet('GET', 'FAIL', 'DENY')] [string] $Kind,
        [Parameter(Mandatory = $true)] [string] $Uri,
        [string] $Message
    )
    if (-not $LogPath) { return }
    $line = "$((Get-Date).ToString('o')) egress $Kind $Uri"
    if ($Message) { $line = "$line - $Message" }
    try {
        Add-Content -LiteralPath $LogPath -Value $line -Encoding utf8
    } catch {
        [Console]::Error.WriteLine("[machine-health] egress log write failed ($($_.Exception.Message)). Dropped: $line")
    }
}

function Read-EgressLog {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)] [string] $LogPath
    )

    if (-not (Test-Path -LiteralPath $LogPath)) { return @() }

    $entries = [System.Collections.Generic.List[pscustomobject]]::new()
    try {
        $lines = Get-Content -LiteralPath $LogPath -ErrorAction Stop
    } catch {
        Write-Verbose "Read-EgressLog: read failed ($($_.Exception.Message))."
        return @()
    }

    foreach ($line in $lines) {
        if ($line -match '^(?<ts>\S+)\s+egress\s+(?<kind>GET|FAIL|DENY)\s+(?<uri>\S+)(\s+-\s+(?<msg>.*))?$') {
            $entries.Add([pscustomobject]@{
                    timestamp = $Matches['ts']
                    kind      = $Matches['kind']
                    uri       = $Matches['uri']
                    message   = $Matches['msg']
                })
        }
    }
    return $entries.ToArray()
}
