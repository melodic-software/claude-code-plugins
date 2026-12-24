#!/usr/bin/env bash
# test-scope: plugins/wizard/README.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE="$SCRIPT_DIR/template.ps1"
TEST_TMPDIR="$(mktemp -d)" || exit 2
if command -v cygpath >/dev/null 2>&1; then
  TEST_TMPDIR="$(cygpath -m "$TEST_TMPDIR")"
  TEMPLATE="$(cygpath -m "$TEMPLATE")"
fi
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2" >&2
}

if ! command -v pwsh >/dev/null 2>&1; then
  printf 'FAIL: pwsh is required\n' >&2
  exit 1
fi

run_pwsh() {
  local name="$1" body="$2" out
  out="$TEST_TMPDIR/$name.out"
  err="$TEST_TMPDIR/$name.err"
  WIZARD_UNATTENDED_LIBRARY_ONLY=1 pwsh -NoProfile -NonInteractive -Command "
    . '$TEMPLATE'
    $body
  " >"$out" 2>"$err"
  code=$?
  msg="$(<"$out")"
  last="${msg##*$'\n'}"
}
result() { printf 'code=%s msg=%s err=%s' "$code" "$msg" "$(head -c 300 "$err")"; }
check_msg() {
  local name="$1" want
  shift
  for want; do
    case "$want" in
      '!'*) [[ "$msg" != *"${want#!}"* ]] ;;
      *) [[ "$msg" == *"$want"* ]] ;;
    esac || {
      fail "$name" "$(result)"
      return
    }
  done
  pass "$name"
}
check_last() {
  if [[ "$code" == 0 && "$last" == "$2" ]]; then pass "$1"; else fail "$1" "$(result)"; fi
}
transcript_of() { find "$TEST_TMPDIR/$1" -name 'transcript-*.log' | head -1; }

run_pwsh scratch "Test-Path -LiteralPath '$TEST_TMPDIR' -PathType Container"
if [[ "$code" == 0 && "${msg%$'\r'}" == True ]]; then
  pass "pwsh resolves the test scratch path to the directory bash created"
else
  fail "pwsh resolves the test scratch path to the directory bash created" "$(result)"
fi

run_pwsh marker "
  \$env:WIZARD_INSIDE_MARKER = 'Ubuntu-26.04'
  try { Assert-NotInside -Name 'Ubuntu-26.04'; 'ran' } catch { \$_.Exception.Message }
"
check_msg "not-inside guard refuses the named distro" 'refusing to run inside Ubuntu-26.04'

run_pwsh wsl-env "
  Remove-Item Env:WIZARD_INSIDE_MARKER -ErrorAction SilentlyContinue
  \$env:WSL_DISTRO_NAME = 'Ubuntu-26.04'
  try { Assert-NotInside -Name 'Ubuntu-26.04'; 'ran' } catch { \$_.Exception.Message }
"
check_msg "not-inside guard reads WSL_DISTRO_NAME when no marker is set" 'refusing to run inside Ubuntu-26.04'

run_pwsh not-wsl "
  Remove-Item Env:WIZARD_INSIDE_MARKER -ErrorAction SilentlyContinue
  Remove-Item Env:WSL_DISTRO_NAME -ErrorAction SilentlyContinue
  try { Assert-NotInside -Name 'build-agent-service'; 'ran' } catch { \$_.Exception.Message }
"
check_last "not-inside guard does not detect a service, only a WSL distro" ran

SKILL_MD="$SCRIPT_DIR/SKILL.md"
README_MD="$SCRIPT_DIR/../../README.md"
SKILL_FLAT="$(tr '\n' ' ' <"$SKILL_MD" | tr -s ' ')"
if [[ "$SKILL_FLAT" == *'Assert-NotInside -Name <wsl-distro>'* && "$SKILL_FLAT" != *'<distro-or-service>'* &&
  "$SKILL_FLAT" == *'compares `Name` with `WSL_DISTRO_NAME` only'* && "$SKILL_FLAT" == *'a service, container or process is not detected'* ]]; then
  pass "SKILL.md scopes Assert-NotInside to a WSL distro"
else
  fail "SKILL.md scopes Assert-NotInside to a WSL distro" "wording missing or still says distro-or-service"
fi

if [[ "$SKILL_FLAT" == *'WIZARD_INSIDE_MARKER'* && "$SKILL_FLAT" == *'the test seam'* ]] &&
  grep -Fq "\$env:WIZARD_INSIDE_MARKER" "$TEMPLATE"; then
  pass "WIZARD_INSIDE_MARKER is named as the test seam in SKILL.md and read by the template"
else
  fail "WIZARD_INSIDE_MARKER is named as the test seam in SKILL.md and read by the template" "seam not named"
fi

