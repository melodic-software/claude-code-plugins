#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
LANE="$SCRIPT_DIR/worktree-review-lane.sh"
STATE="$XDG_STATE_HOME/worktree-reap"
VERDICTS="$STATE/verdicts"
mkdir -p "$STATE/runs"

STUB="$TEST_TMPDIR/stub"
mkdir -p "$STUB"
JUDGE="$STUB/judge"
JUDGE_RESULT="$SCRIPT_DIR/fixtures/worktree-review-lane/judge-result-release.json"
cat >"$JUDGE" <<EOF
#!/usr/bin/env bash
n=\$((\$(cat "$STUB/count" 2>/dev/null || printf 0) + 1))
printf '%s' "\$n" >"$STUB/count"
printf '%s\n' "\$@" >"$STUB/argv.\$n"
printf '%s' "\$PWD" >"$STUB/cwd.\$n"
cat >"$STUB/prompt.\$n"
mode="\$(cat "$STUB/mode")"
ok() { jq -c --argjson so "\$1" '.structured_output = \$so | .result = (\$so | tojson)' "$JUDGE_RESULT"; }
case "\$mode:\$n" in
  invalid-first:1) ok '{"verdict":"delete","keep_reason":"none","why":"x","evidence":[]}' ;;
  limit-after-1:1 | invalid-first:* | release:*) ok '{"verdict":"release","keep_reason":"none","why":"already on main","evidence":["git cherry -v: - abc st"]}' ;;
  limit-after-1:*) jq -c '.is_error = true | del(.structured_output) | .result = "Claude AI usage limit reached, try again later"' "$JUDGE_RESULT" ;;
  crash:*) printf 'segfault\n' >&2; exit 1 ;;
  publish:*) ok '{"verdict":"publish","keep_reason":"distinct-change","why":"new feature","evidence":["git log: abc feat"]}' ;;
  uncited:*) ok '{"verdict":"release","keep_reason":"none","why":"looks done","evidence":[]}' ;;
  *) ok '{"verdict":"keep","keep_reason":"held-draft","why":"plan draft","evidence":[".work/PLAN.md: draft"]}' ;;
esac
EOF
chmod +x "$JUDGE"

IFS=$'\t' read -r REPO _ORIGIN <<<"$(mkrepo_with_origin)"
printf '.work/\n' >"$REPO/.gitignore"
git -C "$REPO" add .gitignore
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO" commit -qm ignore
git -C "$REPO" push -q origin main >/dev/null 2>&1
ROOT="$(cd "$TEST_TMPDIR" && pwd -P)/root-lane"
mkdir -p "$ROOT"
mkwt() {
  git -C "$REPO" worktree add -q --no-track -b "feat/$1" "$ROOT/$1" origin/main >/dev/null 2>&1
  commit_at "$ROOT/$1" "$1.txt" "$1" "$1" "$2"
}
mkwt st-new $((OLD_TS + 300))
mkwt st-old $((OLD_TS + 100))
mkwt st-mid $((OLD_TS + 200))
mkwt held "$OLD_TS"
mkwt nm "$OLD_TS"
mkwt unk "$OLD_TS"
mkwt dirty "$OLD_TS"
mkwt locked "$OLD_TS"
printf 'edit\n' >>"$ROOT/dirty/dirty.txt"
git -C "$REPO" worktree lock "$ROOT/locked"

RUN="$STATE/runs/20990101T000000.1Z.jsonl"
write_run() {
  : >"$RUN"
  local n r
  for n in "$@"; do
    case "$n" in
      held) r=held-files ;;
      nm) r=no-manifest ;;
      unk) r=unknown-work ;;
      *) r=stranded ;;
    esac
    jq -cn --arg p "$ROOT/$n" --arg repo "$REPO" --arg b "feat/$n" --arg h "$(git -C "$ROOT/$n" rev-parse HEAD)" --arg r "$r" \
      '{type: "worktree", path: $p, repo: $repo, branch: $b, head: $h, verdict: "review", reason: $r, outcome: "kept", facts: {}}' >>"$RUN"
  done
  printf '{"type":"run","mode":"reap","end":"x","removed":0,"removed_kib":0,"would":0,"would_kib":0,"failed":0,"gh_calls":0,"cached":0,"root":"/","avail_before":"1","avail_after":"1","phases_ms":{},"memory_peak":"unknown","memory_cgroup":"unknown","stale_work":[]}\n' >>"$RUN"
}
lane() {
  CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE" WORKTREE_REAP_NOW="${LANE_NOW:-$NOW_TS}" bash "$LANE" "$@" >"$STUB/out" 2>&1
}
reset_stub() {
  rm -rf "${VERDICTS:?}" "$STUB"/argv.* "$STUB"/cwd.* "$STUB"/prompt.* "$STUB/count"
  printf '%s' "$1" >"$STUB/mode"
}
calls() { cat "$STUB/count" 2>/dev/null || printf 0; }
judged_paths() {
  local i
  for ((i = 1; i <= $(calls); i++)); do sed -n '/^--add-dir$/{n;p;}' "$STUB/argv.$i"; done | sed "s#^$ROOT/##" | paste -sd ' '
}
lane_line() { jq -c "select(.type == \"lane\") | $1" "$RUN" | tail -n 1; }
verdict_of() { jq -r "$2" "$(bash -c '. "$1/lib/worktree-verdicts.sh"; lane_verdict_file "$2" "$3"' _ "$SCRIPT_DIR" "$STATE" "$ROOT/$1")"; }

