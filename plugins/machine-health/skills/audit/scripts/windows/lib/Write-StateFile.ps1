#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Read-SharedText.ps1')
. (Join-Path $PSScriptRoot 'Get-InnerHResult.ps1')

function Write-StateFile {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string] $Path,
        [Parameter(Mandatory = $true)] [scriptblock] $Update
    )

    $alreadyExists = @(0x800700B7, 0x80070050)
    $destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $tempPath = Join-Path ([System.IO.Path]::GetDirectoryName($destination)) (
        '{0}.{1}.tmp' -f [System.IO.Path]::GetFileName($destination), [guid]::NewGuid().ToString('N'))

    $readCurrent = {
        if ([System.IO.File]::Exists($destination)) { Read-SharedText -Path $destination } else { $null }
    }
    $writeTemp = {
        param([string] $Text)
        $stream = [System.IO.FileStream]::new($tempPath, 'Create', 'Write', 'None')
        try {
            $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally {
            $stream.Dispose()
        }
    }
    $replace = {
        $delayMs = 100
        for ($retry = 0; ; $retry++) {
            try {
                [System.IO.File]::Replace($tempPath, $destination, [NullString]::Value)
                return
            } catch {
                $reason = $_.Exception.Message
                if ((Get-InnerHResult $_) -ne $script:SharingViolationHResult) {
                    throw "Write-StateFile: replacing '$destination' failed; the new content is in '$tempPath'. $reason"
                }
                if ($retry -ge 5) {
                    throw ("Write-StateFile: '$destination' is held open by another process without " +
                        "FileShare.Delete; gave up after 5 retries. The new content is in '$tempPath'.")
                }
            }
            Start-Sleep -Milliseconds $delayMs
            $delayMs *= 2
        }
    }

    $discardTemp = { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue }

    $existed = [System.IO.File]::Exists($destination)
    $newText = & $Update (& $readCurrent)
    if ($null -eq $newText) { return $false }
    & $writeTemp $newText

    if ($existed) {
        & $replace
        return $true
    }

    try {
        [System.IO.File]::Move($tempPath, $destination)
        return $true
    } catch {
        if ((Get-InnerHResult $_) -notin $alreadyExists) {
            & $discardTemp
            throw
        }
    }

    try {
        $newText = & $Update (& $readCurrent)
    } catch {
        & $discardTemp
        throw
    }
    if ($null -eq $newText) {
        & $discardTemp
        return $false
    }
    & $writeTemp $newText
    & $replace
    return $true
}
