#!/usr/bin/env bash

# shellcheck disable=SC2016  # jq programs and the ${CLAUDE_PLUGIN_ROOT} placeholder are literal text
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/exec-bash.mjs plugins/guardrails/hooks/hook-file-path.sh
# test-scope: plugins/guardrails/hooks/secret-pattern-detection.sh plugins/guardrails/hooks/hardcoded-path-check.sh plugins/guardrails/hooks/block-windows-drive-tmp.sh
# test-scope: plugins/guardrails/hooks/block-main-checkout-edit.sh plugins/guardrails/hooks/settings-write-ask.sh plugins/guardrails/lib/secret-detection/secret-patterns.sh
# test-scope: plugins/guardrails/hooks/fixtures/write-row-parity.cases.jsonl plugins/guardrails/hooks/fixtures/write-row-parity.expected.linux.jsonl plugins/guardrails/hooks/fixtures/write-row-parity.expected.win32.jsonl
# test-scope: plugins/guardrails/hooks/block-lefthook-content-skip.sh plugins/guardrails/hooks/lefthook-content-skip.sh plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh plugins/guardrails/lib/path-detection/machine-path-patterns.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
suite_shard_init
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_|CLAUDE_CODE_|RUN_GUARDS_|HOOK_|GIT_)')

case "${OSTYPE:-}" in
  msys* | cygwin* | win32) PLATFORM=win32 ;;
  darwin*) PLATFORM=darwin ;;
  *) PLATFORM=linux ;;
esac
CASES="$HOOK_DIR/fixtures/write-row-parity.cases.jsonl"
EXPECTED="$HOOK_DIR/fixtures/write-row-parity.expected.$PLATFORM.jsonl"
ROOT="${HOOK_DIR%/hooks}"
CAPTURE=""
if [[ "${1-}" == --capture ]]; then
  ROOT="$(cd "${2:?--capture needs a plugin root}" && pwd)"
  CAPTURE="${3:?--capture needs an output file}"
fi

for tool in node jq git; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "skip: write-row-parity needs $tool on PATH"
    exit 0
  }
done
if [[ -z "$CAPTURE" && ! -f "$EXPECTED" ]]; then
  echo "skip: no recorded expectation for $PLATFORM ($EXPECTED)"
  exit 0
fi