write_run st-new st-old st-mid held nm unk dirty locked
reset_stub keep
lane --cap 2
assert_exit "lane: a capped run exits 0" 0 "$?"
assert_eq "lane: the cap stops judging after 2 worktrees, oldest commit first" "st-old st-mid" "$(judged_paths)"
assert_eq "lane: each judged worktree gets a verdict file" "2" "$(find "$VERDICTS" -name '*.json' | wc -l | tr -d ' ')"
assert_eq "lane: the status line records the cap stop" '{"judged":2,"keep":2,"stopped_on":"cap"}' \
  "$(lane_line '{judged, keep, stopped_on}')"
assert_eq "lane: held-files, no-manifest and unknown-work rows are never selected; dirty and live-lock rows are skipped" \
  '{"dirty":1,"live-lock":1}' "$(lane_line '.skipped | {dirty, "live-lock": .["live-lock"]}')"
assert_eq "lane: a keep verdict carries its reason" "keep held-draft stranded" "$(verdict_of st-old '"\(.verdict) \(.keep_reason) \(.reason)"')"
assert_eq "lane: the status line counts keep verdicts by reason" '{"held-draft":2}' "$(lane_line .keeps)"

ARGV1="$(cat "$STUB/argv.1")"
for flag in --restricted --no-session-persistence --strict-mcp-config; do
  assert_contains "lane: the judge runs with $flag" "$ARGV1" "$flag"
done
assert_contains "lane: the judge gets only Read, Grep and Glob" "$ARGV1" $'--tools\nRead,Grep,Glob'
assert_contains "lane: the judge runs under dontAsk" "$ARGV1" $'--permission-mode\ndontAsk'
assert_contains "lane: the judge answer is held to a JSON schema" "$ARGV1" $'--output-format\njson\n--json-schema'
CWD1="$(cat "$STUB/cwd.1")"
if [[ "$CWD1" != "$ROOT"/* && "$CWD1" != "$REPO"* ]]; then pass "lane: the judge runs from a directory outside the worktree"; else fail "lane: judge cwd" "outside $ROOT" "$CWD1"; fi
assert_contains "lane: the prompt carries the review.md rubric" "$(cat "$STUB/prompt.1")" "## Lane verdicts"
assert_contains "lane: the prompt carries the unlanded commits" "$(cat "$STUB/prompt.1")" "st-old"

rm -f "$STUB/count"
lane --cap 5
assert_eq "lane: worktrees with a current verdict are skipped; the rest are judged" "st-new" "$(judged_paths)"
assert_eq "lane: the skip is counted as verdicted" "2" "$(lane_line '.skipped.verdicted')"

rm -f "$STUB/count"
mkdir -p "$ROOT/st-old/.work"
printf 'new draft\n' >"$ROOT/st-old/.work/PLAN.md"
lane --cap 5
assert_eq "lane: a keep is judged again once its worktree's held files change" "st-old" "$(judged_paths)"

rm -f "$STUB/count"
LANE_NOW=$((NOW_TS + 15 * 86400)) lane --cap 5
assert_eq "lane: keeps older than the 14-day recheck are judged again" "st-old st-mid st-new" "$(judged_paths)"

reset_stub limit-after-1
lane --cap 5
assert_exit "lane: a usage limit stops the run with exit 0" 0 "$?"
assert_eq "lane: the limit leaves the one verdict made before it" "1" "$(find "$VERDICTS" -name '*.json' | wc -l | tr -d ' ')"
assert_eq "lane: nothing is judged after the limit" "2" "$(calls)"
assert_eq "lane: the status line records the limit" '{"judged":2,"release":1,"stopped_on":"limit","errors":{"limit":1}}' \
  "$(lane_line '{judged, release, stopped_on, errors}')"

reset_stub invalid-first
lane --cap 5
assert_eq "lane: an answer outside the schema writes no verdict and the run goes on" '{"judged":3,"release":2,"schema_invalid":1}' \
  "$(lane_line '{judged, release, schema_invalid}')"

reset_stub crash
lane --cap 5
assert_exit "lane: a judge crash stops the run with exit 1" 1 "$?"
assert_eq "lane: the crash is the stop reason after one call" '1 crash' "$(calls) $(lane_line '.stopped_on' | tr -d '"')"

reset_stub publish
lane --cap 1
assert_eq "lane: publish is recorded as keep publish-pending until the publish flow exists" "keep publish-pending" \
  "$(verdict_of st-old '"\(.verdict) \(.keep_reason)"')"

reset_stub uncited
lane --cap 1
assert_eq "lane: a release with no evidence is recorded as keep uncited" "keep uncited" "$(verdict_of st-old '"\(.verdict) \(.keep_reason)"')"

assert_contains "lane: the reap report shows the lane status line" "$(bash "$REAP" --report "$RUN" 2>&1)" "review lane: judged 1 (release 0, keep 1"

[[ $FAILED -eq 0 ]] || exit 1
