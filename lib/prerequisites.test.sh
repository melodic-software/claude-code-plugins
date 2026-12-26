#!/usr/bin/env bash
# test-scope: plugins/*/prerequisites.json plugins/*/.claude-plugin/plugin.json scripts/plugin-bundles.d/contracts.txt scripts/plugin-bundles/package.json
# test-scope: lib/hook-json.sh lib/hook-output.sh lib/hook-telemetry.sh
# test-scope: plugins/formal-verification/defaults.json plugins/formal-verification/releases.json plugins/formal-verification/lib/config-cascade.mjs plugins/formal-verification/lib/yaml-subset.mjs plugins/formal-verification/schemas/formal-verification.schema.json plugins/formal-verification/scripts/settings.mjs plugins/formal-verification/scripts/toolchain.mjs
set -uo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=real-tool.sh
source "$LIB/real-tool.sh"
if [[ -f "$LIB/../scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$LIB/../scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  bash "$LIB/../scripts/ensure-assembled-plugins.sh" --all >/dev/null || exit 2
fi
node --test "$LIB/prerequisites.test.mjs" || exit 1

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
EMPTY="$WORK/empty-path"
mkdir -p "$EMPTY"
EXPECTED='prerequisites: node was not found on PATH, so no prerequisite was checked. Install Node.js from https://nodejs.org/en/download, then run this check again.'
SH="$(command -v sh)"
case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) ON_WINDOWS=1 ;;
  *) ON_WINDOWS="" ;;
esac

out="$(PATH="$EMPTY" "$SH" "$LIB/prerequisites.sh" check "$WORK")"
rc=$?
if [[ "$rc" -eq 1 && "$out" == "$EXPECTED" ]]; then
  pass "sh stub: node absent prints the fixed line and exits 1"
else
  fail "sh stub: node absent gave rc=$rc out=$out"
fi

"$SH" "$LIB/prerequisites.sh" >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 2 ]]; then
  pass "sh stub: node present passes the checker's usage exit through"
else
  fail "sh stub: node present gave rc=$rc, want 2"
fi

out="$("$SH" "$LIB/prerequisites.sh" check "$WORK")"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *"declares no external dependency"* ]]; then
  pass "sh stub: node present passes the arguments through"
else
  fail "sh stub: node present gave rc=$rc out=$out"
fi

PROBE="$WORK/probe-plug"
mkdir -p "$PROBE"
SHOWN_PROBE="$PROBE"
[[ -z "$ON_WINDOWS" ]] || SHOWN_PROBE="$(cygpath -m "$PROBE")"
printf '%s' '{"requires":[{"id":"zz-tool","kind":"cli","need":"required","for":["hook:a.sh"],"detect":{"any":["zz-absent-x9"]},"degrade":"D.","install":{"docs":"https://example.invalid"},"check":"/probe-plug:check"}]}' >"$PROBE/prerequisites.json"
out="$(printf '%s' '{"session_id":"probe-1"}' | CLAUDE_PLUGIN_DATA="" "$SH" "$LIB/prerequisites.sh" probe "$PROBE")"
if [[ "$out" == *"; diagnose with: node \\\"$SHOWN_PROBE/lib/prerequisites.mjs\\\" check \\\"$SHOWN_PROBE\\\"\"}" ]]; then
  pass "sh stub: a probe notice ends with the plugin's own checker command"
else
  fail "sh stub: probe notice gave $out"
fi

POWERSHELLS=()
if PWSH="$(command -v pwsh)"; then
  real="$("$PWSH" -NoProfile -NonInteractive -Command '[Environment]::ProcessPath')"
  real="${real%$'\r'}"
  [[ -n "$real" ]] && PWSH="$real"
  POWERSHELLS+=("$PWSH")
else
  printf 'NOTE: pwsh is not on PATH; the pwsh stub cases did not run.\n'
fi
if [[ -z "$ON_WINDOWS" ]]; then
  printf 'NOTE: Windows PowerShell 5.1 exists only on Windows; its stub cases did not run.\n'
elif WINDOWS_POWERSHELL="$(command -v powershell.exe)"; then
  POWERSHELLS+=("$WINDOWS_POWERSHELL")
