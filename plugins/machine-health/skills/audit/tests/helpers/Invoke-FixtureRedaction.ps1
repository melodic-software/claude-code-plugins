#Requires -Version 7.4

function Invoke-FixtureRedaction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true)] $InputObject,
        [char] $PreserveDriveLetter = [char]0
    )

    process {
        $context = [pscustomobject]@{
            UsernamePattern = "$env:USERNAME"
            HostnamePattern = "$env:COMPUTERNAME"
            UsernameReplace = '__USERNAME__'
            HostnameReplace = '__HOSTNAME__'
            DriveReplace    = '__DRIVE__'
            MacReplace      = '00-00-00-00-00-00'
            MacRegex        = '(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}'
            DriveRegex      = '(?<![A-Za-z])[A-Za-z](?=:[\\/])'
            PreserveDrive   = $PreserveDriveLetter
        }
        $visited = [System.Collections.Generic.Dictionary[object, object]]::new()
        Edit-RedactedValue -Value $InputObject -Context $context -Visited $visited
    }
}

function Edit-RedactedValue {
    [CmdletBinding()]
    [OutputType([string], [System.Collections.Specialized.OrderedDictionary], [object[]], [pscustomobject])]
    param(
        $Value,
        [Parameter(Mandatory)] $Context,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.Dictionary[object, object]] $Visited
    )

    if ($null -eq $Value) { return $null }

    if ($Value -is [string]) {
        $out = $Value
        if ($Context.UsernamePattern) {
            $out = $out.Replace($Context.UsernamePattern, $Context.UsernameReplace)
        }
        if ($Context.HostnamePattern) {
            $out = $out.Replace($Context.HostnamePattern, $Context.HostnameReplace)
        }
        $out = [regex]::Replace($out, $Context.MacRegex, $Context.MacReplace)
        $preserve = $Context.PreserveDrive
        $driveReplace = $Context.DriveReplace
        $out = [regex]::Replace($out, $Context.DriveRegex, {
                param($match)
                if ($preserve -ne [char]0 -and ([char]$match.Value[0] -eq $preserve)) {
                    return $match.Value
                }
                return $driveReplace
            })
        return $out
    }

    if ($Value -is [System.Collections.IDictionary] -or
        $Value -is [System.Collections.IList] -or
        $Value -is [pscustomobject]) {
        if ($Visited.ContainsKey($Value)) {
            if ($Value -is [System.IConvertible]) { return $Value }
            return $Visited.get_Item($Value)
        }
    }

    if ($Value -is [System.Collections.IDictionary]) {
        $out = [ordered]@{}
        $Visited.Add($Value, $out)
        foreach ($k in $Value.Keys) {
            $out[$k] = Edit-RedactedValue -Value $Value[$k] -Context $Context -Visited $Visited
        }
        return $out
    }

    if ($Value -is [System.Collections.IList]) {
        $Visited.Add($Value, @())
        $out = @($Value | ForEach-Object { Edit-RedactedValue -Value $_ -Context $Context -Visited $Visited })
        $Visited.set_Item($Value, $out)
        return $out
    }

    if ($Value -is [pscustomobject]) {
        $props = [ordered]@{}
        $Visited.Add($Value, $props)
        foreach ($p in $Value.PSObject.Properties) {
            $props[$p.Name] = Edit-RedactedValue -Value $p.Value -Context $Context -Visited $Visited
        }
        $out = [pscustomobject]$props
        $Visited.set_Item($Value, $out)
        return $out
    }

    return $Value
}
