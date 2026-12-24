#!/usr/bin/env bash
# test-scope: lib/node-or-skip.sh lib/node-or-skip.ps1 lib/prerequisites.ps1
set -uo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

mkdir -p "$WORK/empty-path"
cat >"$WORK/echo-args.mjs" <<'JS'
process.stdout.write(process.argv.slice(2).join("|"));
process.exitCode = 7;
JS
cat >"$WORK/parse.ps1" <<'PS'
param([string] $Path)
$errors = $null
$null = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref] $null, [ref] $errors)
foreach ($found in $errors) { "line $($found.Extent.StartLineNumber): $($found.Message)" }
if ($errors.Count -eq 0) { "$($PSVersionTable.PSVersion)" }
exit $errors.Count
PS

launcher_cases() {
  local name="$1" out rc
  shift
  out="$(PATH="$WORK/empty-path" "$@" "$WORK/echo-args.mjs" hello)"
  rc=$?
  if [[ "$rc" -eq 0 && -z "$out" ]]; then
    pass "$name: node absent exits 0 in silence"
  else
    fail "$name: node absent gave rc=$rc out=$out, want rc=0 and no output"
  fi
  out="$("$@" "$WORK/echo-args.mjs" hello 'two words')"
  rc=$?
  if [[ "$rc" -eq 7 && "$out" == 'hello|two words' ]]; then
    pass "$name: node present passes the arguments and exit code through"
  else
    fail "$name: node present gave rc=$rc out=$out, want rc=7 out=hello|two words"
  fi
}
run_ps1() {
  local powershell="$1"
  shift
  "$powershell" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$@"
}

WINDOWS_POWERSHELL_SCRIPTS=(prerequisites.ps1 node-or-skip.ps1)

for script in "${WINDOWS_POWERSHELL_SCRIPTS[@]}"; do
  non_ascii="$(LC_ALL=C grep -an '[^[:print:][:cntrl:]]' "$LIB/$script")"
  rc=$?
  if [[ "$rc" -eq 1 ]]; then
    pass "lib/$script holds only ASCII bytes"
  else
    fail "lib/$script holds a non-ASCII byte, which Windows PowerShell 5.1 can misread: ${non_ascii:-the file could not be read}. Fix: write that text in ASCII. Not a fix: adding a byte order mark"
  fi
done

launcher_cases sh "$(command -v sh)" "$LIB/node-or-skip.sh"

if PWSH="$(command -v pwsh)"; then
  real="$("$PWSH" -NoProfile -NonInteractive -Command '[Environment]::ProcessPath')"
  real="${real%$'\r'}"
  launcher_cases pwsh run_ps1 "${real:-$PWSH}" "$LIB/node-or-skip.ps1"
else
  printf 'NOTE: pwsh is not on PATH; the pwsh cases did not run.\n'
fi

case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*)
    if WINDOWS_POWERSHELL="$(command -v powershell.exe)"; then
      for script in "${WINDOWS_POWERSHELL_SCRIPTS[@]}"; do
        if parsed="$(run_ps1 "$WINDOWS_POWERSHELL" "$WORK/parse.ps1" "$LIB/$script")"; then
          pass "Windows PowerShell ${parsed%$'\r'} parses lib/$script"
        else
          fail "lib/$script does not parse in Windows PowerShell 5.1 (${parsed%$'\r'}). Fix: use syntax that 5.1 has. Not a fix: running it only with pwsh, because the hooks start it with powershell.exe"
        fi
      done
      launcher_cases powershell run_ps1 "$WINDOWS_POWERSHELL" "$LIB/node-or-skip.ps1"
    else
      fail "powershell.exe is not on PATH, so nothing checked lib/prerequisites.ps1 and lib/node-or-skip.ps1 with Windows PowerShell 5.1, which the hooks use. Fix: put it on PATH. Not a fix: skipping this check on Windows"
    fi
    ;;
  *) printf 'NOTE: Windows PowerShell 5.1 exists only on Windows; its cases did not run.\n' ;;
esac

if [[ "$FAILED" -gt 0 ]]; then
  printf '%d case(s) failed\n' "$FAILED" >&2
  exit 1
fi