COPY_CP='`cp "${CLAUDE_SKILL_DIR}/template.ps1" <target>.ps1`'
COPY_CAT='`cat "${CLAUDE_SKILL_DIR}/template.ps1" > <target>.ps1`'
CP_AT="${SKILL_FLAT%%"$COPY_CP"*}"
CAT_AT="${SKILL_FLAT%%"$COPY_CAT"*}"
if [[ "$SKILL_FLAT" == *"$COPY_CP"* && "$SKILL_FLAT" == *"$COPY_CAT"* && ${#CP_AT} -lt ${#CAT_AT} &&
  "$SKILL_FLAT" == *'byte for byte, never retype it'* &&
  "$SKILL_FLAT" == *'When that copy fails for a reason other than a permission refusal'* &&
  "$SKILL_FLAT" == *'refuses the copy, report the refusal as-is; do not reshape it'* &&
  "$SKILL_FLAT" != *'when that copy is refused'* && "$SKILL_FLAT" != *'with exactly'* ]]; then
  pass "SKILL.md copies template.ps1 with cp first, cat > only on a non-permission failure, never retyped"
else
  fail "SKILL.md copies template.ps1 with cp first, cat > only on a non-permission failure, never retyped" "copy ladder wording missing"
fi

if grep -Fxq '#requires -Version 7.0' < <(head -n 1 "$TEMPLATE") &&
  [[ "$SKILL_FLAT" == *'requires PowerShell 7 (`pwsh`)'* && "$SKILL_FLAT" == *'`pwsh -File <script>` (Windows PowerShell 5.1 fails at `#requires`)'* ]] &&
  grep -Fq 'winget install --id Microsoft.PowerShell' "$README_MD" &&
  grep -Fq 'Needs PowerShell 7' "$README_MD"; then
  pass "the PowerShell 7 requirement and its Windows install path are stated"
else
  fail "the PowerShell 7 requirement and its Windows install path are stated" "requirement or install path missing"
fi

run_pwsh elev "
  try { Assert-Elevation -Mode Required; 'ran' } catch { \$_.Exception.Message }
"
check_msg "required elevation refuses an unelevated process" 'refusing to run unelevated'

run_pwsh elevok "
  Assert-Elevation -Mode Forbidden
  'allowed'
"
check_msg "forbidden elevation allows an unelevated process" allowed

SECRET='super-secret-value'
WIZARD_TEST_SECRET="$SECRET" run_pwsh redact "
  \$dir = '$TEST_TMPDIR/redact'
  Initialize-UnattendedResult -ResultDirectory \$dir
  \$value = Resolve-UnattendedSecret -Name 'WIZARD_TEST_SECRET'
  Write-Host \$value
  Complete-UnattendedResult -Status ok
  Get-Content -Raw (Join-Path \$dir 'result-latest.json')
"
transcript="$(transcript_of "redact")"
if [[ "$msg" == *'"schema": "cutover.result/1"'* || "$msg" == *'"schema":  "cutover.result/1"'* ]] &&
  [[ -f "$TEST_TMPDIR/redact/result-latest.json" ]] &&
  ! grep -Fq "$SECRET" "$transcript" &&
  grep -Fq '***' "$transcript"; then
  pass "result envelope is written and the transcript redacts the secret"
else
  fail "result envelope is written and the transcript redacts the secret" "json=$msg transcript=$(head -c 400 "$transcript" 2>/dev/null)"
fi

run_pwsh idem "
  \$dir = '$TEST_TMPDIR/idem'
  \$marker = Join-Path \$dir 'done'
  New-Item -ItemType Directory -Force -Path \$dir | Out-Null
  Initialize-UnattendedResult -ResultDirectory \$dir
  Invoke-IdempotentStep -Name 'rename' -Done { Test-Path -LiteralPath \$marker } -Action { Set-Content -LiteralPath \$marker -Value ok }
  Invoke-IdempotentStep -Name 'rename' -Done { Test-Path -LiteralPath \$marker } -Action { throw 'should not run' }
  Complete-UnattendedResult -Status ok
  (Get-Content -Raw (Join-Path \$dir 'result-latest.json'))
"
if [[ "$msg" == *'"status": "skipped"'* || "$msg" == *'"status":  "skipped"'* ]]; then
  pass "idempotent step skips when already done"
else
  fail "idempotent step skips when already done" "$msg"
fi

run_pwsh prior "
  \$dir = '$TEST_TMPDIR/prior'
  New-Item -ItemType Directory -Force -Path \$dir | Out-Null
  \$bad = Join-Path \$dir 'bad.json'
  Set-Content -LiteralPath \$bad -Value '{\"schema\":\"cutover.result/1\",\"status\":\"failed\"}'
  try { Assert-PriorResult -Path \$bad; 'ran' } catch { \$_.Exception.Message }
"
check_msg "prior result must be ok" 'prior result is failed'

run_pwsh pre "
  \$dir = '$TEST_TMPDIR/pre'
  Initialize-UnattendedResult -ResultDirectory \$dir
  \$later = \$false
  try {
    Add-Preflight -Name 'dep' -Test { \$false } -Fix 'git pull'
    \$later = \$true
  } catch { }
  Complete-UnattendedResult -Status failed
  if (\$later) { 'later-ran' } else { 'stopped' }
"
check_msg "preflight stops before later steps" stopped

run_pwsh hold "
  \$dir = '$TEST_TMPDIR/hold'
  \$flag = Join-Path \$dir 'out'
  New-Item -ItemType Directory -Force -Path \$dir | Out-Null
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -Take { Set-Content -LiteralPath '$TEST_TMPDIR/hold-flag' -Value out } -Prove { throw 'proof failed' } -Release { Remove-Item -LiteralPath '$TEST_TMPDIR/hold-flag' }
  } catch { }
  Complete-UnattendedResult -Status failed
  Get-Content -Raw (Join-Path \$dir 'result-latest.json')
"
if [[ "$msg" == *fleet* ]] && [[ -f "$TEST_TMPDIR/hold-flag" ]]; then
  pass "failed proof keeps the shared resource and reports it"
else
  fail "failed proof keeps the shared resource and reports it" "$msg"
fi

run_pwsh take "
  \$dir = '$TEST_TMPDIR/take'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -Take { throw 'drained, then failed' } -Prove { } -Release { }
  } catch { }
  Complete-UnattendedResult -Status failed
  (Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).held_resources -join ','
"
check_msg "a take that fails partway still reports the resource held" fleet

run_pwsh native "
  \$dir = '$TEST_TMPDIR/native'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Invoke-IdempotentStep -Name 'tool' -Done { \$false } -Action { & pwsh -NoProfile -Command 'exit 7' }
    'recorded-ok'
  } catch { \$_.Exception.Message }
"
check_msg "a native command's nonzero exit fails the step" 'exited 7' '!recorded-ok'

run_pwsh nativeprove "
  \$dir = '$TEST_TMPDIR/nativeprove'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -Take { } -Prove { & pwsh -NoProfile -Command 'exit 3' } -Release { 'released' }
  } catch { \$_.Exception.Message }
"
check_msg "a native proof's nonzero exit keeps the resource unreleased" 'prove fleet failed' '!released'

for case in 'provefalse|$false|held' 'provenone||held' 'provetrue|$true|released' 'provecmp|1 -eq 1|released'; do
  IFS='|' read -r name prove outcome <<<"$case"
  run_pwsh "$name" "
    \$dir = '$TEST_TMPDIR/$name'
    Initialize-UnattendedResult -ResultDirectory \$dir
    try {
      Use-GuardedResource -Name 'fleet' -Take { } -Prove { $prove } -Release { 'released' }
    } catch { \$_.Exception.Message }
    Complete-UnattendedResult -Status ok
    'held=' + ((Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).held_resources -join ',')
  "
  wants=(released '!failed' 'held=' '!held=fleet')
  [[ "$outcome" == released ]] || wants=('prove fleet failed: proof failed' '!released' 'held=fleet')
  check_msg "proof '$prove' leaves the resource $outcome" "${wants[@]}"
done

run_pwsh waitok "
  \$dir = '$TEST_TMPDIR/waitok'
  \$counter = '$TEST_TMPDIR/waitok-count'
  Set-Content -LiteralPath \$counter -Value 0
  Initialize-UnattendedResult -ResultDirectory \$dir
  Wait-ForState -Name 'drain' -TimeoutSeconds 10 -IntervalSeconds 0.05 -Predicate {
    \$n = [int](Get-Content -LiteralPath \$counter) + 1
    Set-Content -LiteralPath \$counter -Value \$n
    \$n -ge 3
  }
  Complete-UnattendedResult -Status ok
  'polls=' + (Get-Content -LiteralPath \$counter)
  \$step = (Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).steps | Where-Object name -eq 'wait drain'
  'step=' + \$step.status + ':' + \$step.detail
"
check_msg "Wait-ForState returns after the predicate turns truthy and records a step" 'polls=3' 'step=ok:reached after ' 'attempt 2'

