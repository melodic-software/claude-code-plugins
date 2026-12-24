#Requires -Version 7.4

function ConvertTo-PlainJson {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)] [AllowEmptyString()] [string] $Text
    )
    process {
        if ([string]::IsNullOrEmpty($Text)) { return '' }

        $builder = [System.Text.StringBuilder]::new($Text.Length)
        $length = $Text.Length
        $i = 0
        $inString = $false
        $escaped = $false

        while ($i -lt $length) {
            $ch = $Text[$i]

            if ($escaped) {
                $escaped = $false
            } elseif ($inString) {
                $escaped = $ch -eq '\'
                $inString = $ch -ne '"'
            } elseif ($ch -eq '"') {
                $inString = $true
            } elseif ($ch -eq '/' -and ($i + 1) -lt $length) {
                $next = $Text[$i + 1]
                if ($next -eq '/') {
                    $i += 2
                    while ($i -lt $length -and $Text[$i] -ne "`n") { $i++ }
                    continue
                }
                if ($next -eq '*') {
                    $i += 2
                    while ($i -lt $length) {
                        if (($i + 1) -lt $length -and $Text[$i] -eq '*' -and $Text[$i + 1] -eq '/') {
                            $i += 2
                            break
                        }
                        if ($Text[$i] -eq "`n") { [void]$builder.Append("`n") }
                        $i++
                    }
                    continue
                }
            }

            [void]$builder.Append($ch)
            $i++
        }

        return $builder.ToString()
    }
}

function ConvertFrom-Jsonc {
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)] [AllowEmptyString()] [string] $InputText,
        [int] $Depth = 10
    )
    process {
        $stripped = ConvertTo-PlainJson -Text $InputText
        if ([string]::IsNullOrWhiteSpace($stripped)) { return $null }
        return $stripped | ConvertFrom-Json -Depth $Depth -ErrorAction Stop
    }
}