else
  fail "powershell.exe is not on PATH, so nothing ran prerequisites.ps1 under Windows PowerShell 5.1, which the hooks use. Fix: put it on PATH. Not a fix: skipping this case on Windows"
fi

powershell_name() {
  local file="${1##*[/\\]}"
  printf '%s' "${file%.exe}"
}
run_ps1() {
  local powershell="$1"
  shift
  "$powershell" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$@"
}

for powershell in ${POWERSHELLS[@]+"${POWERSHELLS[@]}"}; do
  name="$(powershell_name "$powershell")"
  out="$(PATH="$EMPTY" run_ps1 "$powershell" "$LIB/prerequisites.ps1" check "$WORK")"
  rc=$?
  out="${out%$'\r'}"
  if [[ "$rc" -eq 1 && "$out" == "$EXPECTED" ]]; then
    pass "$name stub: node absent prints the fixed line and exits 1"
  else
    fail "$name stub: node absent gave rc=$rc out=$out"
  fi
  out="$(run_ps1 "$powershell" "$LIB/prerequisites.ps1" check "$WORK")"
  rc=$?
  if [[ "$rc" -eq 0 && "$out" == *"declares no external dependency"* ]]; then
    pass "$name stub: node present passes the arguments and exit code through"
  else
    fail "$name stub: node present gave rc=$rc out=$out"
  fi
done

TOOLS="$WORK/tools-path"
mkdir -p "$TOOLS" "$WORK/tmp"
for t in sed tr find mkdir cat rm; do
  printf '#!%s\nexec "%s" "$@"\n' "$SH" "$(real_tool::path "$t")" >"$TOOLS/$t"
  chmod +x "$TOOLS/$t"
