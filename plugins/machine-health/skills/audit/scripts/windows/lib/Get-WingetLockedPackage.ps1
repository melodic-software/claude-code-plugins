#Requires -Version 7.4

<#
.SYNOPSIS
Returns the winget packages held on purpose: by a winget pin, or by a version
lock in a package-lock outcome file.

.DESCRIPTION
Get-WingetLockedPackage returns `@{ locked = @{ <id> = @{ basis; lock } }; errors = [string[]] }`:

- Every id `winget pin list` prints, with `lock` $null: a pin holds the package
  whatever its installed version.
- Every row with a non-empty `lock` in each -LockFile that exists, with `lock`
  the locked version. A lock file is JSON `{ packages: [ { id, lock, ... } ] }`
  (the outcome files the dotfiles and provisioning package syncs write). A
  missing file is skipped; an unreadable one is named in `errors`.

Get-WingetLockBasis says whether one upgrade record is held: a pinned package
always is, a locked one only while its installed version is at or past the lock,
so a package a failed sync left below its own lock still counts as behind.
#>

. (Join-Path $PSScriptRoot 'Invoke-NativeCommand.ps1')

function ConvertFrom-WingetPinListOutput {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]] $Lines
    )

    $headerIdx = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -match '^\s*Name\s+Id\s+Version\s+Source') {
            $headerIdx = $i
            break
        }
    }
    if ($headerIdx -lt 0) { return @() }

    $header = $Lines[$headerIdx]
    $idxId = $header.IndexOf('Id')
    $idxVer = $header.IndexOf('Version')

    $ids = [System.Collections.Generic.List[string]]::new()
    for ($i = $headerIdx + 1; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line -match '^[-\s]*$') { continue }
        if ($line.Length -le $idxId) { continue }
        $end = [math]::Min($idxVer, $line.Length)
        $ident = $line.Substring($idxId, $end - $idxId).Trim()
        if ($ident) { $ids.Add($ident) }
    }
    return $ids.ToArray()
}

function ConvertTo-LockVersion {
    param([string] $Text)
    $parts = "$Text".Trim().Split('.')
    if ($parts.Count -gt 4 -or @($parts | Where-Object { $_ -notmatch '^\d+$' }).Count -gt 0) { return $null }
    while ($parts.Count -lt 4) { $parts += '0' }
    return [version]($parts -join '.')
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
            foreach ($pinId in (ConvertFrom-WingetPinListOutput -Lines ($cli.output -split '[\r\n]+'))) {
                $locked[$pinId.ToLowerInvariant()] = @{ basis = 'winget pin'; lock = $null }
            }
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
                if (-not $props['id'] -or -not $props['lock'] -or [string]::IsNullOrWhiteSpace("$($row.lock)")) { continue }
                $key = "$($row.id)".ToLowerInvariant()
                if (-not $locked.ContainsKey($key)) {
                    $locked[$key] = @{ basis = "lock $($row.lock) in $leaf"; lock = "$($row.lock)" }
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
    if ($null -eq $entry.lock) { return $entry.basis }
    if (Test-AtOrPastLock -Installed "$($Upgrade.current_version)" -Lock $entry.lock) { return $entry.basis }
    return $null
}
