#Requires -Version 7.4

function Invoke-NativeCommand {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string] $Name,

        [AllowEmptyCollection()]
        [string[]] $ArgumentList = @(),

        [switch] $DiscardStdErr
    )

    $PSNativeCommandUseErrorActionPreference = $false

    $command = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $command) {
        Write-Verbose "Invoke-NativeCommand: $Name is not on PATH."
        return [pscustomobject]@{
            status    = 'Absent'
            source    = 'absent'
            exit_code = $null
            output    = ''
            error     = $null
        }
    }

    $path = [string] $command.Source
    try {
        if ($DiscardStdErr) {
            $raw = & $path @ArgumentList 2>$null
        } else {
            $raw = & $path @ArgumentList 2>&1
        }
        $code = $LASTEXITCODE
    } catch {
        return [pscustomobject]@{
            status    = 'Failed'
            source    = $Name
            exit_code = $null
            output    = ''
            error     = $_.Exception.Message
        }
    }

    $text = if ($null -eq $raw) {
        ''
    } else {
        (($raw | Out-String) -replace '\r?\n$', '')
    }
    return [pscustomobject]@{
        status    = $code -eq 0 ? 'Ok' : 'NonZero'
        source    = $Name
        exit_code = $code
        output    = $text
        error     = $null
    }
}
