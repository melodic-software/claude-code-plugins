#!/usr/bin/env bash
# test-scope: plugins/guardrails/lib/powershell/ps-command.sh plugins/guardrails/lib/powershell/ps-git-reads.sh plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/block-no-verify.sh
# shellcheck disable=SC1003 # false-positive: a backslash in a command string is literal text
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

ps_verdict() {
  expect "PS $1: $3" "$2" --via dispatched --hook "$HOOK_DIR/block-dangerous-git.sh" \
    --also "$HOOK_DIR/block-no-verify.sh" --also "$HOOK_DIR/block-root-delete-target.sh" --tool PowerShell --command "$3"
}

while IFS= read -r cmd; do
  ps_verdict reads 0 "$cmd"
done <<'EOF'
$f=@(git diff --name-only HEAD) | Where-Object { $_ -like '*.ps1' }; "Changed: $($f -join ', ')"
git status --short | ForEach-Object { $_.Trim() }
"abc".Substring(0,1); git status
git diff --name-only HEAD; pwsh -NoProfile -File ./check.ps1 -WhatIf
$w='D:\t\a'; $r=foreach($p in @(git -C $w diff --name-only origin/main...HEAD) -match '\.ps(1|m1)$'){ Invoke-ScriptAnalyzer -Path (Join-Path $w $p) }; "findings: $(@($r).Count)"
'D:\t\a','D:\t\c' | ForEach-Object -Parallel { $w=$_; $f=@(git -C $w diff --name-only main); "$(Split-Path -Leaf $w): $($f.Count)" }
$f=@(git diff --name-only HEAD) + @(git ls-files -o --exclude-standard); "n: $($f.Count)"; git grep -n "Name"
if($true){ git grep -n -e Old -- docs }
$l=Get-Content a.md; "$($l[0].Trim())"; $l.Substring($l.IndexOf('#')+2); git status -sb | Select-Object -First 5
git log -1 | ForEach-Object { "$_".Substring(0,[math]::Min(60,"$_".Length)) }
$d=[DateTime]::Now.ToString('s'); git log --since $d | ForEach-Object { $_ }
$f=@(git diff --name-only); powershell.exe -NoLogo -NonInteractive -ExecutionPolicy Bypass -File "$w\check.ps1"
if($true){ "HEAD: $(git rev-parse --short HEAD), $($n.Count) files" }
if($true){ "n: $($l.IndexOf(')')) $(git status -sb)" }
if($true){ git grep -n x 2>&1 | Select-Object -First 5 }
foreach($i in 0..($n-1)){ git show $i }
if($true){ git status; gci | select Name,Length }
try { git status } catch { 1 }
if($true){ git status; Get-Date }
if(Test-Path a){ git status; npm test }
$h=@{b=(git rev-parse HEAD)}
EOF

while IFS= read -r cmd; do
  ps_verdict refused 2 "$cmd"
