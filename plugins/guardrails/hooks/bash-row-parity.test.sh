#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/exec-bash.mjs plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq plugins/guardrails/hooks/block-pr-poller.sh
# test-scope: plugins/guardrails/hooks/fixtures/bash-row-parity.expected.linux.jsonl plugins/guardrails/hooks/fixtures/bash-row-parity.expected.win32.jsonl
# test-scope: plugins/guardrails/hooks/block-body-format-violation.sh plugins/guardrails/hooks/block-cd-prefix.sh plugins/guardrails/hooks/block-convention-violation.sh plugins/guardrails/hooks/block-credential-read.sh
# test-scope: plugins/guardrails/hooks/block-cross-domain.sh plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/block-semicolon-chain.sh plugins/guardrails/hooks/block-remote-exec.sh plugins/guardrails/hooks/block-exported-msys-pathconv.sh plugins/guardrails/hooks/block-fix-request-post.sh
# test-scope: plugins/guardrails/hooks/block-foreground-wait.sh plugins/guardrails/hooks/block-github-post-content.sh plugins/guardrails/hooks/block-lane-pr-disable-auto.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/block-no-verify-ps.sh plugins/guardrails/hooks/block-no-verify-archives.sh plugins/guardrails/hooks/block-no-verify-scope.sh
# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-noncanonical-commit.sh plugins/guardrails/hooks/block-root-delete-target-bash-feeds.sh plugins/guardrails/hooks/block-root-delete-target-bash-segment.sh
# test-scope: plugins/guardrails/hooks/block-root-delete-target-bash-subst.sh plugins/guardrails/hooks/block-root-delete-target-deleters.sh plugins/guardrails/hooks/block-root-delete-target-judge-tree.sh plugins/guardrails/hooks/block-root-delete-target-judge.sh
# test-scope: plugins/guardrails/hooks/block-root-delete-target-launchers.sh plugins/guardrails/hooks/block-root-delete-target-messages.sh plugins/guardrails/hooks/block-root-delete-target-operands.sh plugins/guardrails/hooks/block-root-delete-target-paths.sh
# test-scope: plugins/guardrails/hooks/block-root-delete-target-ps-cmdlets.sh plugins/guardrails/hooks/block-root-delete-target-ps-shells.sh plugins/guardrails/hooks/block-root-delete-target-ps-walk.sh plugins/guardrails/hooks/block-root-delete-target-resolve.sh
# test-scope: plugins/guardrails/hooks/block-root-delete-target-state.sh plugins/guardrails/hooks/block-root-delete-target-win-cmd.sh plugins/guardrails/hooks/block-root-delete-target.sh plugins/guardrails/hooks/block-windows-drive-tmp.sh plugins/guardrails/hooks/block-root-delete-target-text.sh plugins/guardrails/hooks/block-root-delete-target-interp-names.sh plugins/guardrails/hooks/quoted-text.sh plugins/guardrails/hooks/quoted-text.jq
# test-scope: plugins/guardrails/hooks/dangerous-git-local-source.sh plugins/guardrails/hooks/discard-loss.sh plugins/guardrails/hooks/command-folders.sh plugins/guardrails/hooks/command-folders.jq plugins/guardrails/hooks/pinned-lease.sh plugins/guardrails/hooks/gh.sh plugins/guardrails/hooks/lefthook-content-skip.sh
# test-scope: plugins/guardrails/hooks/merge-guard-holds.sh plugins/guardrails/hooks/merge-guard.sh plugins/guardrails/hooks/merge-hold-labels.json plugins/guardrails/hooks/merge-readiness-binding.sh
# test-scope: plugins/guardrails/hooks/merge-readiness-target.sh plugins/guardrails/hooks/merge-readiness-threads.sh plugins/guardrails/hooks/merge-readiness.sh plugins/guardrails/hooks/refuse.sh
# test-scope: plugins/guardrails/hooks/resolve-convention-pattern.sh plugins/guardrails/hooks/warn-plugin-cache-walk.sh plugins/guardrails/lib/github-post/github-post-body.sh plugins/guardrails/lib/home-folder/home-folder.sh plugins/guardrails/lib/home-folder/home-folder.tmpl
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/home-folder/home-folder.sh plugins/guardrails/lib/home-folder/home-folder.tmpl
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
suite_shard_init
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
native() { if [[ "$PLATFORM" == win32 ]]; then cygpath -m -l "$1"; else printf '%s' "$1"; fi; }
short() { if [[ "$PLATFORM" == win32 ]]; then cygpath -m -s "$1"; else printf '%s' "$1"; fi; }
for repo in plain conv dirty; do
  git -C "$TEST_TMPDIR" init -q -b main "$repo"