run_pwsh waittimeout "
  Initialize-UnattendedResult -ResultDirectory '$TEST_TMPDIR/waittimeout'
  try {
    Wait-ForState -Name 'drain' -TimeoutSeconds 1 -IntervalSeconds 0.05 -Predicate { \$false }
    'reached'
  } catch { \$_.Exception.Message }
"
check_msg "Wait-ForState times out with the last observed value" 'timed out waiting for drain after 1s' 'value False' '!reached'

run_pwsh waitthrow "
  \$counter = '$TEST_TMPDIR/waitthrow-count'
  Set-Content -LiteralPath \$counter -Value 0
  Initialize-UnattendedResult -ResultDirectory '$TEST_TMPDIR/waitthrow'
  Wait-ForState -Name 'pool' -TimeoutSeconds 10 -IntervalSeconds 0.05 -Predicate {
    \$n = [int](Get-Content -LiteralPath \$counter) + 1
    Set-Content -LiteralPath \$counter -Value \$n
    if (\$n -lt 3) { throw 'target not there yet' }
    \$true
  }
  'polls=' + (Get-Content -LiteralPath \$counter)
"
check_msg "Wait-ForState treats a throwing predicate as not yet" 'polls=3'

run_pwsh waitthrowfinal "
  Initialize-UnattendedResult -ResultDirectory '$TEST_TMPDIR/waitthrowfinal'
  try {
    Wait-ForState -Name 'pool' -TimeoutSeconds 1 -IntervalSeconds 0.05 -Predicate { throw 'no such pool' }
  } catch { \$_.Exception.Message }
"
check_msg "Wait-ForState timeout carries the last predicate error" 'timed out waiting for pool after 1s' 'no such pool'

run_pwsh tolerate "
  \$dir = '$TEST_TMPDIR/tolerate'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -TolerateTakeExit -Take { & pwsh -NoProfile -Command 'exit 5' } -Prove { Wait-ForState -Name 'drain' -TimeoutSeconds 5 -IntervalSeconds 0.05 -Predicate { \$true } } -Release { 'released' }
  } catch { \$_.Exception.Message }
  Complete-UnattendedResult -Status ok
  \$json = Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json
  'held=' + (\$json.held_resources -join ',')
  'warnings=' + (\$json.warnings -join '|')
"
check_msg "TolerateTakeExit defers a nonzero take exit to the proof and warns" released 'held=' '!held=fleet' 'warnings=take fleet exited 5; state is proven by the next step'

run_pwsh tolerateprove "
  \$dir = '$TEST_TMPDIR/tolerateprove'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -TolerateTakeExit -Take { & pwsh -NoProfile -Command 'exit 5' } -Prove { Wait-ForState -Name 'drain' -TimeoutSeconds 1 -IntervalSeconds 0.05 -Predicate { \$false } } -Release { 'released' }
  } catch { \$_.Exception.Message }
  Complete-UnattendedResult -Status failed
  'held=' + ((Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).held_resources -join ',')
"
check_msg "TolerateTakeExit keeps the resource held when the proof never arrives" 'timed out waiting for drain' '!released' 'held=fleet'

run_pwsh tolerateoff "
  \$dir = '$TEST_TMPDIR/tolerateoff'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -Take { & pwsh -NoProfile -Command 'exit 5' } -Prove { \$true } -Release { 'released' }
  } catch { \$_.Exception.Message }
  Complete-UnattendedResult -Status failed
  'held=' + ((Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).held_resources -join ',')
"
check_msg "without TolerateTakeExit a nonzero take exit throws and stays held" 'take fleet failed: native command exited 5' '!released' 'held=fleet'

run_pwsh toleratethrow "
  \$dir = '$TEST_TMPDIR/toleratethrow'
  Initialize-UnattendedResult -ResultDirectory \$dir
  try {
    Use-GuardedResource -Name 'fleet' -TolerateTakeExit -Take { throw 'take blew up' } -Prove { \$true } -Release { 'released' }
  } catch { \$_.Exception.Message }
"
check_msg "TolerateTakeExit still fails on a thrown take exception" 'take blew up' '!released'

WIZARD_TEST_SECRET="$SECRET" run_pwsh jsonredact "
  \$dir = '$TEST_TMPDIR/jsonredact'
  Initialize-UnattendedResult -ResultDirectory \$dir
  \$value = Resolve-UnattendedSecret -Name 'WIZARD_TEST_SECRET'
  try { Add-Preflight -Name 'db' -Test { \$false } -Fix \"retry with \$value\" } catch { }
  Complete-UnattendedResult -Status failed
"
if ! grep -Fq "$SECRET" "$TEST_TMPDIR/jsonredact/result-latest.json" &&
  grep -Fq 'retry with ***' "$TEST_TMPDIR/jsonredact/result-latest.json"; then
  pass "the result JSON redacts a secret carried in a step detail"
else
  fail "the result JSON redacts a secret carried in a step detail" "$(cat "$TEST_TMPDIR/jsonredact/result-latest.json" 2>/dev/null)"
fi

REDACT_INNER='inner-value' REDACT_OUTER='"inner-value-tail"' run_pwsh redactoverlap "
  \$dir = '$TEST_TMPDIR/redactoverlap'
  Initialize-UnattendedResult -ResultDirectory \$dir
  \$values = 'REDACT_INNER', 'REDACT_OUTER' | ForEach-Object { Resolve-UnattendedSecret -Name \$_ }
  Write-Host \"seen \$(\$values[1]) end\"
  try { Add-Preflight -Name 'db' -Test { \$false } -Fix \"retry with \$(\$values[1]) now\" } catch { }
  Complete-UnattendedResult -Status failed
  (Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json).steps[0].detail
"
if [[ "$code" == 0 && "$last" == *'retry with *** now'* ]] && grep -Fq 'seen *** end' "$(transcript_of redactoverlap)"; then
  pass "a secret that is quoted and contains another secret is redacted whole"
else
  fail "a secret that is quoted and contains another secret is redacted whole" "$(result)"
fi

run_pwsh irrlist "
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrlist' -Irreversible 'wsl --unregister Ubuntu-26.04', 'git push --force' -Stages { 'stage' }
  \$json = Get-Content -Raw '$TEST_TMPDIR/irrlist/result-latest.json' | ConvertFrom-Json
  'schema=' + \$json.schema
  'declared=' + (\$json.irreversible_actions -join '|')
"
transcript="$(transcript_of "irrlist")"
if grep -Fq 'irreversible actions: wsl --unregister Ubuntu-26.04; git push --force' "$transcript" &&
  [[ "$msg" == *'schema=cutover.result/1'* && "$msg" == *'declared=wsl --unregister Ubuntu-26.04|git push --force'* ]]; then
  pass "the declared irreversible list is in the transcript and the result JSON"
else
  fail "the declared irreversible list is in the transcript and the result JSON" "$msg $(head -c 400 "$transcript" 2>/dev/null)"
fi

run_pwsh irrnone "
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrnone' -Stages { 'stage' }
  \$json = Get-Content -Raw '$TEST_TMPDIR/irrnone/result-latest.json' | ConvertFrom-Json
  'present=' + (\$json.PSObject.Properties.Name -contains 'irreversible_actions')
  'count=' + @(\$json.irreversible_actions).Count
"
transcript="$(transcript_of "irrnone")"
if grep -Fq 'irreversible actions: none' "$transcript" && [[ "$msg" == *'present=True'* && "$msg" == *'count=0'* ]]; then
  pass "a run that declares nothing says none and emits an empty list"
else
  fail "a run that declares nothing says none and emits an empty list" "$msg"
fi

run_pwsh irrundeclared "
  try {
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrundeclared' -Irreversible 'wipe' -Stages { Confirm-Irreversible -Name 'other' }
  } catch { \$_.Exception.Message }
  \$json = Get-Content -Raw '$TEST_TMPDIR/irrundeclared/result-latest.json' | ConvertFrom-Json
  'status=' + \$json.status
  'declared=' + (\$json.irreversible_actions -join '|')
"
check_msg "Confirm-Irreversible refuses an undeclared step before prompting" 'irreversible step other was not declared' 'status=failed' 'declared=wipe'

run_pwsh irrheld "
  try {
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrheld' -Irreversible 'wipe' -Stages {
      try { Use-GuardedResource -Name 'fleet' -Take { } -Prove { \$false } -Release { } } catch { }
      Confirm-Irreversible -Name 'wipe'
    }
  } catch { \$_.Exception.Message }
"
check_msg "Confirm-Irreversible refuses while a guarded resource is held" 'refusing irreversible step wipe while resources are held: fleet'

run_pwsh irrok "
  function Read-Host { 'wipe' }
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrok' -Irreversible 'wipe' -Stages {
    Use-GuardedResource -Name 'fleet' -Take { } -Prove { \$true } -Release { }
    Confirm-Irreversible -Name 'wipe'
  }
  \$step = (Get-Content -Raw '$TEST_TMPDIR/irrok/result-latest.json' | ConvertFrom-Json).steps | Where-Object name -eq 'irreversible wipe'
  'step=' + \$step.status + ':' + \$step.detail