done
notice_sh() {
  local script="$1" payload="$2"
  shift 2
  printf '%s' "$payload" | PATH="$TOOLS" TMPDIR="$WORK/tmp" "$SH" "$script" node-notice "$@"
}
notice_shape() {
  node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8"));const p=process.argv[1];const want=p+": node is not on PATH, so hooks that launch through node (this plugin'"'"'s and others'"'"') do not run. Install Node.js (https://nodejs.org/en/download), restart Claude Code, then run /"+p+":check.";process.stdout.write(Object.keys(j).join()==="systemMessage"&&j.systemMessage===want?"ok":"bad")' "$1"
}
expect_silent() { if [[ -z "$3" ]]; then pass "$1"; else fail "$2 $3"; fi; }
expect_notice() { if [[ "$(printf '%s' "$4" | notice_shape "$3")" == ok ]]; then pass "$1"; else fail "$2 $4"; fi; }
s1='{"session_id":"sess-1","hook_event_name":"SessionStart"}'

out="$(notice_sh "$LIB/prerequisites.sh" "$s1" /other-plugin:check)"
expect_notice "sh node-notice: node absent prints one SessionStart notice to the user naming the check skill" "sh node-notice: node absent gave" other-plugin "$out"
out="$(notice_sh "$LIB/prerequisites.sh" "$s1" /demo-plugin:check)"
expect_silent "sh node-notice: a second plugin in the same session stays silent" "sh node-notice: second plugin printed" "$out"
out="$(notice_sh "$LIB/prerequisites.sh" '{"session_id":"sess-2"}' /demo-plugin:check)"
expect_notice "sh node-notice: a new session gets its own notice" "sh node-notice: new session gave" demo-plugin "$out"
out="$(notice_sh "$LIB/prerequisites.sh" '{"session_id":"sess-3"}' /demo-plugin:check BASH_FORMAT_ENABLED)"
if [[ "$out" == *'node is not on PATH'* ]]; then
  pass "sh node-notice: an unset kill switch leaves the notice on"
else
  fail "sh node-notice: unset kill switch gave $out"
fi
out="$(CLAUDE_PLUGIN_OPTION_BASH_FORMAT_ENABLED=false notice_sh "$LIB/prerequisites.sh" '{"session_id":"sess-4"}' /demo-plugin:check BASH_FORMAT_ENABLED)"
expect_silent "sh node-notice: a plugin kill switch set to false silences the notice" "sh node-notice: kill switch false gave" "$out"
a="$(notice_sh "$LIB/prerequisites.sh" '{}' /other-plugin:check)"
b="$(notice_sh "$LIB/prerequisites.sh" '{}' /demo-plugin:check)"
if [[ -n "$a" && -n "$b" ]]; then
  pass "sh node-notice: with no session id every plugin still notifies"
else
  fail "sh node-notice: no session id gave a=$a b=$b"
fi
CARRIER="$WORK/carrier"
mkdir -p "$CARRIER/lib" "$CARRIER/.claude-plugin"
cp "$LIB/prerequisites.sh" "$LIB/prerequisites.ps1" "$CARRIER/lib/"
printf '{\n  "name": "plugin-diagnostics",\n  "version": "0.0.0"\n}\n' >"$CARRIER/.claude-plugin/plugin.json"
want_carrier='{"systemMessage":"plugin-diagnostics: node is not on PATH, so hooks that launch through node (this plugin'"'"'s and others'"'"') do not run. Install Node.js (https://nodejs.org/en/download), restart Claude Code, then run /harness-ops:prerequisites when harness-ops is enabled."}'
out="$(notice_sh "$CARRIER/lib/prerequisites.sh" '{"session_id":"sess-carrier"}' /harness-ops:prerequisites)"
if [[ "$out" == "$want_carrier" ]]; then
  pass "sh node-notice: run from a plugin's lib/, the notice names that plugin and gates the other plugin's check skill"
else
  fail "sh node-notice: carrier notice gave $out"
fi
out="$(printf '%s' '{"session_id":"sess-5"}' | TMPDIR="$WORK/tmp" "$SH" "$LIB/prerequisites.sh" node-notice /demo-plugin:check)"
expect_silent "sh node-notice: node present prints nothing" "sh node-notice: node present gave" "$out"

notice_ps() {
  local ps1="$1" payload="$2"
  shift 2
  printf '%s' "$payload" | PATH="$EMPTY" TMPDIR="$latches" TMP="$latches" TEMP="$latches" run_ps1 "$powershell" "$ps1" node-notice "$@"
}
for powershell in ${POWERSHELLS[@]+"${POWERSHELLS[@]}"}; do
  name="$(powershell_name "$powershell")"
  latches="$WORK/latches-$name"
  mkdir -p "$latches"
  out="$(notice_ps "$LIB/prerequisites.ps1" "$s1" /other-plugin:check)"
  expect_notice "$name node-notice: node absent prints one SessionStart notice to the user" "$name node-notice: node absent gave" other-plugin "$out"
  out="$(notice_ps "$CARRIER/lib/prerequisites.ps1" '{"session_id":"sess-carrier"}' /harness-ops:prerequisites)"
  if [[ "${out%$'\r'}" == "$want_carrier" ]]; then
    pass "$name node-notice: run from a plugin's lib/, the notice names that plugin and gates the other plugin's check skill"
  else
    fail "$name node-notice: carrier notice gave $out"
  fi
  out="$(notice_ps "$LIB/prerequisites.ps1" "$s1" /demo-plugin:check)"
  expect_silent "$name node-notice: a second plugin in the same session stays silent" "$name node-notice: second plugin printed" "$out"
  out="$(CLAUDE_PLUGIN_OPTION_BASH_FORMAT_ENABLED=false notice_ps "$LIB/prerequisites.ps1" '{"session_id":"sess-4"}' /demo-plugin:check BASH_FORMAT_ENABLED)"
  expect_silent "$name node-notice: a plugin kill switch set to false silences the notice" "$name node-notice: kill switch false gave" "$out"
  out="$(printf '%s' "$s1" | run_ps1 "$powershell" "$LIB/prerequisites.ps1" node-notice /demo-plugin:check)"
  expect_silent "$name node-notice: node present prints nothing" "$name node-notice: node present gave" "$out"
done

if [[ "$FAILED" -gt 0 ]]; then
  printf '%d stub case(s) failed\n' "$FAILED" >&2
  exit 1
fi
