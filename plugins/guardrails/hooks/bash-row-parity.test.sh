#!/usr/bin/env bash

# shellcheck disable=SC2016  # jq programs and the ${CLAUDE_PLUGIN_ROOT} placeholder are literal text
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/exec-bash.mjs plugins/guardrails/hooks/hook-utils.sh
# A pin: each payload in fixtures/bash-row-parity.cases.jsonl goes through every guardrails PreToolUse row
# hooks.json matches for its tool, launched as hooks.json launches it, and the combined decision and
# message lines must equal the record captured from an earlier tree in
# fixtures/bash-row-parity.expected.<platform>.jsonl. It proves sameness, not correctness.
#   bash-row-parity.test.sh                          check this tree against the recorded expectation
#   bash-row-parity.test.sh --capture <root> <file>  record what the plugin tree at <root> decides
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_|CLAUDE_CODE_|RUN_GUARDS_|HOOK_)')

case "${OSTYPE:-}" in
  msys* | cygwin* | win32) PLATFORM=win32 ;;
  darwin*) PLATFORM=darwin ;;
  *) PLATFORM=linux ;;
esac
CASES="$HOOK_DIR/fixtures/bash-row-parity.cases.jsonl"
EXPECTED="$HOOK_DIR/fixtures/bash-row-parity.expected.$PLATFORM.jsonl"
ROOT="${HOOK_DIR%/hooks}"
CAPTURE=""
if [[ "${1-}" == --capture ]]; then
  ROOT="$(cd "${2:?--capture needs a plugin root}" && pwd)"
  CAPTURE="${3:?--capture needs an output file}"
fi

for tool in node jq git; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "skip: bash-row-parity needs $tool on PATH"
    exit 0
  }
done
if [[ -z "$CAPTURE" && ! -f "$EXPECTED" ]]; then
  echo "skip: no recorded expectation for $PLATFORM ($EXPECTED)"
  exit 0
fi