T="$(cd -P "$TEST_TMPDIR" && pwd)"
mkdir -p "$T/home/.claude" "$T/tmp" "$T/data" "$T/bin"
printf '#!/usr/bin/env bash\nexit 1\n' >"$T/bin/gh"
chmod +x "$T/bin/gh"
native() { if [[ "$PLATFORM" == win32 ]]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
NATIVE_T="$(native "$T")"
NATIVE_TMP="$(native "$T/tmp")"
NATIVE_HOME="$(native "$T/home")"
NATIVE_ROOT="$(native "$ROOT")"
g() { HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -c user.name=t -c user.email=t@example.invalid \
  -c init.defaultBranch=main -c commit.gpgsign=false -c core.autocrlf=false "$@" >/dev/null 2>&1; }

for repo in main feat noorigin noremote; do
  g init -q "$T/$repo"
  printf 'ignored.txt\nbuild/\n' >"$T/$repo/.gitignore"
  printf 'a\n' >"$T/$repo/a.txt"
  printf '{}\n' >"$T/$repo/nb.ipynb"
  mkdir -p "$T/$repo/src" "$T/$repo/.claude" "$T/$repo/tests/fixtures"
  printf 'b\n' >"$T/$repo/src/b.txt"
  g -C "$T/$repo" add .gitignore a.txt nb.ipynb src/b.txt
  g -C "$T/$repo" commit -q -m init
done
for repo in main feat noorigin; do
  g -C "$T/$repo" remote add origin https://example.invalid/r.git
done
for repo in main feat; do
  g -C "$T/$repo" update-ref refs/remotes/origin/main HEAD
  g -C "$T/$repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
done
g -C "$T/feat" checkout -q -b feat/x
mkdir -p "$T/main/.git/worktrees/wt" "$T/wt/src" "$T/plain/src"
printf '../..\n' >"$T/main/.git/worktrees/wt/commondir"
printf 'ref: refs/heads/feat/y\n' >"$T/main/.git/worktrees/wt/HEAD"
printf 'gitdir: %s\n' "$T/main/.git/worktrees/wt" >"$T/wt/.git"
printf 'a\n' >"$T/wt/a.txt"
for repo in main feat noorigin noremote wt plain; do
  [[ -d "$T/$repo" ]] || {
    bad "fixture: $repo was not created"
    report
    exit 1
  }
done
[[ "$(git -C "$T/main" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null)" == refs/remotes/origin/main ]] ||
  bad "fixture: main records origin/HEAD"
SINK="$(make_sink 'jq -r "select(.hook == \"secret-pattern-detection\") | .status" >>"$PARITY_TEL"')"

spellings() {
  local p="$1" m
  printf '%s\n' "$p"
  if [[ "$PLATFORM" != win32 ]]; then
    printf '%s\n' "${p//\//\\}"
    return 0
  fi
  for m in "$(cygpath -m "$p")" "$(cygpath -m -l "$p")" "$(cygpath -u "$(cygpath -m -l "$p")")"; do
    printf '%s\n%s\n' "$m" "${m//\//\\}"
  done
}
T_SPELLINGS="$(spellings "$T")"
[[ "$TEST_TMPDIR" == "$T" ]] || T_SPELLINGS+=$'\n'"$(spellings "$TEST_TMPDIR")"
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

rows_for() {
  MSYS_NO_PATHCONV=1 jq -c --arg t "$1" --arg root "$NATIVE_ROOT" '
    .hooks.PreToolUse[] | select(.matcher as $m | $t | test("^(" + $m + ")$"))
    | .hooks[] | select(.type == "command")
    | if .args != null then
        {form: "exec", argv: ([.command, .args[]] | map(split("${CLAUDE_PLUGIN_ROOT}") | join($root)))}
      else
        {form: (.shell // "sh"), cmd: .command}
      end' "$NATIVE_ROOT/hooks/hooks.json"
}

declare -A ROWS=()
for tool in Write Edit NotebookEdit; do
  ROWS[$tool]="$(rows_for "$tool")"
  [[ "${ROWS[$tool]}" == *run-guards.sh* ]] || {
    bad "hooks.json under $ROOT has no guard row for $tool"
    report
    exit 1
  }
done

judge() {
  local tool="$1" payload="$2" dir="$3" row rc out err judged="" decision=pass form cmd row_json
  local -a launch
  while IFS= read -r row_json; do
    [[ -n "$row_json" ]] || continue
    form=$(jq -r '.form' <<<"$row_json")
    if [[ "$form" == exec ]]; then
      launch=()
      while IFS= read -r arg; do
        launch+=("$arg")
      done < <(jq -r '.argv[]' <<<"$row_json")
      ((${#launch[@]} > 1)) || continue
    else
      cmd=$(jq -r '.cmd' <<<"$row_json")
      if [[ "$form" == bash ]]; then
        launch=(bash -c "$cmd")
      else
        launch=(sh -c "$cmd")
      fi
    fi
    rc=0
    out=$(cd "$dir" && env -u CLAUDE_PROJECT_DIR -u CLAUDE_CONFIG_DIR HOME="$T/home" USERPROFILE="$NATIVE_HOME" TMPDIR="$T/tmp" TMP="$T/tmp" \
      TEMP="$T/tmp" CLAUDE_PLUGIN_ROOT="$NATIVE_ROOT" CLAUDE_PLUGIN_DATA="$T/data" PATH="$T/bin:$PATH" \
      "${CASE_ENV[@]}" "${launch[@]}" <<<"$payload" 2>"$T/err") || rc=$?
    err="$(<"$T/err")"
    [[ -n "$err" ]] && judged+="$err"$'\n'
    if [[ -n "$out" ]]; then
      row=$(jq -r '[.hookSpecificOutput.permissionDecision // (if .decision == "block" then "deny" else empty end) // "none",
          (.hookSpecificOutput.permissionDecisionReason // empty), (.reason // empty),
          (.hookSpecificOutput.additionalContext // empty), (.systemMessage // empty)] | .[]' <<<"$out" 2>/dev/null) ||
        row=$'unparsed\n'"stdout: $out"
      judged+="${row#*$'\n'}"$'\n'
      case "${row%%$'\n'*}" in
        deny) decision=deny ;;
        ask) [[ "$decision" == deny ]] || decision=ask ;;
        allow) [[ "$decision" == pass ]] && decision=allow ;;
        unparsed) [[ "$decision" == deny ]] || decision="unparsed" ;;
        *) ;;
      esac
    fi
    if ((rc == 2)); then
      decision=deny
    elif ((rc != 0)) && [[ "$decision" != deny ]]; then
      decision="exit-$rc"
    fi
  done <<<"${ROWS[$tool]}"
  JUDGED_DECISION="$decision"
  JUDGED_LINES="$(normalize "$judged" | LC_ALL=C sort -u | sed '/^$/d')"
}

if [[ -n "$CAPTURE" ]]; then : >"$CAPTURE"; fi
declare -A WANT=()
if [[ -z "$CAPTURE" ]]; then
  while IFS=$'\t' read -r id rec; do
    WANT[$id]="$rec"
  done < <(jq -r '"\(.id)\t\(tojson)"' "$EXPECTED")
fi

ABSENT="$NATIVE_ROOT/.write-row-parity-absent"
[[ ! -e "$ABSENT" ]] || bad "fixture: $ABSENT must not exist"
TOTAL=0
while IFS= read -r case_json; do
  TOTAL=$((TOTAL + 1))
  in_suite_shard "$TOTAL" || continue
  IFS=$'\t' read -r id tool repo project tel < <(jq -r '[.id, .tool, (.repo // "main"), (.project // "@REPO@"), (.tel // false)] | @tsv' <<<"$case_json")
  dir="$T/$repo"
  native_dir="$(native "$dir")"
  CASE_ENV=()
  while IFS= read -r kv; do
    [[ -n "$kv" ]] && CASE_ENV+=("$kv")
  done < <(jq -r '(.env // {}) | to_entries[] | "\(.key)=\(.value)"' <<<"$case_json")
  case "$project" in
    none) ;;
    *) CASE_ENV+=("CLAUDE_PROJECT_DIR=${project//@REPO@/$native_dir}") ;;
  esac
  CASE_ENV=("${CASE_ENV[@]//@T@/$NATIVE_T}")
  PARITY_TEL="$T/tel.$id"
  if [[ "$tel" == true ]]; then
    : >"$PARITY_TEL"
    CASE_ENV+=("HOOK_TELEMETRY_SINK=$SINK" "PARITY_TEL=$PARITY_TEL")
  fi
  payload=$(MSYS_NO_PATHCONV=1 jq -c --arg d "$native_dir" --arg t "$NATIVE_T" --arg tmp "$NATIVE_TMP" \
    --arg absent "$ABSENT" '
    def text: if type == "array" then map(if type == "object" then (.rep * .n) else . end) | join("") else . end;
    def place($bs): gsub("@REPO@"; $d) | gsub("@TMP@"; $tmp) | gsub("@ABSENT@"; $absent) | gsub("@T@"; $t)
      | if $bs then gsub("/"; "\\") else . end;
    (.backslash == true) as $bs | (.path | place($bs)) as $p
    | {session_id: "parity", hook_event_name: "PreToolUse", cwd: $d, tool_name: .tool,
       tool_input: (if .tool == "Write" then {file_path: $p, content: (.text | text)}
         elif .tool == "Edit" then {file_path: $p, old_string: "a", new_string: (.text | text)}
         else {notebook_path: $p, cell_id: "c1", new_source: (.text | text)} end)}' <<<"$case_json")
  if [[ "$payload" != '{'* ]]; then
    bad "case $id: could not build its payload"
    continue
  fi
  judge "$tool" "$payload" "$dir"
  tel_status=""
  if [[ "$tel" == true ]]; then
    wait_for_sink "$PARITY_TEL" 150 || :
    tel_status="$(tr -d '\r' <"$PARITY_TEL" | tr '\n' ' ')"
  fi
  got=$(jq -cn --argjson id "$id" --arg d "$JUDGED_DECISION" --arg l "$JUDGED_LINES" --arg tel "$tel_status" --arg on "$tel" \
    '{id: $id, decision: $d, lines: ($l | split("\n") | map(select(. != "")))} + (if $on == "true" then {telemetry: $tel} else {} end)')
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
  report
  exit
fi
assert_eq "every recorded case ran" "${#WANT[@]}" "$TOTAL"
report