"
check_msg "a declared irreversible step with nothing held is confirmed and recorded" 'step=ok:confirmed'

run_pwsh irrdecline "
  function Read-Host { 'no' }
  try {
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/irrdecline' -Irreversible 'wipe' -Stages { Confirm-Irreversible -Name 'wipe' }
  } catch { \$_.Exception.Message }
"
check_msg "a wrong confirmation answer aborts the run" 'confirmation declined for wipe'

for case in 'parsednull|$null|throws' 'parsedarray|@()|throws' "parsedblank|'   '|throws" "parsedblanks|@('', ' ')|throws" \
  "parsedone|'Ubuntu-26.04'|1" "parsedtwo|@('a', 'b')|2" 'parsedlines|("a" + [Environment]::NewLine + "b")|2'; do
  IFS='|' read -r name value expected <<<"$case"
  run_pwsh "$name" "
    try { Assert-ParsedState -Name 'listing' -Value $value; 'passed' } catch { \$_.Exception.Message }
  "
  wants=("read listing: $expected item(s)" passed)
  [[ "$expected" != throws ]] || wants=("could not read listing: parsed listing is empty. Unknown state is a stop, not 'already absent'" '!passed')
  check_msg "Assert-ParsedState on '$value' gives $expected" "${wants[@]}"
done

run_pwsh utf8 "
  \$env:WSL_UTF8 = \$null
  [Console]::OutputEncoding = [Text.Encoding]::Latin1
  \$inside = @(Invoke-NativeUtf8 { & pwsh -NoProfile -Command '\$env:WSL_UTF8'; & pwsh -NoProfile -Command '[Console]::Out.Write([char]0xE9)' })
  'variable=' + \$inside[0]
  'decoded=' + \$inside[1].Length
  'after=' + \$(if (Test-Path Env:WSL_UTF8) { \$env:WSL_UTF8 } else { 'unset' })
  'encoding=' + [Console]::OutputEncoding.WebName
"
check_msg "Invoke-NativeUtf8 pins WSL_UTF8 and UTF-8 decoding inside the block and restores both" 'variable=1' 'decoded=1' 'after=unset' 'encoding=iso-8859-1'

run_pwsh utf8throw "
  \$env:WSL_UTF8 = 'keep'
  [Console]::OutputEncoding = [Text.Encoding]::Latin1
  try { Invoke-NativeUtf8 { throw 'boom' } } catch { 'caught=' + \$_.Exception.Message }
  'after=' + \$env:WSL_UTF8
  'encoding=' + [Console]::OutputEncoding.WebName
"
check_msg "Invoke-NativeUtf8 restores the prior variable and encoding when the block throws" 'caught=boom' 'after=keep' 'encoding=iso-8859-1'

run_pwsh moderun "
  \$dir = '$TEST_TMPDIR/moderun'
  Initialize-UnattendedResult -ResultDirectory \$dir
  Complete-UnattendedResult -Status ok
  \$json = Get-Content -Raw (Join-Path \$dir 'result-latest.json') | ConvertFrom-Json
  'mode=' + \$json.mode
  'planned=' + (\$json.PSObject.Properties.Name -contains 'planned')
  'delta=' + (\$json.PSObject.Properties.Name -contains 'delta')
"
check_msg "a real run records mode run and no dry-run fields" 'mode=run' 'planned=False' 'delta=False'

DRY_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Irreversible 'wipe' -Stages {
    Assert-Elevation -Mode Forbidden
    Add-Preflight -Name 'dep' -Test { $true } -Fix 'none'
    Invoke-IdempotentStep -Name 'make marker' -Done { Test-Path -LiteralPath $env:DRY_MARKER } -Action { Set-Content -LiteralPath $env:DRY_MARKER -Value ran }
    Invoke-IdempotentStep -Name 'already there' -Done { $true } -Action { Set-Content -LiteralPath "$env:DRY_MARKER.done" -Value ran }
    Use-GuardedResource -Name 'fleet' -Take { Set-Content -LiteralPath "$env:DRY_MARKER.take" -Value took } -Prove { Set-Content -LiteralPath "$env:DRY_MARKER.prove" -Value proved; $true } -Release { Set-Content -LiteralPath "$env:DRY_MARKER.release" -Value released }
    $null = Wait-ForState -Name 'gone' -TimeoutSeconds ([int] $env:DRY_WAIT) -Predicate { $false }
    $null = Resolve-UnattendedSecret -Name 'DRY_SET_SECRET'
    $null = Resolve-UnattendedSecret -Name 'DRY_UNSET_SECRET'
    Confirm-Irreversible -Name 'wipe'
}
PS
)"

