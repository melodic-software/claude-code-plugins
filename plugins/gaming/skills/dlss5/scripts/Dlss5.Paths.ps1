#Requires -Version 7

$ModDirs = @('OptiScaler', 'Licenses', 'dlssnr-capture', 'OptiScalerProfiles')
$WindowsApps = 'refusing: the folder is under WindowsApps, a protected package folder where installing a proxy DLL is unverified. Xbox app and Game Pass installs under XboxGames are supported; see reference/launchers.md'
$script:HttpGet = {
    param($url, $headers)
    $r = Invoke-WebRequest -Uri $url -Headers ($headers ?? @{}) -UseBasicParsing -TimeoutSec 30
    [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}

function Resolve-Opt([string]$v) { if (-not $v -or $v.StartsWith('${user_config.')) { $null } else { $v } }
function Resolve-PathOpt([string]$v) {
    $v = Resolve-Opt $v
    if (-not $v) { return $null }
    $full = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($v), (Get-Location).ProviderPath)
    if ($full.Length -gt 3) { $full.TrimEnd('\') } else { $full }
}
function Resolve-DataDir([string]$v, [string]$docs = [Environment]::GetFolderPath('MyDocuments')) {
    (Resolve-PathOpt $v) ?? (Join-Path $docs 'Gaming\dlss5')
}
function HasEntries($p) { [bool](Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Select-Object -First 1) }
function Assert-NoLegacyState([string]$docs) {
    $old = Join-Path $docs 'Gaming'; $new = Resolve-DataDir '' $docs
    if ((HasEntries "$old\state") -and -not (HasEntries "$new\state")) {
        throw "legacy data directory $old holds state\, but the default data_dir is now $new. Move runtime\, state\, builds\, cache\ and LEDGER.md from $old into $new, then rerun. Nothing was changed."
    }
}
function Resolve-Source([string]$v) {
    $v = Resolve-Opt $v
    if (-not $v) { return $null }
    if ($v -match '\?') { throw 'runtime_source must not carry a query string (signed-URL credentials live there); use a path or a plain https:// URL' }
    if ($v -match '^https://') { return $v }
    if ($v -match '^[A-Za-z][A-Za-z0-9+.-]*://') { throw "runtime_source must be an https:// URL or a path: $v" }
    Resolve-PathOpt $v
}
function Init-Paths {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $script:DataDir = Resolve-DataDir $DataDir
    if ($Verb -notin 'selftest', 'refetch', 'discover' -and $script:DataDir -eq (Resolve-DataDir '' $docs)) { Assert-NoLegacyState $docs }
    $rd = Resolve-PathOpt $RuntimeDll
    $script:RuntimeDllConfigured = [bool]$rd
    $script:RuntimeDll = $rd ?? (Join-Path $script:DataDir 'runtime\nvngx_dlssnr.dll')
}

function Root($d) {
    if (-not $d) { throw 'GameDir required' }
    if (-not (Test-Path -LiteralPath $d -PathType Container)) { throw "not a directory: $d" }
    if ([IO.Path]::GetFullPath($d).Length -le 3) { throw "$d is a drive root; pass the directory that holds the game executable" }
    [IO.Path]::GetFullPath($d).TrimEnd('\')
}
function ShortHash([string]$s, [int]$n) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($s))).Substring(0, $n).ToLowerInvariant()
}
function FileSha256($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
function GameKey($root) {
    $prefix = if ($root -match '\\steamapps\\common\\([^\\]+)') { $Matches[1] } else { Split-Path $root -Leaf }
    ($prefix -replace '[^A-Za-z0-9_-]', '_') + '_' + (ShortHash ($root.ToLowerInvariant()) 8)
}
function StateDir($root) { Join-Path $script:DataDir ('state\' + (GameKey $root)) }
function New-ParentDir($path) { New-Item -ItemType Directory -Force -Path (Split-Path $path -Parent) | Out-Null }
$JsonOpts = @{}; if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $JsonOpts.DateKind = 'String' }
function LoadJson($p) { if (Test-Path -LiteralPath $p) { Get-Content -LiteralPath $p -Raw | ConvertFrom-Json @JsonOpts } }
function SaveJson($p, $value, [int]$depth = 2) { $value | ConvertTo-Json -Depth $depth | Set-Content -LiteralPath $p -Encoding utf8 }
function Load-State($root, $name) {
    $s = LoadJson (Join-Path (StateDir $root) $name)
    if ($s -and $s.gameDir -ne $root) { throw "state records gameDir '$($s.gameDir)', not '$root'; refusing" }
    $s
}
function Load-Snapshot($root) { Load-State $root 'snapshot.json' }
function Load-Manifest($root) { foreach ($n in 'manifest.json', 'pending.json') { if ($m = Load-State $root $n) { return $m } } }

function Tree($root) {
    $t = @{}
    foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $t[$f.FullName.Substring($root.Length + 1)] = @{
            Length = $f.Length; Sha256 = FileSha256 $f.FullName
        }
    }
    $t
}
function IsByproduct($rel) {
    $rel -in 'OptiScaler.log', 'OptiScaler.asi' -or $rel -like 'dlssnr-capture\*' -or $rel -like 'OptiScalerProfiles\*'
}
function TempFile($ext) { Join-Path ([IO.Path]::GetTempPath()) ('dlss5-' + [guid]::NewGuid().ToString('N') + $ext) }
