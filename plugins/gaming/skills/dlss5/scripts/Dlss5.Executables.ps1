#Requires -Version 7

$UpscalerDlls = @{
    'nvngx_dlss.dll' = 'DLSS'
    'ffx_fsr2_api_x64.dll' = 'FSR'; 'ffx_fsr2_api_dx12_x64.dll' = 'FSR'; 'ffx_fsr3upscaler_x64.dll' = 'FSR'
    'amd_fidelityfx_dx12.dll' = 'FSR'; 'amd_fidelityfx_loader_dx12.dll' = 'FSR'
    'amd_fidelityfx_upscaler_dx12.dll' = 'FSR'; 'amd_fidelityfx_vk.dll' = 'FSR'
    'libxess.dll' = 'XeSS'; 'libxess_dx11.dll' = 'XeSS'
}
$script:NoUpscaler = 'not a candidate: no DLSS, FSR 2+ or XeSS DLL in the game tree, so the mod has no upscaler to ' +
'hook and will not change the picture. See reference/candidate-selection.md'
$script:Pe32Only = 'not a candidate: every *.exe here is 32-bit (PE32). NVIDIA ships no 32-bit Windows NGX library, ' +
'and a 32-bit process cannot load the 64-bit mod. See reference/candidate-selection.md'

function Get-GameRoot {
    param($root)
    if ($root -match '^(.*\\steamapps\\common\\[^\\]+)') { $Matches[1] }
    elseif ($root -match '^(.*)\\[^\\]+\\Binaries\\Win64$') { $Matches[1] }
    else { $root }
}
function Find-Upscaler {
    param($root)
    $gameRoot = Get-GameRoot $root
    $ours = @{}
    try { foreach ($e in @((Get-Manifest $root).files)) { if ($e) { $ours[(Join-Path $root $e.Path)] = $true } } }
    catch { Write-Warning "state for $root unreadable, manifest files not excluded: $($_.Exception.Message)" }
    @(Get-ChildItem -LiteralPath $gameRoot -Recurse -Filter '*.dll' -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $UpscalerDlls.ContainsKey($_.Name) -and -not $ours[$_.FullName] } | ForEach-Object {
                $rel = $_.FullName.Substring($gameRoot.Length).TrimStart('\')
                if (-not (($rel -split '\\' | Select-Object -SkipLast 1) | Where-Object { $_ -in $ModDirs })) {
                    [pscustomobject]@{
                        family = $UpscalerDlls[$_.Name]
                        file = $rel
                        version = $_.VersionInfo.FileVersion
                    }
                } } | Sort-Object file -Unique)
}