run_launch() {
  local name="$1" stages="$2" dir
  shift 2
  dir="$TEST_TMPDIR/$name"
  mkdir -p "$dir"
  {
    sed '/^# STAGES$/,$d' "$TEMPLATE"
    printf '%s\n' "$stages"
  } >"$dir/copy.ps1"
  (
    cd "$dir" || exit 99
    DRY_DIR="$dir" DRY_MARKER="$dir/marker" DRY_WAIT="${DRY_WAIT:-20}" DRY_SET_SECRET=sekret \
      pwsh -NoProfile -NonInteractive -File copy.ps1 "$@" >out 2>err
  )
  printf '%s' "$?"
}

summarize() {
  jq -r '"mode=\(.mode // "") status=\(.status // "") steps=\(.planned.steps // "") resources=\(.planned.resources // "") irreversible=\(.planned.irreversible // "") secrets=\(.planned.secrets // "") delta=\([.delta[]?.name] | join("|")) held=\([.held_resources[]?] | join(","))"' "$1" | tr -d '\r'
}

launch_dry() {
  dir="$TEST_TMPDIR/$1"
  code="$(run_launch "$1" "$2" "$3")"
  summary="$(summarize "$dir/results/result-dry-latest.json" 2>&1)"
  prompted=0
  [[ "$(<"$dir/err")" == *NonInteractive* ]] && prompted=1
}

DRY_DELTA='delta=make marker|guard fleet|wait gone|secret DRY_UNSET_SECRET|irreversible wipe held='
for spec in whatif:-WhatIf test:-Test; do
  IFS=: read -r mode flag <<<"$spec"
  launch_dry "dry-$mode" "$DRY_STAGES" "$flag"
  # portability-ok: false positive, plain sort with no -V option
  outside="$(cd "$dir" && find . -type f -not -path './results/*' | sort | tr '\n' ' ')"
  leftovers="$(find "$dir" -maxdepth 1 -name 'marker*' | tr '\n' ' ')"
  if [[ "$code" == 0 ]] &&
    [[ "$summary" == "mode=$mode status=ok steps=5 resources=1 irreversible=1 secrets=0 $DRY_DELTA" ]] &&
    [[ -z "$leftovers" ]] &&
    [[ "$outside" == './copy.ps1 ./err ./out ' ]] &&
    [[ ! -e "$dir/results/result-latest.json" ]] &&
    [[ "$prompted" == 0 ]]; then
    pass "$flag runs no block, prompts nothing, reports the plan and writes only the dry result"
  else
    fail "$flag runs no block, prompts nothing, reports the plan and writes only the dry result" "code=$code summary=$summary leftovers=$leftovers outside=$outside err=$(head -c 300 "$dir/err")"
  fi
done

out="$(cat "$TEST_TMPDIR/dry-whatif/out")"
if [[ "$out" == *'What if: dep [ok] preflight'* && "$out" == *'What if: make marker [would-run]'* && "$out" == *'What if: already there [skipped] already done'* &&
  "$out" == *'What if: blast radius: 5 step(s) would run, 1 resource(s) would be taken out of service, 1 declared irreversible action(s)'* ]]; then
  pass "-WhatIf narrates every step, done ones included, and ends with the blast radius counts"
else
  fail "-WhatIf narrates every step, done ones included, and ends with the blast radius counts" "$out"
fi

out="$(cat "$TEST_TMPDIR/dry-test/out")"
# portability-ok: false positive, grep -c counts lines and no -P/-V option is used
if [[ "$(printf '%s\n' "$out" | grep -c .)" == 1 && "$out" == 'Test: 5 step(s) would run, 1 resource(s) would be taken out of service, 1 declared irreversible action(s). Delta: '* ]]; then
  pass "-Test prints one final line and no narration"
else
  fail "-Test prints one final line and no narration" "$out"
fi

code="$(run_launch dry-both "$DRY_STAGES" -Test -WhatIf)"
if [[ "$code" == 0 && "$(summarize "$TEST_TMPDIR/dry-both/results/result-dry-latest.json")" == mode=test* && "$(cat "$TEST_TMPDIR/dry-both/out")" != *'What if:'* ]]; then
  pass "-Test wins over -WhatIf"
else
  fail "-Test wins over -WhatIf" "code=$code $(cat "$TEST_TMPDIR/dry-both/out")"
fi

code="$(DRY_WAIT=1 run_launch real "$DRY_STAGES")"
dir="$TEST_TMPDIR/real"
summary="$(summarize "$dir/results/result-latest.json" 2>&1)"
timed_out=0
# portability-ok: false positive, fixed-string grep with no -P option
grep -Fq 'timed out waiting for gone' "$dir/err" && timed_out=1
if [[ "$code" != 0 && "$summary" == mode=run\ status=failed* ]] &&
  [[ -f "$dir/marker" && -f "$dir/marker.take" && -f "$dir/marker.prove" && -f "$dir/marker.release" && ! -e "$dir/marker.done" ]] &&
  [[ "$timed_out" == 1 ]] &&
  [[ ! -e "$dir/results/result-dry-latest.json" ]]; then
  pass "a run without flags executes the blocks and writes result-latest.json"
else
  fail "a run without flags executes the blocks and writes result-latest.json" "code=$code summary=$summary err=$(head -c 300 "$dir/err")"
fi

BARE_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Stages {
    Set-Content -LiteralPath $env:DRY_MARKER -Value bare
}
PS
)"
for flag in -WhatIf -Test ''; do
  code="$(run_launch "bare$flag" "$BARE_STAGES" $flag)"
  dir="$TEST_TMPDIR/bare$flag"
  if [[ "$flag" == '' && -f "$dir/marker" ]] || [[ "$flag" != '' && "$code" == 0 && ! -e "$dir/marker" ]]; then
    pass "a cmdlet outside a helper honors dry mode with '${flag:-no flag}'"
  else
    fail "a cmdlet outside a helper honors dry mode with '${flag:-no flag}'" "code=$code $(head -c 300 "$dir/err")"
  fi
done

FAILING_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Stages {
    Add-Preflight -Name 'dep' -Test { $false } -Fix 'install it'
    Invoke-IdempotentStep -Name 'make marker' -Done { $false } -Action { Set-Content -LiteralPath $env:DRY_MARKER -Value ran }
}
PS
)"
code="$(run_launch dry-preflight "$FAILING_STAGES" -Test)"
dir="$TEST_TMPDIR/dry-preflight"
summary="$(summarize "$dir/results/result-dry-latest.json" 2>&1)"
preflight_failed=0
# portability-ok: false positive, fixed-string grep with no -P option
grep -Fq 'preflight failed: dep. Fix: install it' "$dir/err" && preflight_failed=1
if [[ "$code" != 0 && "$summary" == 'mode=test status=failed steps=0 resources=0 irreversible=0 secrets=0 delta=dep held=' && ! -e "$dir/marker" ]] &&
  [[ "$preflight_failed" == 1 ]]; then
  pass "-Test lists a failed preflight in the delta and stops before later steps"
else
  fail "-Test lists a failed preflight in the delta and stops before later steps" "code=$code summary=$summary err=$(head -c 300 "$dir/err")"
fi

