#Requires -Version 7

$script:ModDirs = @('OptiScaler', 'Licenses', 'dlssnr-capture', 'OptiScalerProfiles')
$script:WindowsApps = 'refusing: the folder is under WindowsApps, a protected package folder where installing a ' +
'proxy DLL is unverified. Xbox app and Game Pass installs under XboxGames are supported; see reference/launchers.md'
$script:HttpGet = {
    param($url, $headers)
    $r = Invoke-WebRequest -Uri $url -Headers ($headers ?? @{}) -UseBasicParsing -TimeoutSec 30
    [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}

function Resolve-Opt { param([string]$v) if (-not $v -or $v.StartsWith('${user_config.')) { $null } else { $v } }
function Resolve-PathOpt {
    param([string]$v)
    $v = Resolve-Opt $v
    if (-not $v) { return $null }
    $full = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($v), (Get-Location).ProviderPath)
    if ($full.Length -gt 3) { $full.TrimEnd('\') } else { $full }
}
function Resolve-DataDir {
    param([string]$v, [string]$docs = [Environment]::GetFolderPath('MyDocuments'))
    (Resolve-PathOpt $v) ?? (Join-Path $docs 'Gaming\dlss5')
}
function HasEntries {
    param($p)
    [bool](Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Select-Object -First 1)
}
function Assert-NoLegacyState {
    param([string]$docs)
    $old = Join-Path $docs 'Gaming'; $new = Resolve-DataDir '' $docs
    if ((HasEntries "$old\state") -and -not (HasEntries "$new\state")) {
        throw "legacy data directory $old holds state\, but the default data_dir is now $new. Move runtime\, " +
        "state\, builds\, cache\ and LEDGER.md from $old into $new, then rerun. Nothing was changed."
    }
}
function Resolve-Source {
    param([string]$v)
    $v = Resolve-Opt $v
    if (-not $v) { return $null }
    if ($v -match '\?') {
        throw 'runtime_source must not carry a query string (signed-URL credentials live there); use a path or a ' +
        'plain https:// URL'
    }
    if ($v -match '^https://') { return $v }
    if ($v -match '^[A-Za-z][A-Za-z0-9+.-]*://') { throw "runtime_source must be an https:// URL or a path: $v" }
    Resolve-PathOpt $v
}
function Initialize-DataPath {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $script:DataDir = Resolve-DataDir $DataDir
    if ($Verb -notin 'selftest', 'refetch', 'discover' -and $script:DataDir -eq (Resolve-DataDir '' $docs)) {
        Assert-NoLegacyState $docs
    }
    $rd = Resolve-PathOpt $RuntimeDll
    $script:RuntimeDllConfigured = [bool]$rd
    $script:RuntimeDll = $rd ?? (Join-Path $script:DataDir 'runtime\nvngx_dlssnr.dll')
}

function Root {
    param($d)
    if (-not $d) { throw 'GameDir required' }
    if (-not (Test-Path -LiteralPath $d -PathType Container)) { throw "not a directory: $d" }
    if ([IO.Path]::GetFullPath($d).Length -le 3) {
        throw "$d is a drive root; pass the directory that holds the game executable"
    }
    [IO.Path]::GetFullPath($d).TrimEnd('\')
}
function ShortHash {
    param([string]$s, [int]$n)
    $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($s))
    [Convert]::ToHexString($hash).Substring(0, $n).ToLowerInvariant()
}
function FileSha256 { param($path) (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
function GameKey {
    param($root)
    $prefix = if ($root -match '\\steamapps\\common\\([^\\]+)') { $Matches[1] } else { Split-Path $root -Leaf }
    ($prefix -replace '[^A-Za-z0-9_-]', '_') + '_' + (ShortHash ($root.ToLowerInvariant()) 8)
}
function StateDir { param($root) Join-Path $script:DataDir ('state\' + (GameKey $root)) }
function Initialize-ParentDir {
    param($path)
    New-Item -ItemType Directory -Force -Path (Split-Path $path -Parent) | Out-Null
}
$JsonOpts = @{}
if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $JsonOpts.DateKind = 'String' }
function LoadJson {
    param($p)
    if (Test-Path -LiteralPath $p) { Get-Content -LiteralPath $p -Raw | ConvertFrom-Json @JsonOpts }
}
function SaveJson {
    param($p, $value, [int]$depth = 2)
    $value | ConvertTo-Json -Depth $depth | Set-Content -LiteralPath $p -Encoding utf8
}
function Get-State {
    param($root, $name)
    $s = LoadJson (Join-Path (StateDir $root) $name)
    if ($s -and $s.gameDir -ne $root) { throw "state records gameDir '$($s.gameDir)', not '$root'; refusing" }
    $s
}
function Get-Snapshot { param($root) Get-State $root 'snapshot.json' }
function Get-Manifest {
    param($root)
    foreach ($n in 'manifest.json', 'pending.json') { if ($m = Get-State $root $n) { return $m } }
}

function Tree {
    param($root)
    $t = @{}
    foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $t[$f.FullName.Substring($root.Length + 1)] = @{
            Length = $f.Length; Sha256 = FileSha256 $f.FullName
        }
    }
    $t
}
function IsWindowsApps { param($root) $root -match '\\WindowsApps(\\|$)' }
function IsByproduct {
    param($rel)
    $rel -in 'OptiScaler.log', 'OptiScaler.asi' -or $rel -like 'dlssnr-capture\*' -or $rel -like 'OptiScalerProfiles\*'
}
function TempFile {
    param($ext)
    Join-Path ([IO.Path]::GetTempPath()) ('dlss5-' + [guid]::NewGuid().ToString('N') + $ext)
}