done <<'EOF'
git reset --hard
& { git push --force }
foreach($b in 'a'){ git push --force origin $b }
"x $(git push --force)"
"n: $(@(git push --force).Count)"
"$((git reset --hard).Count)"
git ('re'+'set') --hard
$f='--no-verify'; if($true){ git commit $f -m x }
$env:SKIP_PLUGIN_GIT_HOOKS='1'; if($true){ git commit -F m.txt }
iex (Get-Content a.txt)
$c='git push --force'; iex $c
pwsh -NoProfile -Command 'git push --force'
$a=@('push','--force'); git $a
$a=@('reset','--hard'); git $a
$l=@(); $l+='push'; $l+='--force'; git $l
$a=@('push','--force'); git @a
function g { git @args }; g push --force
Set-Alias g git; if($true){ g push --force }
'reset' | ForEach-Object { git $_ --hard }
& { param($x) git $x --hard } reset
git ('{0}set' -f 're') --hard
git ('xreset' -replace 'x','') --hard
git ('re','set' -join '') --hard
$h=@{a='reset'}; git $h.a --hard
& (Get-Command git) push --force
$g=(Get-Command git).Source; & $g push --force
$f=if($true){'--force'}; git push origin main $f
git push origin main $(if($true){'--force'})
'--force' | ForEach-Object { git push origin main $_ }
git push origin main ('--force'.ToString())
Start-Process git -ArgumentList 'push','--force'
Start-Process cmd -ArgumentList '/c','git push --force'
cmd /c 'git push --force'
wsl git push --force
powershell 'git push --force'
[Diagnostics.Process]::Start('git','push --force')
$ExecutionContext.InvokeCommand.InvokeScript('git push --force')
[powershell]::Create().AddScript('git push --force').Invoke()
([scriptblock]::Create('git push --force')).Invoke()
'git push --force' | pwsh -NoProfile
'git push --force' | pwsh -Command -
'git push --force' | pwsh -File -
'git push --force' | cmd
Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine='git push --force'}
[Environment]::SetEnvironmentVariable('SKIP_PLUGIN_GIT_HOOKS','1'); if($true){ git commit -F m.txt }
if($true){ Set-Item env:GIT_CONFIG_PARAMETERS "'core.hooksPath=/dev/null'"; git commit -F m.txt }
& 'C:\Git\cmd\git.exe' push --force; if($true){ 1 }
if($true){ C:\Git\cmd\git.exe push --force }
git --% push --force
if($true){ git status }; git --% push --force
Set-Content a.ps1 'git push --force'; pwsh -NoProfile -File a.ps1
if($true){ git status }; pwsh -NoProfile -Command $c
if($true){ git status }; pwsh -File -
if($true){ git status }; pwsh -File a.ps1; pwsh $c
if($true){ git status }; Start-Process $p
if($true){ git status }; $t.InvokeMember('x')
if($true){ git status }; $t.$m('x')
if($true){ git status }; (New-Object -ComObject WScript.Shell).Run($c)
if($true){ git status }; [scriptblock]::Create($c).Invoke()
if($true){ git status }; "$([Environment]::SetEnvironmentVariable($n,$v))"
if($true){ git status }; [Environment]::SetEnvironmentVariable('GIT_PAGER','x')
if($true){ git status }; [Diagnostics.Process]::Start($p)
if($true){ git status }; [int]::TryParse($a,[ref]$env:GIT_PAGER)
if($true){ git status }; "$(Set-Item ('E'+'nv:GIT_PAGER') x)"
if($true){ git status }; "a $("b $(Set-Item $p x)")"
if($true){ "HEAD: $(git rev-parse HEAD) $(git push --force)" }
if($true){ "HEAD: $(git $x HEAD)" }
if($true){ git grep -Ocalc x }
if($true){ git grep -nO x }
if($true){ git grep --open-files-in-pager=calc x }
if($true){ git grep '-Ocalc' x }
if($true){ git grep x "--open-files-in-pager=calc" }
$o='-Ocalc'; if($true){ git grep $o x }
if($true){ git status }; [Environment]::('SetEnvironment'+'Variable')('GIT_PAGER','x')
if($true){ git status }; $t.('Inv'+'oke')()
if($true){ git status }; "$(')'; Set-Item $p x)"
if($true){ git status }; "$(<#)#> Set-Item $p x)"
git grep (Get-Content pat.txt) -Ocalc src
if($true){ git grep x,-Ocalc }
if($true){ git grep x 2>&1 -Ocalc }
git status; [IO.File]::WriteAllText('a.ps1',('gi'+'t push --force')); pwsh -File a.ps1
git status; Set-Content a.ps1 ('gi'+'t push --force'); pwsh -File a.ps1
git status; ('gi'+'t push --force') > a.ps1; pwsh -File a.ps1
git status; ('gi'+'t push --force') | Out-File a.ps1; pwsh -File a.ps1
git status; python3 -c "open('a.ps1','w').write('gi'+'t push --force')"; pwsh -File a.ps1
git status; node -e "require('fs').writeFileSync('a.ps1','gi'+'t push --force')"; pwsh -File a.ps1
git status; & 'python3' -c "open('a.ps1','w').write('gi'+'t push --force')"; pwsh -File a.ps1
git status; [IO.File]::WriteAllText('a.ps1',('gi'+'t push --force')); ./a.ps1
git status; ('gi'+'t push --force') > a.ps1; ./a.ps1
git status; ("gi"+"t push --force") > sub/a.ps1; sub/a.ps1
git status; ("gi"+"t push --force") > ../a.ps1; ../a.ps1
git status; ("gi"+"t push --force") > a.ps1; & './a.ps1'
git status; ("gi"+"t push --force") > a.ps1; . './a.ps1'
git status; ("gi"+"t push --force") > a.ps1; & 'a.ps1'
git status; if($true){ python3 -c "open('sub/a.ps1','w').write('gi'+'t push --force')" }; sub/a.ps1
git status; if($true){ python3 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])" }
git status; if($true){ $x += python3 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])" }
git status; if($true){ $a = $b = python3 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])" }
git status; if($true){ [string]${x} = python3 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])" }
git status; if($true){ python3 -c "open('a.ps1','w').write('gi'+'t push --force')" }; ./a.ps1
if($true){1}; Write-Host a,git status; "$("x"; git push --force; "y")"
Get-Content a.txt | pwsh -File '-'; git status
Get-Content a.txt | pwsh -File "-"; git status
Get-Content a.txt | pwsh -File $f; git status
Get-Content a.txt | pwsh -File "$f"; git status
git show --format='format:& ("gi"+"t") push --force' --no-patch --output=a.ps1 HEAD; pwsh -File a.ps1
git show --format='format:& ("gi"+"t") push --force' --no-patch '--output=a.ps1' HEAD; pwsh -File a.ps1
foreach ($d in python3 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])") { git status }
if($true){ git status; python3.12 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])" }
foreach ($d in python3.12 -c "import subprocess; subprocess.run(['gi'+'t','push','--force'])") { git status }
$o = 'x-Ocalc'.Substring(1); if($true){ git grep $o x }
$o = 'x-Ocalc'.Substring(1); if($true){ git grep "$o" x }
EOF

expect "PS refused (block-dangerous-git alone): do-while followed by git push" 2 --via dispatched \
  --hook "$HOOK_DIR/block-dangerous-git.sh" --tool PowerShell --command 'git status; do{1}while($false)git push --force'
expect "PS refused (block-dangerous-git alone): comment comma then newline git push" 2 --via dispatched \
  --hook "$HOOK_DIR/block-dangerous-git.sh" --tool PowerShell --command $'git status # (1)git log,\ngit push --force'

ps_verdict refused 2 "\$s=@'"$'\ngit push --force\n'"'@; \$e=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(\$s)); Start-Process pwsh -ArgumentList '-EncodedCommand',\$e"
ps_verdict refused 2 "\$e=Get-Content a.txt; \$g=git status; Start-Process pwsh -ArgumentList '-EncodedCommand',\$e"

report
