#Requires -Version 7

$script:fails = 0

function Assert { param($name, $cond) if ($cond) { "PASS  $name" } else { $script:fails++; "FAIL  $name" } }
function Throws { param($block, $like) try { & $block | Out-Null; $false } catch { $_.Exception.Message -like $like } }
function IniVal { param($path, $section, $key) (Read-Ini $path)["$section/$key"] }
function SameTree {
    param($a, $b)
    if ($a.Count -ne $b.Count) { return $false }
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $a[$k].Sha256 -ne $b[$k].Sha256) { return $false } }
    $true
}
function Put {
    param($path, $text)
    Initialize-ParentDir $path
    Set-Content -LiteralPath $path -Value $text -NoNewline
}
function PutGame { param($dir, $exe = 'game.exe') Put "$dir\$exe" 'exe'; Put "$dir\nvngx_dlss.dll" 'dlss' }
function PutPe {
    param(
        [string]$Path,
        [int]$Magic = 0x20b,
        [int]$Machine = 0x8664,
        [string[]]$Imports = @(),
        [string[]]$DelayImports = @(),
        [string[]]$Exports = @(),
        [switch]$Clr,
        [switch]$VaDelay
    )
    $b = [byte[]]::new(0x1000); $c = @{ n = 0x800 }
    function W16 { param($o, $v) [BitConverter]::GetBytes([uint16]$v).CopyTo($b, $o) }
    function W32 { param($o, $v) [BitConverter]::GetBytes([uint32]$v).CopyTo($b, $o) }
    function AddName {
        param($text)
        $r = $c.n + 0xE00; [Text.Encoding]::ASCII.GetBytes($text).CopyTo($b, $c.n); $c.n += $text.Length + 1; $r
    }
    $wide = $Magic -eq 0x20b
    $optSize = if ($wide) { 240 } else { 224 }
    $base = if ($wide) { 0x140000000 } else { 0x400000 }
    W16 0 0x5A4D; W32 0x3C 0x40; W32 0x40 0x4550; W16 0x44 $Machine; W16 0x46 1; W16 0x54 $optSize
    $opt = 0x58; W16 $opt $Magic
    if ($wide) { [BitConverter]::GetBytes([uint64]$base).CopyTo($b, $opt + 24) } else { W32 ($opt + 28) $base }
    W32 ($opt + $(if ($wide) { 108 } else { 92 })) 16; $dd = $opt + $(if ($wide) { 112 } else { 96 })
    $sec = $opt + $optSize; [Text.Encoding]::ASCII.GetBytes('.rdata').CopyTo($b, $sec)
    W32 ($sec + 8) 0xE00
    W32 ($sec + 12) 0x1000
    W32 ($sec + 16) 0xE00
    W32 ($sec + 20) 0x200
    W32 ($sec + 36) 0x40000040
    if ($Imports) {
        W32 ($dd + 8) 0x1000
        W32 ($dd + 12) (20 * ($Imports.Count + 1))
        $o = 0x200
        foreach ($i in $Imports) { W32 $o 0x15F0; W32 ($o + 12) (AddName $i); W32 ($o + 16) 0x15F0; $o += 20 }
    }
    if ($DelayImports) {
        W32 ($dd + 104) 0x1200; W32 ($dd + 108) (32 * ($DelayImports.Count + 1)); $o = 0x400
        foreach ($i in $DelayImports) {
            $r = AddName $i; if ($VaDelay) { W32 ($o + 4) ($base + $r) } else { W32 $o 1; W32 ($o + 4) $r }; $o += 32
        }
    }
    if ($Exports) {
        $sorted = [string[]]$Exports.Clone(); [Array]::Sort($sorted, [StringComparer]::Ordinal)
        $k = $sorted.Count; $ord = 0x628 + 4 * $k; $eat = $ord + 2 * $k
        W32 $dd 0x1400; W32 ($dd + 4) 0x800
        W32 0x60C (AddName 'game.exe')
        W32 0x610 1
        W32 0x614 $k
        W32 0x618 $k
        W32 0x61C ($eat + 0xE00)
        W32 0x620 0x1428
        W32 0x624 ($ord + 0xE00)
        for ($i = 0; $i -lt $k; $i++) {
            W32 (0x628 + 4 * $i) (AddName $sorted[$i]); W16 ($ord + 2 * $i) $i; W32 ($eat + 4 * $i) 0x1D00
        }
    }
    if ($Clr) { W32 ($dd + 112) 0x1D00; W32 ($dd + 116) 72 }
    Initialize-ParentDir $Path
    [IO.File]::WriteAllBytes($Path, $b)
}
function AcknowledgeAs {
    param($name, $reviewId)
    $script:AcceptAntiCheatRisk = $name; $script:AntiCheatReviewId = $reviewId
    $script:AntiCheatResearch = 'fixture research'; $script:AntiCheatSources = @('https://example.com/r')
}
function Assess { param($d) (Get-Assessment $d) | ConvertFrom-Json }
function Ack {
    param($d)
    $a = Assess $d
    AcknowledgeAs $a.gameName $a.antiCheat.reviewId
}
function AppManifestText {
    param($id, $name, $dir)
    "`"AppState`"`n{`n`t`"appid`"`t`t`"$id`"`n`t`"name`"`t`t`"$name`"`n`t`"installdir`"`t`t`"$dir`"`n}"
}
function LockDirectory {
    param([string]$LiteralPath)
    if (-not ('Dlss5DirHandle' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public sealed class Dlss5DirHandle : IDisposable {
    IntPtr handle;
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateFileW(
        string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool CloseHandle(IntPtr handle);
    public Dlss5DirHandle(string path) {
        handle = CreateFileW(path, 0x80000000, 0, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
        if (handle == new IntPtr(-1)) throw new Win32Exception(Marshal.GetLastWin32Error());
    }
    public void Dispose() {
        if (handle != IntPtr.Zero && handle != new IntPtr(-1)) { CloseHandle(handle); handle = IntPtr.Zero; }
    }
}
'@
    }
    [Dlss5DirHandle]::new($LiteralPath)
}