done
mkdir -p "$TEST_TMPDIR/conv/docs/conventions"
printf '%s\n' "subject_pattern: '^[A-Z]+-[0-9]+: .+'" >"$TEST_TMPDIR/conv/docs/conventions/source-control.yaml"
git -C "$TEST_TMPDIR/conv" add docs/conventions/source-control.yaml
printf 'a\n' >"$TEST_TMPDIR/dirty/a.txt"
git -C "$TEST_TMPDIR/dirty" add a.txt
git -C "$TEST_TMPDIR/dirty" -c user.name=t -c user.email=t@example.com commit -q -m init
printf 'b\n' >"$TEST_TMPDIR/dirty/a.txt"
printf 'u\n' >"$TEST_TMPDIR/dirty/u.txt"

spellings() {
  local p="$1" m
  printf '%s\n' "$p"
  [[ "$PLATFORM" == win32 ]] || return 0
  for m in "$(cygpath -m "$p")" "$(cygpath -m -s "$p")" "$(cygpath -m -l "$p")" "$(cygpath -u "$(cygpath -m -l "$p")")"; do
    printf '%s\n%s\n' "$m" "${m//\//\\}"
  done
}
T_SPELLINGS="$(spellings "$TEST_TMPDIR")"
R_SPELLINGS="$(spellings "$ROOT")"
PERSON=jdoe
normalize() {
  local said="${1//$'\r'/}"
  printf '%s' "${said//"$PERSON"/@PERSON@}" | PARITY_T="$T_SPELLINGS" PARITY_R="$R_SPELLINGS" awk '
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

# Monitor commands: https://code.claude.com/docs/en/hooks#match-monitor-commands
rows_for() {
  MSYS_NO_PATHCONV=1 jq -c --arg t "$1" --arg root "$(native "$ROOT")" '
    .hooks.PreToolUse[] | (.matcher as $m | def hit($n): $n | test("^(" + $m + ")$");
      if hit($t) then "own" elif $t == "Monitor" and hit("Bash") then "twin" else empty end) as $kind
    | .hooks[] | select(.type == "command")
    | if .args != null then
        {kind: $kind, form: "exec", argv: ([.command, .args[]] | map(split("${CLAUDE_PLUGIN_ROOT}") | join($root)))}
      else
        {kind: $kind, form: (.shell // "sh"), cmd: .command}
      end' "$(native "$ROOT")/hooks/hooks.json"
}

ROW_TOOLS=() ROW_KINDS=() ROW_STARTS=() ROW_COUNTS=() ROW_WORDS=()
add_row() {
  local tool="$1" row_json="$2" form arg
  local -a launch=()
  form=$(jq -r '.form' <<<"$row_json")
  if [[ "$form" == exec ]]; then
    while IFS= read -r arg; do
      launch+=("$arg")
    done < <(jq -r '.argv[]' <<<"$row_json")
    ((${#launch[@]} > 0)) || return 0
  else
    [[ "$form" == bash ]] || form="sh"
    launch=("$form" -c "$(jq -r '.cmd' <<<"$row_json")")
  fi
  ROW_TOOLS+=("$tool")
  ROW_KINDS+=("$(jq -r '.kind' <<<"$row_json")")
  ROW_STARTS+=("${#ROW_WORDS[@]}")
  ROW_COUNTS+=("${#launch[@]}")
  ROW_WORDS+=("${launch[@]}")
}
for tool in Bash PowerShell Monitor; do
  rows="$(rows_for "$tool")"
  [[ -n "$rows" ]] || {
    bad "hooks.json under $ROOT has no PreToolUse row for $tool"
    report
    exit 1
  }
  while IFS= read -r row_json; do
    add_row "$tool" "$row_json"
  done <<<"$rows"
done

judge() {
  local tool="$1" payload="$2" dir="$3" row rc out err said="" decision=pass i input
  local -a launch
  for i in "${!ROW_TOOLS[@]}"; do
    [[ "${ROW_TOOLS[i]}" == "$tool" ]] || continue
    launch=("${ROW_WORDS[@]:ROW_STARTS[i]:ROW_COUNTS[i]}")
    input=$payload
    [[ "${ROW_KINDS[i]}" != twin ]] ||
      input=$(jq -c '.tool_name = "Bash" | .tool_input = {command: .tool_input.command}' <<<"$payload")
    rc=0
    out=$(cd "$dir" && env -u CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=true CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED=true HOME="$TEST_TMPDIR/home" TMPDIR="$TEST_TMPDIR/tmp" \
      CLAUDE_PLUGIN_ROOT="$(native "$ROOT")" CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data" \
      CLAUDE_PROJECT_DIR="$(native "$dir")" PATH="$TEST_TMPDIR/bin:$PATH" \
      "${launch[@]}" <<<"$input" 2>"$TEST_TMPDIR/err") || rc=$?
    err="$(<"$TEST_TMPDIR/err")"
    [[ -n "$err" ]] && said+="$err"$'\n'
    if [[ -n "$out" ]]; then
      row=$(jq -r '[.hookSpecificOutput.permissionDecision // (if .decision == "block" then "deny" else empty end) // "none",
          (.hookSpecificOutput.permissionDecisionReason // empty), (.reason // empty),
          (.hookSpecificOutput.additionalContext // empty), (.systemMessage // empty)] | .[]' <<<"$out" 2>/dev/null) ||
        row=$'unparsed\n'"stdout: $out"
      said+="${row#*$'\n'}"$'\n'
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
  done
  JUDGED_DECISION="$decision"
  JUDGED_LINES="$(normalize "$said" | LC_ALL=C sort -u | sed '/^$/d')"
}

SHFMT_VERSION="$(shfmt --version 2>&1)"
[[ "$SHFMT_VERSION" =~ ^v?[0-9]+(\.[0-9]+)*$ ]] || {
  bad "shfmt --version gives a release version, got: $SHFMT_VERSION"
  report
  exit 1
}
JQ_VER='def ver: ltrimstr("v") | split(".") | map(tonumber); def since: .since_shfmt // "0" | ver;'
CAPTURED="$TEST_TMPDIR/captured.jsonl"
: >"$CAPTURED"
declare -A WANT=()
if [[ -z "$CAPTURE" ]]; then
  while IFS=$'\t' read -r id rec; do
    WANT[$id]="$rec"
  done < <(jq -r --arg v "$SHFMT_VERSION" "$JQ_VER"'
    select(since <= ($v | ver)) | del(.since_shfmt) | "\(.id)\t\(tojson)"' <"$EXPECTED")
fi

TOTAL=0
while IFS= read -r case_json; do
  TOTAL=$((TOTAL + 1))
  in_suite_shard "$TOTAL" || continue
  IFS=$'\t' read -r id tool repo must_deny only < <(jq -r '[.id, .tool, (.repo // "plain"), (.deny // false), (.only // "any")] | @tsv' <<<"$case_json")
  [[ "$only" == any || "$only" == "$PLATFORM" ]] || continue
  dir="$TEST_TMPDIR/$repo"
  short_dir="$(short "$dir")"
  if [[ "$case_json" == *@DIR83@* && "$short_dir" != *"~"* ]]; then
    echo "skip: case $id ($tool): the temp volume has no 8.3 names"
    continue
  fi
  payload=$(MSYS_NO_PATHCONV=1 jq -c --arg d "$(native "$dir")" --arg s "$short_dir" '
    {session_id: "parity", hook_event_name: "PreToolUse", cwd: $d, tool_name: .tool,
     tool_input: ({command: (.command | gsub("@DIR@"; $d) | gsub("@DIR83@"; $s))} + (if .bg == true then {run_in_background: true} else {} end))}' \
    <<<"$case_json")
  judge "$tool" "${payload//@PERSON@/$PERSON}" "$dir"
  got=$(jq -cn --argjson id "$id" --arg d "$JUDGED_DECISION" --arg l "$JUDGED_LINES" \
    '{id: $id, decision: $d, lines: ($l | split("\n") | map(select(. != "")))}')
  if [[ "$must_deny" == true && -z "$CAPTURE" ]]; then
    if [[ "$JUDGED_DECISION" == deny ]]; then
      ok "case $id ($tool): some row refuses it, as the case requires"
    else
      bad "case $id ($tool): the case requires a refusal from some row, got $JUDGED_DECISION"
    fi
  fi
  if [[ -n "$CAPTURE" ]]; then
    printf '%s\n' "$got" >>"$CAPTURED"
  elif [[ "$got" == "${WANT[$id]-}" ]]; then
    ok "case $id ($tool): $JUDGED_DECISION"
  else
    bad "case $id ($tool): expected ${WANT[$id]-<no record>}, got $got"
  fi
done <"$CASES"

if [[ -n "$CAPTURE" ]]; then
  [[ -f "$EXPECTED" ]] || EXPECTED=/dev/null
  merged="$(jq -cs --arg v "$SHFMT_VERSION" --slurpfile got "$CAPTURED" --slurpfile cases "$CASES" "$JQ_VER"'
    . as $old | (($cases | map(.id)) - ($got | map(.id))) as $skipped
    | [$old[] | select(.id | IN($skipped[]))] + [$got[] | . as $g | [$old[] | select(.id == $g.id)] | sort_by(since)
      | (map(since <= ($v | ver)) | rindex(true)) as $at
      | if $at == null then [$g] + . else .[$at] |= {id} + (if .since_shfmt then {since_shfmt} else {} end) + $g end
      | .[]]
    | sort_by(.id) | .[]' <"$EXPECTED")" || exit 1
  printf '%s\n' "$merged" >"$CAPTURE"
  echo "captured $(wc -l <"$CAPTURED") cases from $ROOT"
  exit 0
fi

if ((SHARD_I > 1)); then
  report
  exit
fi

RECAPTURE="$TEST_TMPDIR/recapture/hooks"
mkdir -p "$RECAPTURE/fixtures"
cp "${BASH_SOURCE[0]}" "$RECAPTURE/suite.sh"
cp "$HOOK_DIR/guardrails-test-helpers.sh" "$RECAPTURE/"
jq -c 'select(.id == 19 or .id == 53), (select(.id == 258) | .only = "skipped")' <"$CASES" >"$RECAPTURE/fixtures/${CASES##*/}"
jq -c 'select(.id == 19 or .id == 53)' <"$EXPECTED" >"$TEST_TMPDIR/recapture.want"
printf '{"id":258,"decision":"deny","lines":["kept"]}\n' >>"$TEST_TMPDIR/recapture.want"
jq -c 'if .id == 19 then .decision = "stale" else . end' <"$TEST_TMPDIR/recapture.want" >"$RECAPTURE/fixtures/${EXPECTED##*/}"
bash "$RECAPTURE/suite.sh" --capture "$ROOT" "$RECAPTURE/fixtures/${EXPECTED##*/}" >/dev/null
assert_contains "recapture: the fixture holds a since_shfmt record" "$(<"$TEST_TMPDIR/recapture.want")" since_shfmt
assert_eq "recapture: a stale record is replaced; since_shfmt and skipped-case records stay" "$(<"$TEST_TMPDIR/recapture.want")" "$(<"$RECAPTURE/fixtures/${EXPECTED##*/}")"

report