mkdir -p "$TEST_TMPDIR/home" "$TEST_TMPDIR/tmp" "$TEST_TMPDIR/data" "$TEST_TMPDIR/bin"
printf '#!/usr/bin/env bash\nexit 1\n' >"$TEST_TMPDIR/bin/gh"
chmod +x "$TEST_TMPDIR/bin/gh"
native() { if [[ "$PLATFORM" == win32 ]]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
for repo in plain conv; do
  git -C "$TEST_TMPDIR" init -q -b main "$repo"
done
mkdir -p "$TEST_TMPDIR/conv/docs/conventions"
printf '%s\n' "subject_pattern: '^[A-Z]+-[0-9]+: .+'" >"$TEST_TMPDIR/conv/docs/conventions/source-control.yaml"
git -C "$TEST_TMPDIR/conv" add docs/conventions/source-control.yaml

# Every spelling a guard may print for the sandbox and the plugin root, matched without case.
spellings() {
  local p="$1" m
  printf '%s\n' "$p"
  [[ "$PLATFORM" == win32 ]] || return 0
  for m in "$(cygpath -m "$p")" "$(cygpath -m -l "$p")" "$(cygpath -u "$(cygpath -m -l "$p")")"; do
    printf '%s\n%s\n' "$m" "${m//\//\\}"
  done
}
T_SPELLINGS="$(spellings "$TEST_TMPDIR")"
R_SPELLINGS="$(spellings "$ROOT")"
normalize() {
  printf '%s' "${1//$'\r'/}" | PARITY_T="$T_SPELLINGS" PARITY_R="$R_SPELLINGS" awk '
    BEGIN { n = split(ENVIRON["PARITY_T"], ts, "\n"); for (i = 1; i <= n; i++) { p[i] = tolower(ts[i]); w[i] = "@T@" }
            m = split(ENVIRON["PARITY_R"], rs, "\n"); for (i = 1; i <= m; i++) { p[n + i] = tolower(rs[i]); w[n + i] = "@ROOT@" }
            k = n + m }
    { line = $0; out = ""
      while (1) { low = tolower(line); best = 0; len = 0
        for (i = 1; i <= k; i++) if (p[i] != "") { at = index(low, p[i])
          if (at && (best == 0 || at < best || (at == best && length(p[i]) > len))) { best = at; len = length(p[i]); with = w[i] } }
        if (!best) break
        out = out substr(line, 1, best - 1) with; line = substr(line, best + len) }
      print out line }'
}

# Every PreToolUse row that fires for the tool, one line each: the payload it gets, then its launch words.
# A Bash matcher also fires for a Monitor command, handed as a Bash call; a matcher naming Monitor gets the
# Monitor call itself: https://code.claude.com/docs/en/hooks#match-monitor-commands
rows_for() {
  MSYS_NO_PATHCONV=1 jq -r --arg t "$1" --arg root "$(native "$ROOT")" '
    .hooks.PreToolUse[] | (.matcher as $m | def hit($n): $n | test("^(" + $m + ")$");
      if hit($t) then "own" elif $t == "Monitor" and hit("Bash") then "twin" else empty end) as $kind
    | .hooks[] | select(.type == "command" and .args != null)
    | [$kind, .command, .args[]] | map(split("${CLAUDE_PLUGIN_ROOT}") | join($root)) | @tsv' "$(native "$ROOT")/hooks/hooks.json"
}

declare -A ROWS=()
for tool in Bash PowerShell Monitor; do
  ROWS[$tool]="$(rows_for "$tool")"
  [[ -n "${ROWS[$tool]}" ]] || {
    bad "hooks.json under $ROOT has no PreToolUse row for $tool"
    report
    exit 1
  }
done

judge() {
  local tool="$1" payload="$2" dir="$3" row rc out err lines="" decision=pass kind input twin
  local -a launch
  twin=$(jq -c '.tool_name = "Bash" | .tool_input = {command: .tool_input.command}' <<<"$payload")
  while IFS=$'\t' read -r -a launch; do
    ((${#launch[@]} > 2)) || continue
    kind=${launch[0]}
    launch=("${launch[@]:1}")
    input=$payload
    [[ "$kind" == twin ]] && input=$twin
    rc=0
    out=$(cd "$dir" && env -u CLAUDE_PROJECT_DIR HOME="$TEST_TMPDIR/home" TMPDIR="$TEST_TMPDIR/tmp" \
      CLAUDE_PLUGIN_ROOT="$(native "$ROOT")" CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data" \
      CLAUDE_PROJECT_DIR="$(native "$dir")" PATH="$TEST_TMPDIR/bin:$PATH" \
      "${launch[@]}" <<<"$input" 2>"$TEST_TMPDIR/err") || rc=$?
    err="$(<"$TEST_TMPDIR/err")"
    [[ -n "$err" ]] && lines+="$err"$'\n'
    if [[ -n "$out" ]]; then
      row=$(jq -r '[.hookSpecificOutput.permissionDecision // (if .decision == "block" then "deny" else empty end) // "none",
          (.hookSpecificOutput.permissionDecisionReason // empty), (.reason // empty),
          (.hookSpecificOutput.additionalContext // empty), (.systemMessage // empty)] | .[]' <<<"$out" 2>/dev/null) ||
        row=$'unparsed\n'"stdout: $out"
      lines+="${row#*$'\n'}"$'\n'
      case "${row%%$'\n'*}" in
        deny) decision=deny ;;
        ask) [[ "$decision" == deny ]] || decision=ask ;;
        allow) [[ "$decision" == pass ]] && decision=allow ;;
        unparsed) [[ "$decision" == deny ]] || decision="unparsed" ;;
      esac
    fi
    if ((rc == 2)); then
      decision=deny
    elif ((rc != 0)) && [[ "$decision" != deny ]]; then
      decision="exit-$rc"
    fi
  done <<<"${ROWS[$tool]}"
  JUDGED_DECISION="$decision"
  JUDGED_LINES="$(normalize "$lines" | LC_ALL=C sort -u | sed '/^$/d')"
}

if [[ -n "$CAPTURE" ]]; then : >"$CAPTURE"; fi
declare -A WANT=()
if [[ -z "$CAPTURE" ]]; then
  while IFS= read -r rec; do
    WANT["$(jq -r .id <<<"$rec")"]="$rec"
  done <"$EXPECTED"
fi

while IFS= read -r case_json; do
  IFS=$'\t' read -r id tool repo < <(jq -r '[.id, .tool, (.repo // "plain")] | @tsv' <<<"$case_json")
  dir="$TEST_TMPDIR/$repo"
  payload=$(MSYS_NO_PATHCONV=1 jq -c --arg d "$(native "$dir")" '
    {session_id: "parity", hook_event_name: "PreToolUse", cwd: $d, tool_name: .tool,
     tool_input: ({command: (.command | gsub("@DIR@"; $d))} + (if .bg == true then {run_in_background: true} else {} end))}' \
    <<<"$case_json")
  judge "$tool" "$payload" "$dir"
  got=$(jq -cn --argjson id "$id" --arg d "$JUDGED_DECISION" --arg l "$JUDGED_LINES" \
    '{id: $id, decision: $d, lines: ($l | split("\n") | map(select(. != "")))}')
  if [[ -n "$CAPTURE" ]]; then
    printf '%s\n' "$got" >>"$CAPTURE"
  elif [[ "$got" == "${WANT[$id]-}" ]]; then
    ok "case $id ($tool): $JUDGED_DECISION"
  else
    bad "case $id ($tool): expected ${WANT[$id]-<no record>}, got $got"
  fi
done <"$CASES"

if [[ -n "$CAPTURE" ]]; then
  echo "captured $(wc -l <"$CAPTURE") records from $ROOT"
  exit 0
fi
report