function Read-PeImage {
    param([string]$path)
    $fs = [IO.File]::OpenRead($path)
    try {
        $br = [IO.BinaryReader]::new($fs)
        function Seek {
            param([long]$o, [long]$n)
            if ($o -lt 0 -or $o + $n -gt $fs.Length) { throw ('truncated: {0} bytes at 0x{1:X}' -f $n, $o) }
            $fs.Position = $o
        }
        function U16 { param([long]$o) Seek $o 2; $br.ReadUInt16() }
        function U32 { param([long]$o) Seek $o 4; [long]$br.ReadUInt32() }
        function Str {
            param([long]$o)
            Seek $o 1
            $s = $br.ReadBytes([Math]::Min(256, $fs.Length - $o)); $i = [Array]::IndexOf($s, [byte]0)
            if ($i -lt 0) { throw ('unterminated name at 0x{0:X}' -f $o) }
            [Text.Encoding]::ASCII.GetString($s, 0, $i)
        }
        if ((U16 0) -ne 0x5A4D) { throw 'no MZ header' }
        $pe = U32 0x3C
        if ((U32 $pe) -ne 0x4550) { throw 'no PE signature' }
        $machine = U16 ($pe + 4); $nsec = U16 ($pe + 6); $optSize = U16 ($pe + 20); $opt = $pe + 24
        $magic = U16 $opt
        $wide = if ($magic -eq 0x20b) {
            $true
        } elseif ($magic -eq 0x10b) {
            $false
        } else {
            throw ('optional-header magic 0x{0:X}' -f $magic)
        }
        $base = if ($wide) { Seek ($opt + 24) 8; [long]$br.ReadUInt64() } else { U32 ($opt + 28) }
        $nDir = U32 ($opt + $(if ($wide) { 108 } else { 92 })); $dd = $opt + $(if ($wide) { 112 } else { 96 })
        $secs = @(for ($i = 0; $i -lt $nsec; $i++) {
                $h = $opt + $optSize + 40 * $i
                [pscustomobject]@{
                    Va = U32 ($h + 12)
                    Span = [Math]::Max((U32 ($h + 8)), (U32 ($h + 16)))
                    Raw = U32 ($h + 16)
                    At = U32 ($h + 20)
                }
            })
        function Off {
            param([long]$rva)
            foreach ($s in $secs) {
                if ($rva -ge $s.Va -and $rva -lt $s.Va + $s.Span -and $rva - $s.Va -lt $s.Raw) {
                    return $s.At + $rva - $s.Va
                }
            }
            throw ('RVA 0x{0:X} is in no section''s file data' -f $rva)
        }
        function DirRva {
            param([int]$i)
            if ($i -lt $nDir -and ($dd - $opt) + 8 * ($i + 1) -le $optSize) { U32 ($dd + 8 * $i) } else { 0 }
        }
        $imports = @(if ($r = DirRva 1) { for ($o = Off $r; ($n = U32 ($o + 12)); $o += 20) { Str (Off $n) } })
        $delay = @(if ($r = DirRva 13) {
                for ($o = Off $r; ($n = U32 ($o + 4)); $o += 32) {
                    if (-not ((U32 $o) -band 1)) { $n -= $base }; Str (Off $n)
                }
            })
        $sdk = $false
        if (($r = DirRva 0) -and ($cnt = U32 ((Off $r) + 24))) {
            $np = Off (U32 ((Off $r) + 32)); $lo = 0; $hi = $cnt - 1
            while ($lo -le $hi) {
                $mid = [long][Math]::Floor(($lo + $hi) / 2)
                $c = [string]::CompareOrdinal((Str (Off (U32 ($np + 4 * $mid)))), 'D3D12SDKVersion')
                if ($c -eq 0) { $sdk = $true; break } elseif ($c -lt 0) { $lo = $mid + 1 } else { $hi = $mid - 1 }
            }
        }
        [pscustomobject]@{
            machine = '0x{0:X}' -f $machine
            format = $(if ($wide) { 'PE32+' } else { 'PE32' })
            managed = [bool](DirRva 14)
            imports = $imports; delayImports = $delay; exportsD3D12SDKVersion = $sdk
        }
    } finally { $fs.Dispose() }
}
function Get-ExeFact {
    param($root)
    @(Get-ChildItem -LiteralPath $root -Filter *.exe -File | Sort-Object Name | ForEach-Object {
            $f = $_; $pe = $null; $err = $null
            try { $pe = Read-PeImage $f.FullName } catch { $err = $_.Exception.Message }
            $dx12, $basis = if ($err) { $null, "unreadable: $err" }
            elseif ($pe.imports -contains 'd3d12.dll') { $true, 'imports d3d12.dll' }
            elseif ($pe.delayImports -contains 'd3d12.dll') { $true, 'delay-loads d3d12.dll' }
            elseif ($pe.exportsD3D12SDKVersion) { $true, 'exports D3D12SDKVersion (Agility SDK)' }
            elseif (@($pe.imports) + @($pe.delayImports) -contains 'd3d11.dll') {
                $false, 'imports d3d11.dll; no d3d12.dll import, no D3D12SDKVersion export'
            } else {
                $null,
                'no d3d11.dll or d3d12.dll import and no D3D12SDKVersion export; the renderer may load at run time'
            }
            [pscustomobject]@{
                name = $f.Name
                machine = $pe.machine
                format = $pe.format
                managed = [bool]$pe.managed
                dx12 = $dx12
                dx12Basis = $basis
            }
        })
}
function Get-Bitness {
    param($exes)
    $k = @($exes |
            ForEach-Object {
                if ($_.format -eq 'PE32+') {
                    '64-bit'
                } elseif ($_.format -eq 'PE32' -and -not $_.managed) {
                    '32-bit'
                } else {
                    'unknown'
                }
            } |
            Sort-Object -Unique)
    if ($k.Count -eq 1) {
        $k[0]
    } elseif ($k -contains '32-bit' -and $k -contains '64-bit') {
        'mixed'
    } else {
        'unknown'
    }
}

function FileVer {
    param($path)
    $v = (Get-Item -LiteralPath $path).VersionInfo
    if ($v.FileMajorPart -or $v.FileMinorPart) {
        [version]::new($v.FileMajorPart, $v.FileMinorPart, $v.FileBuildPart, $v.FilePrivatePart)
    }
}
