#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-root-delete-target.sh plugins/guardrails/hooks/block-root-delete-target-ps-values.sh plugins/guardrails/hooks/block-root-delete-target-ps-cmdlets.sh plugins/guardrails/hooks/block-root-delete-target-ps-shells.sh plugins/guardrails/hooks/block-root-delete-target-ps-walk.sh
# shellcheck disable=SC1003 # false-positive: a backslash in a command string is literal text

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

mkdir -p "$TEST_TMPDIR/t"
RDT_PV_ENV=("TEMP=$TEST_TMPDIR/t" "USERPROFILE=/opt/nonexistent-rdt/u" "LOCALAPPDATA=/opt/nonexistent-rdt/u/AppData/Local")

pv() {
  expect_both "PS values: ${3//$'\n'/ }" "$2" "${RDT_CWD[@]}" --tool PowerShell --command "$3" -- "${RDT_PV_ENV[@]}"
  [[ -z "$1" ]] || assert_contains "PS values: the refusal of ${3//$'\n'/ } names $1" "$GUARD_ERR" "$1"
}

while IFS= read -r cmd; do
  pv "" 0 "${cmd//~~/$'\n'}"
done <<'EOF'
foreach($x in "$env:TEMP\a","$env:TEMP\c"){ Remove-Item -LiteralPath $x -Recurse -Force }
$x="$env:TEMP\a"; if(Test-Path $x){ Remove-Item -LiteralPath $x -Recurse -Force }
$x = "${env:TEMP}\a"~~Remove-Item $x -Recurse
$X="$env:TEMP\a"; Remove-Item -Path "$x" -Recurse; "left: $(Test-Path $x)"
$path="$env:TEMP\a"; Remove-Item -Path $path -Recurse -Force
$t="$env:TEMP\a"; $x="$t\in"; Remove-Item ${x} -Recurse
$d=@("$env:TEMP\a", "$env:TEMP\c"); foreach ($x in $d) { Remove-Item $x -Recurse }
$d=@(~~  "$env:TEMP\a"~~  "$env:TEMP\c"~~); Remove-Item $d -Recurse
foreach($n in 'a','b'){ $p="$env:TEMP\$n"; if(Test-Path $p){ Remove-Item -LiteralPath $p -Recurse -Force; "gone: $p" } }
$x='build\out'; Remove-Item $x -Recurse -Force # done
$x="$env:TEMP\a"; Get-Item $x | Remove-Item -Recurse
$x="$env:TEMP\a"; [IO.Directory]::Delete($x,$true)
$x="$env:TEMP\a"; Write-Host "it's `"$x`""; Remove-Item -LiteralPath:$x -Recurse
if($true){ $x="$env:TEMP\a"; Remove-Item $x -Recurse; "left: $(Test-Path $x)" }
$x="$env:TEMP\a"; $env:FOO='1'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; New-Item -ItemType Directory -Force $x | Out-Null; Remove-Item $x -Recurse
$x="$env:TEMP\a"; New-Item -ItemType Directory "$x\in" >$null 2>&1; Set-Content -Path $x\c.txt -Value (Get-Date).Year; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item -Path a.txt -Value $y; cd $x; Copy-Item a.txt,b.txt "$x\c"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-ChildItem $x | Copy-Item -Destination build; & 'git' status > out.txt; Remove-Item $x -Recurse
$x="$env:TEMP\a"; [IO.Directory]::Delete($x , $true)
$x="$env:TEMP\a"; if((Get-ChildItem -Path $x -Filter *.log -Recurse -ErrorAction SilentlyContinue 2>$null).Count -eq 0){ Remove-Item $x -Recurse }; ls build
$x="$env:TEMP\a"; Get-ChildItem "$x\*" -Exclude 'b' | Where-Object { $_.Name -like 'c*' } | Select-Object Name; Remove-Item $x -Recurse
$x="$env:TEMP\a"; 'ok' | Set-Content a.txt; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $y | Set-Item -Path a.txt -Value 'ok'; Remove-Item $x -Recurse
EOF

while IFS='|' read -r name cmd; do
  pv "$name" 2 "$cmd"
done <<'EOF'
/opt/nonexistent-rdt/u/AppData/Local/Mine|$x="$env:LOCALAPPDATA\Mine"; if(Test-Path $x){ Remove-Item -LiteralPath $x -Recurse -Force }
/opt/nonexistent-rdt/u|$x=$env:USERPROFILE; Remove-Item $x -Recurse
C:/Users|foreach($x in "$env:TEMP\a",'C:\Users'){ Remove-Item -LiteralPath:$x -Recurse -Force }
C:/Users|foreach($x in "$env:TEMP\a",'C:\Users'){ Remove-Item $x -Recurse -Force }
C:/Users|$n='Users'; $x="C:\$n"; Remove-Item $x -Recurse
C:/ProgramData/Mine|$x='C:\ProgramData\Mine'; [IO.Directory]::Delete($x,$true)
C:/Users|$x='C:\Users'; Get-ChildItem $x ; Get-Item $x | Remove-Item -Recurse
EOF

while IFS= read -r cmd; do
  pv "" 2 "${cmd//~~/$'\n'}"
done <<'EOF'
$x='C:\'; Remove-Item $x -Recurse
$x='/'; Remove-Item $x -Recurse
$x='~'; Remove-Item $x -Recurse
$x=$env:TEMP; Remove-Item $x -Recurse
$x="$env:TEMP\"; Remove-Item $x -Recurse
$x="$env:TEMP\*"; Remove-Item $x -Recurse
$x="$env:TEMP\ "; Remove-Item $x -Recurse
$x="$env:TEMP\a\..\.."; Remove-Item $x -Recurse
$x=''; Remove-Item $x -Recurse
Remove-Item $x -Recurse -Force
Remove-Item $x -Recurse; $x="$env:TEMP\a"
$x="$env:NOPE_RDT\a"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x=Get-Content p.txt; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x='C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; [string]$x='C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $y,$x='b','C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x,$y='C:\Users','b'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; foreach($x in Get-Content p.txt){ Remove-Item $x -Recurse }
$x="$env:TEMP\a"; "$($x='C:\Users')"; Remove-Item $x -Recurse
$x="$env:TEMP\a" -replace 'a','..'; Remove-Item $x -Recurse
$x="$env:TEMP\a"+'\..\..'; Remove-Item $x -Recurse
$x="$env:TEMP\a"~~| ForEach-Object { 'C:\Users' }; Remove-Item $x -Recurse
$x=$env:TEMP.Substring(0,3); Remove-Item $x -Recurse
foreach($x in "$env:TEMP\a",(Get-Content p.txt)){ Remove-Item $x -Recurse }
$x="$env:TEMP\a"~~# note~~&& Get-Item b; Remove-Item $x -Recurse
foreach($x in 'C:\Users' | Sort-Object){ Remove-Item $x -Recurse }
$x="$env:TEMP\a"; Get-Item C:\ -OutVariable x; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-Item C:\ -ov x; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-Item C:\ -OutV:x; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Write-Output C:\Users -pv x | Out-Null; Remove-Item $x -Recurse
$x='C'; $x+=':\Users'; Remove-Item $x -Recurse -Force
$x='sub'; $x+='\..\..\Documents'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; $global:x='C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; $script:x='C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; ${global:x}='C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; data x { 'C:\Users' }; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; Set-Item variable:x 'C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; $variable:x='C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; Set-Variable x 'C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; & 'Set-Variable' x 'C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; sv x 'C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; (Get-Variable x).Value='C:\Users'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; 'C:\Users' | Tee-Object -Variable x; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; iex '$x="C:\Users"'; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; iex $c; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; $ExecutionContext.SessionState.PSVariable.Set('x','C:\Users'); Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; . ./a.ps1; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; . "$f"; Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; [int]::TryParse('1',[ref]$x); Remove-Item $x -Recurse -Force
$x="$env:TEMP\a"; Invoke-WebRequest $u -SessionVariable x; Remove-Item $x -Recurse
$x="$env:TEMP\a"; tool --% a~~Remove-Item $x -Recurse
$x="$env:TEMP\a"; $y=# '~~sv x C:\Users #'~~Remove-Item $x -Recurse
$x=@("$env:TEMP\a"); $x[0],$z='C:\Users','c'; Remove-Item $x -Recurse
[IO.Directory]::SetCurrentDirectory('C:\Users'); $x='Public'; [IO.Directory]::Delete($x,$true)
& 'Set-Location' C:\Users; $x='Public'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-Item C:\ @a; Remove-Item $x -Recurse -Force
$x=@("$env:TEMP\a"); $x.SetValue('C:\Users',0); Remove-Item $x -Recurse -Force
$x=@("$env:TEMP\a"); $x[0]='C:\Users'; Remove-Item $x -Recurse -Force
$x=@("$env:TEMP\a"); $y=$x; $y[0]='C:\Users'; Remove-Item $x -Recurse -Force
Set-Item env:TEMP C:\Users; $x="$env:TEMP\Public"; Remove-Item $x -Recurse -Force
$env:TEMP='C:\Users'; $x="$env:TEMP\Public"; Remove-Item $x -Recurse -Force
[Environment]::SetEnvironmentVariable('TEMP','C:\Users'); $x="$env:TEMP\Public"; Remove-Item $x -Recurse -Force
Set-Location env:; Set-Item TEMP C:\Users; $x="$env:TEMP\Public"; Remove-Item $x -Recurse -Force
$r=$false; $r=$true; Remove-Item C:\Users -Recurse:$r
function f($p){ Remove-Item $p -Recurse -Force }; f C:\Users
function f($p="$env:TEMP\a"){ Remove-Item $p -Recurse -Force }; f C:\Users
$x="$env:TEMP\a"; function f($x){ Remove-Item $x -Recurse }; f C:\Users
$x="$env:TEMP\a"; & { param($x); Remove-Item $x -Recurse } C:\Users
Get-ChildItem C:\Users | ForEach-Object { $_.Delete($true) }
(Get-Item C:\Users).Delete($true)
$HOME="$env:TEMP\a"; Remove-Item $HOME -Recurse
$pwd="$env:TEMP\a"; Remove-Item $pwd -Recurse
if($c){ $n='a' }; $x="$env:TEMP\$n"; Remove-Item $x -Recurse
$x="$env:TEMP\$n"; $n='a'; Remove-Item $x -Recurse
if($c){ $x="$env:TEMP\a" }; Get-ChildItem $x | Remove-Item -Recurse
$x='HKLM:\Mine'; Remove-Item $x -Recurse
$x='Registry::HKEY_CURRENT_USER\Mine'; Remove-Item $x -Recurse
Set-Location C:\Users; $x='Public'; Remove-Item $x -Recurse
New-Item -ItemType Junction -Path "$env:TEMP\a" -Target C:\Users; $x="$env:TEMP\a"; Remove-Item $x -Recurse
$x=@"~~C:\Users~~"@; Remove-Item $x -Recurse
<#~~note~~#>~~$x="$env:TEMP\a"; Remove-Item $x -Recurse
$x="$env:TEMP\a``b"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; pwsh -c 'Remove-Item $x -Recurse'
$x="$env:TEMP\a","C:\Users"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Remove-Item "$x","C:\Users" -Recurse; Remove-Item C:\Users -Recurse
$x="\\host\main"; Remove-Item $x -Recurse
$x="C:Users"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item ('vari'+'able:x') 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; [IO.Directory]::Delete($x + '\..\..', $true)
$x="$env:TEMP\a"; [IO.Directory]::Delete($x -replace 'a','..', $true)
$x="$env:TEMP\a"; [IO.Directory]::Delete("$x" + $y, $true)
$x="$env:TEMP\a"; & 'sv' x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; & ('Set-Vari'+'able') x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; s'v' x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $p='vari'; Set-Content "${p}able:x" 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; 'C:\Users' > ('vari'+'able:x'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; $p='vari'+'able:x'; Set-Item $p 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; & 'Set-Item' ('vari'+'able:x') 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item -Value 'C:\Users' -Path ('vari'+'able:x'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item -Value ('C:\'+'Users') ('vari'+'able:x'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; "$(Set-Item ('vari'+'able:x') 'C:\Users')"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Copy-Item a ('vari'+'able:x'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Location ('vari'+'able:'); Set-Item x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $y='C:\Users'; Get-Item ('vari'+'able:y') | Rename-Item -NewName x -Force; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item -Value 'C:\Users'; Remove-Item $x -Recurse
$b="$env:TEMP"; Get-Item ('vari'+'able:b') | Remove-Item; $x="$b\Users"; Remove-Item $x -Recurse
$v='env'; Set-Item "${v}:TEMP" 'C:\Users'; $x="$env:TEMP\Public"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; sal q sv; q x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item alias:q ('s'+'v'); q x 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; (Get-Item ('vari'+'able:x')).Value='C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; (gi ('vari'+'able:x')).set_Value('C:\Users'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; $i=Get-Item ('vari'+'able:x'); $i.Value='C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-Item ('vari'+'able:x') | ForEach-Object { $_.Value='C:\Users' }; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-Item ('vari'+'able:x') | ForEach-Object set_Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; ('vari'+'able:x') | Get-Item | ForEach-Object { $_.Value='C:\Users' }; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Get-ChildItem ('vari'+'able:') | Where-Object Name -eq x | ForEach-Object { $_.Value='C:\Users' }; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Location ('vari'+'able:'); (Get-Item x).Value='C:\Users'; [IO.Directory]::Delete($x,$true)
$x="$env:TEMP\a"; $ExecutionContext.'InvokeProvider'.Item.Set(('vari'+'able:x'),'C:\Users'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; $ExecutionContext.('Invoke'+'Provider').Item.Set(('vari'+'able:x'),'C:\Users'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; ($ExecutionContext | ForEach-Object InvokeProvider).Item.Set(('vari'+'able:x'),'C:\Users'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; $m='Name'; $o.$m='b'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item -PassThru -Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item -Debug -Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item 2>$null -Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item >$null -Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Set-Item~~Remove-Item $x -Recurse
$x="$env:TEMP\a"; $o | Copy-Item -Path a; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item a,~~('vari'+'able:x') 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; Set-Item -Value 'C:\Users' -Path a,~~('vari'+'able:x'); Remove-Item $x -Recurse
$x="$env:TEMP\a"; $PSDefaultParameterValues['Set-Item:Path']='vari'+'able:x'; Set-Item -Value 'C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x`~~='C:\Users'; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x`~~+='\..\..'; Remove-Item $x -Recurse
$env:TEMP`~~='C:\Users'; $x="$env:TEMP\Public"; Remove-Item $x -Recurse
$x="$env:TEMP\a"; $x,~~$y='C:\Users','b'; Remove-Item $x -Recurse
$env:TEMP,~~$y='C:\Users','b'; $x="$env:TEMP\Public"; Remove-Item $x -Recurse
$h="$env:TEMP\a"; $g="$h$h$h$h"; $f="$g$g$g$g"; $e="$f$f$f$f"; $d="$e$e$e$e"; $c="$d$d$d$d"; $b="$c$c$c$c"; $a="$b$b$b$b"; Remove-Item $a -Recurse
EOF