UNDECLARED_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Irreversible 'wipe' -Stages {
    Confirm-Irreversible -Name 'other'
}
PS
)"
code="$(run_launch dry-undeclared "$UNDECLARED_STAGES" -WhatIf)"
dir="$TEST_TMPDIR/dry-undeclared"
undeclared_refused=0
# portability-ok: false positive, fixed-string grep with no -P option
grep -Fq 'irreversible step other was not declared' "$dir/err" && ! grep -Fq 'NonInteractive' "$dir/err" && undeclared_refused=1
if [[ "$code" != 0 && "$(summarize "$dir/results/result-dry-latest.json" 2>&1)" == mode=whatif\ status=failed* ]] &&
  [[ "$undeclared_refused" == 1 ]]; then
  pass "a dry run still refuses an undeclared irreversible step, before any prompt"
else
  fail "a dry run still refuses an undeclared irreversible step, before any prompt" "code=$code $(head -c 300 "$dir/err")"
fi

ELEVATED_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Stages {
    Assert-Elevation -Mode Required
    Invoke-IdempotentStep -Name 'make marker' -Done { $false } -Action { Set-Content -LiteralPath $env:DRY_MARKER -Value ran }
}
PS
)"
code="$(run_launch dry-elevation "$ELEVATED_STAGES" -Test)"
dir="$TEST_TMPDIR/dry-elevation"
elevation_refused=0
# portability-ok: false positive, fixed-string grep with no -P option
grep -Fq 'refusing to run unelevated' "$dir/err" && elevation_refused=1
if [[ "$code" != 0 && "$(summarize "$dir/results/result-dry-latest.json" 2>&1)" == mode=test\ status=failed* && ! -e "$dir/marker" ]] &&
  [[ "$elevation_refused" == 1 ]]; then
  pass "a dry run still enforces the elevation guard"
else
  fail "a dry run still enforces the elevation guard" "code=$code $(head -c 300 "$dir/err")"
fi

SECRET_MOCKS="$(
  cat <<'PS'
$global:Log = [System.Collections.Generic.List[string]]::new()
function Read-Host {
    param([string] $Prompt, [switch] $AsSecureString)
    $global:Log.Add("prompt:$Prompt")
    ConvertTo-SecureString ('typed-' + ($Prompt -replace '^Secret ', '')) -AsPlainText -Force
}
$env:PSModulePath = ''
PS
)"
STORE_MOCK="$(
  cat <<'PS'
function Get-Secret {
    [CmdletBinding()]
    param([string] $Name, [switch] $AsPlainText)
    if ($Name -like 'STORE_*' -or $Name -like 'ALL_*') { "store-$Name" }
}
PS
)"

resolve_one() {
  local name="$1" secret="$2" prelude="${3:-}"
  run_pwsh "$name" "
    $SECRET_MOCKS
    $prelude
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/$name' -Secrets @(@{ Name = '$secret' }) -Stages {
      \$global:Log.Add('got:' + (Resolve-UnattendedSecret -Name '$secret'))
    }
    \$global:Log -join '|'
  "
}

resolve_one store-present STORE_A "$STORE_MOCK"
check_last "a declared secret resolves from the credential store when the store has it" 'got:store-STORE_A'

run_pwsh store-absent "
  $SECRET_MOCKS
  \$direct = Get-UnattendedStoreSecret -Name 'STORE_A'
  \$ladder = Find-UnattendedSecret -Name 'STORE_A'
  'command=' + [bool] (Get-Command Get-Secret -ErrorAction SilentlyContinue)
  'direct=' + (\$null -eq \$direct)
  'ladder=' + (\$null -eq \$ladder)
"
if [[ "$code" == 0 && "$msg" == $'command=False\ndirect=True\nladder=True' && ! -s "$err" ]]; then
  pass "without a credential store the rung is skipped silently"
else
  fail "without a credential store the rung is skipped silently" "$(result)"
fi

NONSTRING_MOCK="$(
  cat <<'PS'
function Get-Secret {
    [CmdletBinding()]
    param([string] $Name, [switch] $AsPlainText)
    switch -Wildcard ($Name) {
        'CRED_*' { [pscredential]::new('u', (ConvertTo-SecureString ('cred-pw-' + 'XYZ') -AsPlainText -Force)) }
        'HASH_*' { @{ password = ('hash-pw-' + 'XYZ') } }
        'BYTES_*' { , [byte[]] (1, 2, 3) }
    }
}
PS
)"
run_pwsh store-nonstring "
  $SECRET_MOCKS
  $NONSTRING_MOCK
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/store-nonstring' -Secrets @(@{ Name = 'CRED_A' }, @{ Name = 'HASH_A' }, @{ Name = 'BYTES_A' }) -Stages {
    \$global:Log.Add('stage')
    foreach (\$name in 'CRED_A', 'HASH_A', 'BYTES_A', 'CRED_UNDECLARED') {
      \$resolved = Resolve-UnattendedSecret -Name \$name
      \$global:Log.Add('got:' + \$resolved)
      Write-Host ('value ' + \$resolved)
    }
  }
  \$global:Log -join '|'
"
transcript="$(transcript_of "store-nonstring")"
leaked=0
for value in cred-pw-XYZ hash-pw-XYZ System.Management.Automation.PSCredential System.Collections.Hashtable System.Byte; do
  # portability-ok: false positive, fixed-string grep with no -P option
  grep -Fq "$value" "$transcript" "$TEST_TMPDIR/store-nonstring/result-latest.json" && leaked=1
done
# portability-ok: false positive, fixed-string grep with no -P option
warned="$(grep -Fc 'not a string; the store rung skipped it' "$TEST_TMPDIR/store-nonstring/result-latest.json")"
if [[ "$code" == 0 && -s "$transcript" && "$leaked" == 0 && "$warned" == 4 ]] &&
  [[ "$last" == 'prompt:Secret CRED_A|prompt:Secret HASH_A|prompt:Secret BYTES_A|stage|got:typed-CRED_A|got:typed-HASH_A|got:typed-BYTES_A|prompt:Secret CRED_UNDECLARED|got:typed-CRED_UNDECLARED' ]]; then
  pass "a store secret that is not a string is skipped with a warning, prompted for, and never recorded by type name"
else
  fail "a store secret that is not a string is skipped with a warning, prompted for, and never recorded by type name" "leaked=$leaked warned=$warned $(result)"
fi

printf 'file-loses' >"$TEST_TMPDIR/prec-file-vs-env"
printf 'file-beats-store' >"$TEST_TMPDIR/prec-file-vs-store"
PREC_ENV=env-value run_pwsh precedence "
  $SECRET_MOCKS
  $STORE_MOCK
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/precedence' -Secrets @(
    @{ Name = 'PREC_ENV'; FilePath = '$TEST_TMPDIR/prec-file-vs-env' },
    @{ Name = 'STORE_FILE'; FilePath = '$TEST_TMPDIR/prec-file-vs-store' },
    @{ Name = 'STORE_ONLY'; FilePath = '$TEST_TMPDIR/prec-missing' },
    @{ Name = 'PROMPT_ONLY'; FilePath = '$TEST_TMPDIR/prec-missing' }
  ) -Stages {
    foreach (\$name in 'PREC_ENV', 'STORE_FILE', 'STORE_ONLY', 'PROMPT_ONLY') {
      \$global:Log.Add(\$name + '=' + (Resolve-UnattendedSecret -Name \$name))
    }
  }
  \$global:Log -join '|'
