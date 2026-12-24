#Requires -Version 7.4

function ConvertFrom-FileTimeBinary {
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [byte[]] $Bytes,
        [Parameter(Mandatory = $true)] [ValidateRange(0, [int]::MaxValue)] [int] $Offset
    )

    if ($Bytes.Length -lt $Offset + 8) { return $null }
    $fileTime = [BitConverter]::ToInt64($Bytes, $Offset)
    if ($fileTime -le 0) { return $null }
    try { return [datetime]::FromFileTimeUtc($fileTime) } catch { return $null }
}