expect_both 'PS values: a known temp folder without a cwd blocks as today' 2 --tool PowerShell \
  --command '$x="$env:TEMP\a"; Remove-Item $x -Recurse' -- "${RDT_PV_ENV[@]}"
expect_both 'PS values: a curly quote closes the string' 2 "${RDT_CWD[@]}" --tool PowerShell \
  --command $'$x=\'a\xe2\x80\x99,\xe2\x80\x98/opt/data\'; Remove-Item $x -Recurse' -- "${RDT_PV_ENV[@]}"
expect_both 'PS values: a variable the command never sets keeps its folder below' 0 --tool PowerShell \
  --command 'Remove-Item "$x\etc" -Recurse' -- "${RDT_PV_ENV[@]}"
# portability-ok: PowerShell module-qualified cmdlet name, not a GNU regex escape
pv "" 2 '$x="$env:TEMP\a"; $o | Microsoft.PowerShell.Management\Set-Item -Value '\''C:\Users'\''; Remove-Item $x -Recurse'           # portability-ok: PowerShell module-qualified cmdlet name
pv "" 2 '$x="$env:TEMP\a"; $o | & '\''Microsoft.PowerShell.Management\Set-Item'\'' -Value '\''C:\Users'\''; Remove-Item $x -Recurse' # portability-ok: PowerShell module-qualified cmdlet name
rdt_pv_long="\$x=\"\$env:TEMP\\a\"; Write-Host '$(rdt_rep 'word word ' 1400)'; Remove-Item \$x -Recurse"
expect_both 'PS values: a long command is read' 0 "${RDT_CWD[@]}" --tool PowerShell \
  --command "$rdt_pv_long" -- "${RDT_PV_ENV[@]}"

rdt_finish
