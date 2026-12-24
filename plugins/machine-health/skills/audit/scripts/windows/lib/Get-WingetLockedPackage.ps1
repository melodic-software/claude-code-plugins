#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Invoke-NativeCommand.ps1')

$script:WingetPinTypes = @('Blocking', 'Pinning', 'Gating', 'PinnedByManifest', 'Unknown')

function ConvertFrom-WingetPinListOutput {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]] $Lines
    )

    $pins = [System.Collections.Generic.List[hashtable]]::new()
    $typePattern = '^(' + ($script:WingetPinTypes -join '|') + ')$'
    $headerIdx = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -match '^\s*Name\s+Id\s+Version\s+Source') {
            $headerIdx = $i
            break
        }
    }
    if ($headerIdx -lt 0) {
        $typed = @($Lines | Where-Object { @( -split $_) | Where-Object { $_ -cmatch $typePattern } })
        $err = $typed.Count -gt 0 ? 'pin table header not recognized, so no pin was read' : $null
        return @{ pins = $pins.ToArray(); error = $err }
    }

    $header = $Lines[$headerIdx]
    $idxId = $header.IndexOf('Id')
    $idxVer = $header.IndexOf('Version')
    $truncated = [System.Collections.Generic.List[string]]::new()

    for ($i = $headerIdx + 1; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line -match '^[-\s]*$' -or $line.Length -le $idxId) { continue }
        $end = [math]::Min($idxVer, $line.Length)
        $ident = $line.Substring($idxId, $end - $idxId).Trim()
        if (-not $ident) { continue }
        if ($ident.EndsWith([char]0x2026)) { $truncated.Add($ident); continue }

        $tokens = $line.Length -gt $idxVer ? @( -split $line.Substring($idxVer)) : @()
        $type = 'Unknown'
        $gate = $null
        for ($t = 0; $t -lt $tokens.Count; $t++) {
            if ($tokens[$t] -cmatch $typePattern) {
                $type = $tokens[$t]
                if ($t + 1 -lt $tokens.Count) { $gate = $tokens[$t + 1] }
                break
            }
        }
        $pins.Add(@{ id = $ident; type = $type; gate = $type -eq 'Gating' ? $gate : $null })
    }

    $err = $truncated.Count -gt 0 ? "pin ids truncated by winget, not read: $($truncated -join ', ')" : $null
    return @{ pins = $pins.ToArray(); error = $err }
}

function ConvertTo-LockVersion {
    param([string] $Text)
    $parts = "$Text".Trim().Split('.')
    if ($parts.Count -gt 4) { return $null }
    $numbers = [int[]]::new(4)
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $n = 0
        if (-not [int]::TryParse($parts[$i], [System.Globalization.NumberStyles]::None,
                [cultureinfo]::InvariantCulture, [ref]$n)) {
            return $null
        }
        $numbers[$i] = $n
    }
    return [version]::new($numbers[0], $numbers[1], $numbers[2], $numbers[3])
}

function Test-AtOrPastLock {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()] [string] $Installed,
        [Parameter(Mandatory = $true)] [string] $Lock
    )

    if ([string]::IsNullOrWhiteSpace($Installed)) { return $false }
    $installedVersion = ConvertTo-LockVersion $Installed
    $lockVersion = ConvertTo-LockVersion $Lock
    if ($installedVersion -and $lockVersion) { return $installedVersion -ge $lockVersion }
    return $Installed.Trim() -eq $Lock.Trim()
}

function Test-InGatedRange {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()] [string] $Version,
        [Parameter(Mandatory = $true)] [string] $Gate
    )

    if ([string]::IsNullOrWhiteSpace($Version)) { return $false }
    $v = $Version.Trim()
    if ($Gate.EndsWith('*')) {
        $prefix = $Gate.Substring(0, $Gate.Length - 1)
        return $v.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)
    }
    $a = ConvertTo-LockVersion $v
    $b = ConvertTo-LockVersion $Gate
    if ($a -and $b) { return $a -eq $b }
    return $v -eq $Gate.Trim()
}

function Get-WingetLockedPackage {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [AllowNull()] [AllowEmptyCollection()] [string[]] $LockFile = @()
    )

    $locked = @{}
    $errors = [System.Collections.Generic.List[string]]::new()

    $cli = Invoke-NativeCommand -Name 'winget' -ArgumentList @(
        'pin', 'list', '--accept-source-agreements', '--disable-interactivity'
    )
    switch ($cli.status) {
        'Ok' {
            $parsed = ConvertFrom-WingetPinListOutput -Lines ($cli.output -split '[\r\n]+')
            foreach ($pin in $parsed['pins']) {
                $locked[$pin.id.ToLowerInvariant()] = @{
                    basis = "winget pin ($($pin.type)$($pin.gate ? " $($pin.gate)" : ''))"
                    lock  = $null
                    gate  = $pin.gate
                }
            }
            if ($parsed['error']) { $errors.Add("winget pin list: $($parsed['error'])") }
        }
        'Absent' { }
        default {
            $why = $cli.error ? $cli.error : "exit code $($cli.exit_code)"
            $errors.Add("winget pin list failed: $why")
        }
    }

    foreach ($path in @($LockFile | Where-Object { $_ })) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $leaf = Split-Path -Leaf $path
        try {
            $data = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if (-not $data.PSObject.Properties['packages']) { throw 'no packages array' }
            foreach ($row in @($data.packages)) {
                if ($null -eq $row) { continue }
                $props = $row.PSObject.Properties
                if (-not $props['id'] -or -not $props['lock'] -or [string]::IsNullOrWhiteSpace("$($row.lock)")) {
                    continue
                }
                $key = "$($row.id)".ToLowerInvariant()
                $lockBasis = "lock $($row.lock) in $leaf"
                if (-not $locked.ContainsKey($key)) {
                    $locked[$key] = @{ basis = $lockBasis; lock = "$($row.lock)"; gate = $null }
                } elseif ($locked[$key]['gate'] -and $null -eq $locked[$key]['lock']) {
                    $locked[$key]['lock'] = "$($row.lock)"
                    $locked[$key]['lock_basis'] = $lockBasis
                }
            }
        } catch {
            $errors.Add("$leaf unreadable: $($_.Exception.Message)")
        }
    }

    return @{ locked = $locked; errors = $errors.ToArray() }
}

function Get-WingetLockBasis {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] $Upgrade,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [hashtable] $Locked
    )

    $entry = $Locked["$($Upgrade.id)".ToLowerInvariant()]
    if (-not $entry) { return $null }
    if ($entry['gate']) {
        if (-not (Test-InGatedRange -Version "$($Upgrade.available_version)" -Gate $entry['gate'])) {
            return $entry['basis']
        }
        if ($null -eq $entry['lock']) { return $null }
    } elseif ($null -eq $entry['lock']) {
        return $entry['basis']
    }
    if (Test-AtOrPastLock -Installed "$($Upgrade.current_version)" -Lock $entry['lock']) {
        return $entry['lock_basis'] ?? $entry['basis']
    }
    return $null
}