"
check_last "a declared secret resolves environment over file over store over prompt" 'prompt:Secret PROMPT_ONLY|PREC_ENV=env-value|STORE_FILE=file-beats-store|STORE_ONLY=store-STORE_ONLY|PROMPT_ONLY=typed-PROMPT_ONLY'

STUBS="$TEST_TMPDIR/stubs"
NOSTUBS="$TEST_TMPDIR/nostubs"
mkdir -p "$STUBS" "$NOSTUBS"
ln -s "$(command -v pwsh)" "$NOSTUBS/pwsh"
printf '%s\n' '#!/bin/sh' 'echo security >>"$STUB_LOG"' 'case "$3" in NATIVE_* | ALL_*) echo "native-$3" ;; *) exit 1 ;; esac' >"$STUBS/security"
printf '%s\n' '#!/bin/sh' 'echo pass >>"$STUB_LOG"' 'case "$3" in NATIVE_* | ALL_*) echo "native-$3" ;; DIR_*) printf "%s\n" "$3" "|-- child" ;; *) exit 1 ;; esac' >"$STUBS/pass"
chmod +x "$STUBS/security" "$STUBS/pass"
PASS_STORE="$TEST_TMPDIR/pass-store"
mkdir -p "$PASS_STORE/DIR_A"
for entry in NATIVE_A NATIVE_ONLY NATIVE_LEAK UNKNOWN_A DIR_A/child; do
  : >"$PASS_STORE/$entry.gpg"
done
export PASSWORD_STORE_DIR="$PASS_STORE"

for spec in macos:security:pass linux:pass:security; do
  IFS=: read -r plat cmd other <<<"$spec"
  tag="native-$plat"
  log="$TEST_TMPDIR/$tag.log"
  : >"$log"

  STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$STUBS:$PATH" resolve_one "$tag-present" NATIVE_A
  # portability-ok: false positive, plain sort with no -V option
  consulted="$(sort -u "$log" | tr '\n' ' ')"
  if [[ "$code" == 0 && "$last" == 'got:native-NATIVE_A' && "$consulted" == "$cmd " ]]; then
    pass "$plat: a declared secret resolves from the native store, and $other is never consulted"
  else
    fail "$plat: a declared secret resolves from the native store, and $other is never consulted" "consulted=$consulted $(result)"
  fi

  STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$NOSTUBS" run_pwsh "$tag-absent" "
    $SECRET_MOCKS
    \$direct = Get-UnattendedNativeSecret -Name 'NATIVE_A'
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/$tag-absent' -Secrets @(@{ Name = 'NATIVE_A' }) -Stages {
      \$global:Log.Add('got:' + (Resolve-UnattendedSecret -Name 'NATIVE_A'))
    }
    'direct=' + (\$null -eq \$direct)
    \$global:Log -join '|'
  "
  if [[ "$code" == 0 && "$(tail -n 2 "$TEST_TMPDIR/$tag-absent.out")" == $'direct=True\nprompt:Secret NATIVE_A|got:typed-NATIVE_A' && ! -s "$err" ]]; then
    pass "$plat: without the $cmd command the rung is skipped silently and the prompt answers"
  else
    fail "$plat: without the $cmd command the rung is skipped silently and the prompt answers" "$(result)"
  fi

  : >"$log"
  STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$STUBS:$PATH" resolve_one "$tag-miss" UNKNOWN_A "\$PSNativeCommandUseErrorActionPreference = \$true"
  # portability-ok: false positive, plain sort with no -V option
  consulted="$(sort -u "$log" | tr '\n' ' ')"
  if [[ "$code" == 0 && "$last" == 'prompt:Secret UNKNOWN_A|got:typed-UNKNOWN_A' && "$consulted" == "$cmd " && ! -s "$err" ]]; then
    pass "$plat: a name the native store does not know is skipped silently and the prompt answers"
  else
    fail "$plat: a name the native store does not know is skipped silently and the prompt answers" "consulted=$consulted $(result)"
  fi

  if [[ "$plat" == linux ]]; then
    : >"$log"
    STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$STUBS:$PATH" resolve_one "$tag-dir" DIR_A
    if [[ "$code" == 0 && "$last" == 'prompt:Secret DIR_A|got:typed-DIR_A' && ! -s "$log" ]]; then
      pass "$plat: a name that is a pass directory, not an entry, is never read and the prompt answers"
    else
      fail "$plat: a name that is a pass directory, not an entry, is never read and the prompt answers" "$(result)"
    fi
  fi

  printf 'file-loses' >"$TEST_TMPDIR/$tag-file-vs-env"
  printf 'file-beats-store' >"$TEST_TMPDIR/$tag-file-vs-store"
  ALL_ENV=env-value STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$STUBS:$PATH" run_pwsh "$tag-precedence" "
    $SECRET_MOCKS
    $STORE_MOCK
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/$tag-precedence' -Secrets @(
      @{ Name = 'ALL_ENV'; FilePath = '$TEST_TMPDIR/$tag-file-vs-env' },
      @{ Name = 'ALL_FILE'; FilePath = '$TEST_TMPDIR/$tag-file-vs-store' },
      @{ Name = 'ALL_STORE' },
      @{ Name = 'NATIVE_ONLY' },
      @{ Name = 'PROMPT_ONLY' }
    ) -Stages {
      foreach (\$name in 'ALL_ENV', 'ALL_FILE', 'ALL_STORE', 'NATIVE_ONLY', 'PROMPT_ONLY') {
        \$global:Log.Add(\$name + '=' + (Resolve-UnattendedSecret -Name \$name))
      }
    }
    \$global:Log -join '|'
  "
  check_last "$plat: environment beats file beats SecretManagement beats the native store beats the prompt" 'prompt:Secret PROMPT_ONLY|ALL_ENV=env-value|ALL_FILE=file-beats-store|ALL_STORE=store-ALL_STORE|NATIVE_ONLY=native-NATIVE_ONLY|PROMPT_ONLY=typed-PROMPT_ONLY'

  STUB_LOG="$log" WIZARD_PLATFORM=$plat PATH="$STUBS:$PATH" run_pwsh "$tag-leak" "
    $SECRET_MOCKS
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/$tag-leak' -Secrets @(@{ Name = 'NATIVE_LEAK' }) -Stages {
      Write-Host ('value ' + (Resolve-UnattendedSecret -Name 'NATIVE_LEAK'))
    }
  "
  transcript="$(transcript_of "$tag-leak")"
  leaked=0
  # portability-ok: false positive, fixed-string grep with no -P option
  grep -Fq 'native-NATIVE_LEAK' "$transcript" "$TEST_TMPDIR/$tag-leak/result-latest.json" && leaked=1
  # portability-ok: false positive, fixed-string grep with no -P option
  masked="$(grep -Fc '***' "$transcript")"
  if [[ "$code" == 0 && "$leaked" == 0 && "$masked" -ge 1 ]]; then
    pass "$plat: a native store value stays out of the transcript and the result JSON"
  else
    fail "$plat: a native store value stays out of the transcript and the result JSON" "leaked=$leaked masked=$masked $(result)"
  fi
