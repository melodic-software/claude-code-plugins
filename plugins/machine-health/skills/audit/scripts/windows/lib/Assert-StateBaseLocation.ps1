#Requires -Version 7.4

function Assert-StateBaseLocation {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path
    )

    $separators = [char[]]@('\', '/')
    $full = [System.IO.Path]::GetFullPath($Path).TrimEnd($separators)
    $result = {
        param($Rule, $Folder)
        [pscustomobject]@{ Path = $full; Synced = $null -ne $Rule; Rule = $Rule; Folder = $Folder }
    }

    foreach ($name in @('OneDrive', 'OneDriveConsumer', 'OneDriveCommercial')) {
        $root = [Environment]::GetEnvironmentVariable($name)
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        $root = [System.IO.Path]::GetFullPath($root).TrimEnd($separators)
        if ($full.Equals($root, [StringComparison]::OrdinalIgnoreCase) -or
            $full.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
            return (& $result "`$env:$name" $root)
        }
    }

    $reparsePoint = [int][System.IO.FileAttributes]::ReparsePoint
    $cloudBits = @(0x40000, 0x80000, 0x100000, 0x400000)
    $cloudFolder = $null
    $cloudBit = $null
    $plainFolder = $null
    for ($dir = [System.IO.DirectoryInfo]::new($full); $null -ne $dir -and $null -eq $cloudFolder; $dir = $dir.Parent) {
        if (-not $dir.Exists) { continue }
        $attributes = [int]$dir.Attributes
        if (($attributes -band $reparsePoint) -eq 0) { continue }
        $cloudBit = $cloudBits | Where-Object { $attributes -band $_ } | Select-Object -First 1
        if ($null -ne $cloudBit) {
            $cloudFolder = $dir.FullName.TrimEnd($separators)
        } elseif ($null -eq $plainFolder) {
            $plainFolder = $dir.FullName.TrimEnd($separators)
        }
    }
    if ($null -ne $cloudFolder) {
        Write-Warning ("Assert-StateBaseLocation: '$full' is under '$cloudFolder', a reparse point carrying cloud " +
            ('attribute 0x{0:X}; it may be a sync root no OneDrive variable names.' -f $cloudBit))
    } elseif ($null -ne $plainFolder) {
        Write-Warning ("Assert-StateBaseLocation: '$full' is under the reparse point '$plainFolder', " +
            'which carries no cloud attribute; not treated as a sync root.')
    }
    return (& $result $null $null)
}