done

run_pwsh before-stage "
  $SECRET_MOCKS
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/before-stage' -Secrets @(@{ Name = 'ORDER_A' }) -Stages {
    \$global:Log.Add('stage')
    \$global:Log.Add('got:' + (Resolve-UnattendedSecret -Name 'ORDER_A'))
    \$global:Log.Add('got:' + (Resolve-UnattendedSecret -Name 'ORDER_A'))
  }
  \$global:Log -join '|'
"
check_last "a declared secret is prompted before the first stage and a stage never prompts for it again" 'prompt:Secret ORDER_A|stage|got:typed-ORDER_A|got:typed-ORDER_A'

run_pwsh two-prompts "
  $SECRET_MOCKS
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/two-prompts' -Secrets @(@{ Name = 'TWO_A' }, @{ Name = 'TWO_B' }) -Stages {
    \$global:Log.Add('stage')
  }
  \$global:Log -join '|'
"
check_last "every unresolved declared secret is prompted before any stage" 'prompt:Secret TWO_A|prompt:Secret TWO_B|stage'

DECL_ENV=declared-env run_pwsh undeclared "
  $SECRET_MOCKS
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/undeclared' -Secrets @(@{ Name = 'DECL_ENV' }) -Stages {
    \$global:Log.Add('stage')
    \$global:Log.Add('got:' + (Resolve-UnattendedSecret -Name 'UNDECL_A'))
  }
  \$global:Log -join '|'
"
check_last "an undeclared secret still resolves and prompts at first use" 'stage|prompt:Secret UNDECL_A|got:typed-UNDECL_A'

printf 'file-secret-value' >"$TEST_TMPDIR/leak-file"
LEAK_ENV=env-secret-value run_pwsh leak "
  $SECRET_MOCKS
  $STORE_MOCK
  Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/leak' -Secrets @(
    @{ Name = 'LEAK_ENV' },
    @{ Name = 'LEAK_FILE'; FilePath = '$TEST_TMPDIR/leak-file' },
    @{ Name = 'STORE_LEAK' },
    @{ Name = 'LEAK_PROMPT' }
  ) -Stages {
    foreach (\$name in 'LEAK_ENV', 'LEAK_FILE', 'STORE_LEAK', 'LEAK_PROMPT') {
      Write-Host ('value ' + (Resolve-UnattendedSecret -Name \$name))
    }
  }
  \$json = Get-Content -Raw '$TEST_TMPDIR/leak/result-latest.json' | ConvertFrom-Json
  'names=' + (\$json.secrets -join '|')
"
transcript="$(transcript_of "leak")"
leaked=0
for value in env-secret-value file-secret-value store-STORE_LEAK typed-LEAK_PROMPT; do
  # portability-ok: false positive, fixed-string grep with no -P option
  grep -Fq "$value" "$transcript" "$TEST_TMPDIR/leak/result-latest.json" && leaked=1
done
# portability-ok: false positive, fixed-string grep with no -P option
masked="$(grep -Fc '***' "$transcript")"
if [[ "$code" == 0 && "$leaked" == 0 && "$masked" -ge 4 ]] &&
  [[ "$last" == 'names=LEAK_ENV|LEAK_FILE|STORE_LEAK|LEAK_PROMPT' ]]; then
  pass "declared secret values stay out of the transcript and the result JSON, which lists names only"
else
  fail "declared secret values stay out of the transcript and the result JSON, which lists names only" "leaked=$leaked $(result)"
fi

run_pwsh declared-twice "
  $SECRET_MOCKS
  try {
    Invoke-UnattendedRun -ResultDirectory '$TEST_TMPDIR/declared-twice' -Secrets @(@{ Name = 'DUP_A' }, @{ Name = 'DUP_A'; FilePath = '$TEST_TMPDIR/prec-missing' }) -Stages {
      \$global:Log.Add('stage')
    }
  } catch {
    \$global:Log.Add('threw:' + \$_.Exception.Message)
  }
  \$global:Log -join '|'
"
failed_recorded=0
# portability-ok: false positive, fixed-string grep with no -P option
grep -Fq '"status": "failed"' "$TEST_TMPDIR/declared-twice/result-latest.json" && failed_recorded=1
if [[ "$code" == 0 && "$last" == 'threw:secret DUP_A is declared twice' ]] &&
  [[ "$failed_recorded" == 1 ]]; then
  pass "a secret declared twice fails the run before any prompt or stage"
else
  fail "a secret declared twice fails the run before any prompt or stage" "$(result)"
fi

DECLARED_STAGES="$(
  cat <<'PS'
# STAGES
Invoke-UnattendedRun -ResultDirectory (Join-Path $env:DRY_DIR 'results') -Secrets @(@{ Name = 'DRY_SET_SECRET' }, @{ Name = 'DRY_DECL_UNSET' }) -Stages {
    Invoke-IdempotentStep -Name 'make marker' -Done { $false } -Action { Set-Content -LiteralPath $env:DRY_MARKER -Value ran }
    $null = Resolve-UnattendedSecret -Name 'DRY_DECL_UNSET'
}
PS
)"
for spec in whatif:-WhatIf test:-Test; do
  IFS=: read -r mode flag <<<"$spec"
  launch_dry "dry-declared-$mode" "$DECLARED_STAGES" "$flag"
  delta_listed=0
  # portability-ok: false positive, fixed-string grep with no -P option
  grep -Fq '"DRY_DECL_UNSET"' "$dir/results/result-dry-latest.json" && delta_listed=1
  if [[ "$code" == 0 && "$prompted" == 0 && ! -e "$dir/marker" ]] &&
    [[ "$summary" == "mode=$mode status=ok steps=2 resources=0 irreversible=0 secrets=2 delta=secret DRY_DECL_UNSET|make marker held=" ]] &&
    [[ "$delta_listed" == 1 ]]; then
    pass "$flag reports a declared unresolved secret as a would-run delta entry and prompts nothing"
  else
    fail "$flag reports a declared unresolved secret as a would-run delta entry and prompts nothing" "code=$code summary=$summary err=$(head -c 300 "$dir/err")"
  fi
done

if [[ "$FAILED" -eq 0 ]]; then
  printf 'OK\n'
  exit 0
fi
printf '%s failed\n' "$FAILED" >&2
exit 1
