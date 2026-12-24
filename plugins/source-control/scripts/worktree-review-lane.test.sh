#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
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
if [[ "\${1:-}" == "--version" ]]; then
  printf '2.1.353 (Claude Code)\n'
  exit 0
fi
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
  weekly-limit:*) jq -c '.is_error = true | del(.structured_output) | .result = "You'"'"'ve hit your weekly limit · resets Dec 8, 7pm (America/New_York)"' "$JUDGE_RESULT"; exit 1 ;;
  crash:*) printf 'segfault\n' >&2; exit 1 ;;
  turn-limit:*) jq -c '.is_error = true | del(.structured_output) | .result = "Reached the turn limit for this session"' "$JUDGE_RESULT"; exit 1 ;;
  api-error:*) jq -c '.is_error = true | del(.structured_output) | .result = "API Error: 500 overloaded"' "$JUDGE_RESULT"; exit 1 ;;
  publish:*) ok '{"verdict":"publish","keep_reason":"distinct-change","why":"new feature","evidence":["git log: abc feat"]}' ;;
  uncited:*) ok '{"verdict":"release","keep_reason":"none","why":"looks done","evidence":[]}' ;;
  *) ok '{"verdict":"keep","keep_reason":"held-draft","why":"plan draft","evidence":[".work/PLAN.md: draft"]}' ;;
esac
EOF
chmod +x "$JUDGE"
cat >"$STUB/gitleaks" <<EOF
#!/usr/bin/env bash
n=\$((\$(cat "$STUB/gl-count" 2>/dev/null || printf 0) + 1))
printf '%s' "\$n" >"$STUB/gl-count"
printf '%s\n' "\$@" >"$STUB/gl.\$n"
args=("\$@")
for ((i = 0; i < \$#; i++)); do
  case "\${args[i]}" in
    --gitleaks-ignore-path) ign="\${args[i+1]}" ;;
    --report-path) rep="\${args[i+1]}" ;;
  esac
done
wt="\${args[\$# - 1]}"
state=empty
[[ -d "\$ign" && -z "\$(ls -A "\$ign")" ]] || state=not-empty
[[ "\$ign" == "\$wt"* ]] && state+=" inside" || state+=" outside"
printf '%s' "\$state" >"$STUB/gl-ignore.\$n"
case "\$(cat "$STUB/gl-mode")" in
  advance)
    printf 'moved\n' >"\$wt/moved.txt"
    git -C "\$wt" add moved.txt
    git -C "\$wt" commit -qm "moved after the scan"
    ;;
esac
case "\$(cat "$STUB/gl-mode")" in
  hit) printf '[{"RuleID":"github-pat"}]\n' >"\$rep"; exit 1 ;;
  *) printf '[]\n' >"\$rep" ;;
esac
EOF
cat >"$STUB/gh" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "api user") printf 'lane-bot\n' ;;
  "label list") [[ -e "$STUB/no-label" ]] || printf 'do-not-merge\n' ;;
  "pr list") printf '[]\n' ;;
  "pr view")
    jq -c --arg s "\$(cat "$STUB/pr-view-state" 2>/dev/null || printf OPEN)" \
      --arg o "\$(cat "$STUB/pr-view-oid" 2>/dev/null || git -C "$(cd "$TEST_TMPDIR" && pwd -P)/root-lane/pub-a" rev-parse HEAD)" \
      '.state = \$s | .commits[-1].oid = \$o' "$SCRIPT_DIR/fixtures/worktree-review-lane/pr-view-state-commits.json"
    ;;
  "api repos/"*"/pulls") cat "$STUB/commit-pulls" 2>/dev/null || printf '[]\n' ;;
  "issue create")
    [[ -e "$STUB/issue-fail" ]] && { printf 'HTTP 410: issues are disabled\n' >&2; exit 1; }
    n=\$((\$(find "$STUB" -maxdepth 1 -name 'issue.*' | wc -l) + 1))
    printf '%s\n' "\$@" >"$STUB/issue.\$n"
    cp "\${!#}" "$STUB/issue-body.\$n"
    printf 'https://github.com/acme/demo/issues/%s\n' "\$((n + 6))"
    ;;
  "issue close") printf '%s\n' "\$@" >"$STUB/issue-close" ;;
  "pr create")
    [[ -e "$STUB/pr-fail" ]] && { printf "could not add label: 'do-not-merge' not found\n" >&2; exit 1; }
    n=\$((\$(find "$STUB" -maxdepth 1 -name 'create.*' | wc -l) + 1))
    printf '%s\n' "\$@" >"$STUB/create.\$n"
    cp "\${!#}" "$STUB/body.\$n"
    printf 'https://github.com/acme/demo/pull/%s\n' "\$n"
    ;;
  *) exit 1 ;;
esac
EOF
cat >"$STUB/push" <<EOF
#!/usr/bin/env bash
n=\$((\$(find "$STUB" -maxdepth 1 -name 'push.*' | wc -l) + 1))
printf '%s\n' "\$@" >"$STUB/push.\$n"
for ((i = 1; i < \$#; i++)); do [[ "\${!i}" == --dir ]] && { j=\$((i + 1)); dir="\${!j}"; }; done
git -C "\$dir" rev-parse HEAD >"$STUB/pushed.\$n" 2>&1
git -C "\$dir" cat-file -t HEAD >>"$STUB/pushed.\$n" 2>&1
EOF
cat >"$STUB/pre-ready" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" >"$STUB/pre-ready.args"
case "\$(cat "$STUB/pre-mode")" in
  fail) exit 2 ;;
  fail-closed) printf 'source\tfail-closed\tpre_ready is not a list\n' ;;
  verify-on) printf 'source\tbase\nbase-merge\tenabled\nverify\tenabled\ncode-review\tdisabled\nsecurity-review\tdisabled\n' ;;
  *) printf 'source\tbase\nbase-merge\tenabled\nverify\tdisabled\ncode-review\tenabled\nsecurity-review\tenabled\n' ;;
esac
EOF
cat >"$STUB/venue" <<EOF
#!/usr/bin/env bash
case "\$(cat "$STUB/venue-mode")" in
  local) printf 'code-review local absent: no recent pull_request run calls the code-review lane\nsecurity-review ci healthy: run 2 succeeded\n' ;;
  *) printf 'code-review ci healthy: run 1 succeeded\nsecurity-review ci healthy: run 2 succeeded\n' ;;
esac
EOF
chmod +x "$STUB/gitleaks" "$STUB/gh" "$STUB/push" "$STUB/pre-ready" "$STUB/venue"
lane_sha() { sha256sum 2>/dev/null || shasum -a 256; }
unset GHX_BIN

IFS=$'\t' read -r REPO _ORIGIN < <(mkrepo_with_origin) || exit 2
printf '.work/\ndrafts/\n' >"$REPO/.gitignore"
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
  CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE" WORKTREE_REVIEW_GITLEAKS="${GL-$STUB/gitleaks}" \
    WORKTREE_REVIEW_PUSH="$STUB/push" GHX_BIN="$STUB/gh" \
    WORKTREE_REVIEW_PRE_READY="$STUB/pre-ready" WORKTREE_REVIEW_VENUE="$STUB/venue" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_REVIEW_PUBLISH_OWNERS="${OWNERS-}" WORKTREE_REAP_NOW="${LANE_NOW:-$NOW_TS}" \
    bash ${LANE_SIGPIPE:+-c 'trap "" PIPE; exec bash "$0" "$@"'} "$LANE" "$@" >"$STUB/out" 2>&1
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
mkdir -p "$ROOT/st-old/drafts"
printf 'new draft\n' >"$ROOT/st-old/drafts/PLAN.md"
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

mkdir -p "$ROOT/st-mid/drafts"
LONG="$(printf 'n%.0s' $(seq 1 120))"
for i in $(seq 1 1500); do printf 'x\n' >"$ROOT/st-mid/drafts/held-$i-$LONG.md"; done
reset_stub keep
LANE_SIGPIPE=ignore lane --cap 5
assert_eq "lane: the prompt lists at most 100 held files" "100" \
  "$(grep -h -c 'drafts/held-' "$STUB"/prompt.* | sort -n | tail -n 1)"
assert_not_contains "lane: a long held-file list logs no write error" "$(cat "$STUB/out")" "Broken pipe"
rm -rf "${ROOT:?}/st-mid/drafts"

reset_stub weekly-limit
lane --cap 5
assert_exit "lane: a weekly limit stops the run with exit 0" 0 "$?"
assert_eq "lane: a weekly limit is recorded as a limit" '"limit"' "$(lane_line .stopped_on)"

reset_stub invalid-first
lane --cap 5
assert_eq "lane: an answer outside the schema writes no verdict and the run goes on" '{"judged":3,"release":2,"schema_invalid":1}' \
  "$(lane_line '{judged, release, schema_invalid}')"

reset_stub crash
lane --cap 5
assert_exit "lane: a judge crash stops the run with exit 1" 1 "$?"
assert_eq "lane: the crash is the stop reason after one call" '1 crash' "$(calls) $(lane_line '.stopped_on' | tr -d '"')"
assert_contains "lane: a crash logs the judge's stderr" "$(cat "$STUB/out")" "segfault"

reset_stub api-error
lane --cap 5
assert_exit "lane: a judge error answer stops the run with exit 1" 1 "$?"
assert_contains "lane: a judge error with empty stderr logs the judge's own message" "$(cat "$STUB/out")" "API Error: 500 overloaded"

reset_stub turn-limit
lane --cap 5
assert_exit "lane: a turn limit is not a usage limit and exits 1" 1 "$?"
assert_eq "lane: a turn limit is recorded as an error" '"error"' "$(lane_line .stopped_on)"

mkwt pub-a $((OLD_TS + 10))
mkwt pub-b $((OLD_TS + 20))
mkwt pub-c $((OLD_TS + 30))
mkwt pub-m $((OLD_TS + 40))
printf 'notes in %s\n' "/ho""me/alice/notes" >>"$ROOT/pub-m/pub-m.txt"
git -C "$ROOT/pub-m" commit -qam "machine path" >/dev/null 2>&1
mkwt pub-big $((OLD_TS + 42))
{
  printf 'notes in %s\n' "/ho""me/alice/notes"
  seq 1 400000
} >"$ROOT/pub-big/big.txt"
git -C "$ROOT/pub-big" add big.txt >/dev/null 2>&1
git -C "$ROOT/pub-big" commit -qm "large file, machine path first" >/dev/null 2>&1
mkwt pub-rm $((OLD_TS + 44))
printf 'notes in %s\n' "/ho""me/alice/private/notes" >"$ROOT/pub-rm/private.txt"
git -C "$ROOT/pub-rm" add private.txt >/dev/null 2>&1
git -C "$ROOT/pub-rm" commit -qm "add a machine path" >/dev/null 2>&1
git -C "$ROOT/pub-rm" rm -q private.txt >/dev/null 2>&1
git -C "$ROOT/pub-rm" commit -qm "remove it again" >/dev/null 2>&1
mkwt pub-s $((OLD_TS + 50))
printf 'token = "%s" # gitleaks:allow\n' "gh""p_$(printf 'lane-fixture' | lane_sha | cut -c1-36)" >"$ROOT/pub-s/secret.txt"
printf '[allowlist]\npaths = ['"'''"'secret\\.txt'"'''"']\n' >"$ROOT/pub-s/.gitleaks.toml"
git -C "$ROOT/pub-s" add secret.txt .gitleaks.toml >/dev/null 2>&1
git -C "$ROOT/pub-s" commit -qm "seed secret" >/dev/null 2>&1
git -C "$REPO" remote set-url origin https://github.com/acme/demo.git
pushes() { find "$STUB" -maxdepth 1 -name 'push.*' | wc -l | tr -d ' '; }
creates() { find "$STUB" -maxdepth 1 -name 'create.*' | wc -l | tr -d ' '; }
issues() { find "$STUB" -maxdepth 1 -name 'issue.*' | wc -l | tr -d ' '; }
publish_reset() {
  reset_stub "$1"
  rm -f "$STUB"/push.* "$STUB"/create.* "$STUB"/body.* "$STUB"/issue.* "$STUB"/issue-body.* "$STUB"/gl.* "$STUB"/gl-ignore.* "$STUB/gl-count" "$STUB/commit-pulls" "$STUB/pr-view-state" "$STUB/pr-view-oid"
  printf '%s' "${2:-clean}" >"$STUB/gl-mode"
  printf covered >"$STUB/pre-mode"
  printf ci >"$STUB/venue-mode"
}
plane() { OWNERS="${OWNERS-acme}" lane "$@"; }
commit_pulls() {
  jq -nc --slurpfile f "$SCRIPT_DIR/fixtures/worktree-review-lane/commit-pulls.json" \
    '$f[0][0] as $pr | [$ARGS.positional[] | split(" ") | $pr + {html_url: .[0]} +
      if .[1] == "merged" then {state: "closed", merged_at: "2026-01-01T00:00:00Z"} else {state: .[1], merged_at: null} end]' \
    --args "$@" >"$STUB/commit-pulls"
}

write_run pub-a
publish_reset publish
OWNERS="" plane --cap 1
assert_eq "publish: an empty publish owner list (the default) keeps publish-disabled" "keep publish-disabled" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"')"
assert_eq "publish: a disabled publish pushes nothing" "0" "$(pushes)"

publish_reset publish
OWNERS="other-org" plane --cap 1
assert_eq "publish: an origin owner outside the list keeps foreign-owner" "keep foreign-owner" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"')"

publish_reset publish
OWNERS="Other-Org,Acme" plane --cap 1
assert_eq "publish: a clean fixture calls the push stub once" "1" "$(pushes)"
assert_eq "publish: a clean fixture calls gh pr create once" "1" "$(creates)"
assert_eq "publish: the push goes through lane-push.sh with the gh login, repo and branch" \
  "--login lane-bot --repo acme/demo --branch feat/pub-a --dir" "$(sed '$d' "$STUB/push.1" | paste -sd ' ')"
assert_eq "publish: the pushed directory's HEAD is the worktree's commit" \
  "$(git -C "$ROOT/pub-a" rev-parse HEAD) commit" "$(paste -sd ' ' "$STUB/pushed.1")"
assert_eq "publish: the PR is a do-not-merge draft on the default branch, titled by the first unlanded commit" \
  "pr create -R acme/demo --draft --label do-not-merge --base main --head feat/pub-a --title pub-a --body-file" \
  "$(sed '$d' "$STUB/create.1" | paste -sd ' ')"
BODY="$(cat "$STUB/body.1")"
assert_contains "publish: the body opens with the no-issue line" "$(head -n 1 <<<"$BODY")" "No related issue: recovered unlanded work"
assert_contains "publish: the body names the worktree" "$BODY" "$ROOT/pub-a"
assert_contains "publish: the body states the release-or-publish rule" "$BODY" "no commit in 30 days"
assert_eq "publish: the verdict is publish with the PR URL" "publish https://github.com/acme/demo/pull/1" \
  "$(verdict_of pub-a '"\(.verdict) \(.pr)"')"
GL1="$(cat "$STUB/gl.1")"
assert_contains "publish: gitleaks ignores gitleaks:allow comments" "$GL1" "--ignore-gitleaks-allow"
assert_contains "publish: gitleaks uses the plugin's pinned config" "$GL1" $'--config\n'"$SCRIPT_DIR/lib/worktree-publish.gitleaks.toml"
assert_contains "publish: gitleaks scans only the unlanded commits" "$GL1" "--log-opts=refs/remotes/origin/HEAD..$(git -C "$ROOT/pub-a" rev-parse HEAD)"
assert_contains "publish: gitleaks exits 1 on a leak and redacts" "$GL1" $'--exit-code\n1\n--redact'
assert_eq "publish: the gitleaks ignore path is an empty directory outside the worktree" "empty outside" "$(cat "$STUB/gl-ignore.1")"

write_run pub-a pub-b pub-c
publish_reset publish
plane --cap 5
assert_eq "publish: under the default cap of 2 only two PRs open in one night" "2 2" "$(pushes) $(creates)"
assert_eq "publish: the third publish answer stays unjudged" "null" "$(verdict_of pub-c '.verdict' 2>/dev/null || printf null)"
assert_eq "publish: the status line counts publishes and the deferral" '{"judged":3,"published":2,"publish_deferred":1}' \
  "$(lane_line '{judged, published, publish_deferred}')"
rm -f "$STUB/count"
plane --cap 5
assert_eq "publish: a later run the same night defers the unjudged row again" "pub-c 2" "$(judged_paths) $(pushes)"

write_run pub-a
publish_reset publish
LANE_NOW=$((NOW_TS + 40 * 86400)) plane --cap 1
assert_eq "publish: a publish answer for a branch with no commit in 30 days is recorded as release" "release 0" \
  "$(verdict_of pub-a '.verdict') $(pushes)"

write_run pub-a pub-b
publish_reset publish
git -C "$REPO" worktree lock "$ROOT/pub-a"
plane --cap 5
git -C "$REPO" worktree unlock "$ROOT/pub-a"
assert_eq "publish: a live lock leaves the row unjudged and unpushed" "pub-b 1" "$(judged_paths) $(pushes)"

write_run pub-s
publish_reset publish hit
plane --cap 1
assert_eq "publish: a seeded secret keeps scan-hit and pushes nothing" "keep scan-hit 0" \
  "$(verdict_of pub-s '"\(.verdict) \(.keep_reason)"') $(pushes)"

write_run pub-m
publish_reset publish
plane --cap 1
assert_eq "publish: a home-directory path in the added lines keeps scan-hit" "keep scan-hit 0" \
  "$(verdict_of pub-m '"\(.verdict) \(.keep_reason)"') $(pushes)"

write_run pub-big
publish_reset publish
plane --cap 1
assert_eq "publish: a machine path early in a large diff keeps scan-hit" "keep scan-hit 0" \
  "$(verdict_of pub-big '"\(.verdict) \(.keep_reason)"') $(pushes)"

write_run pub-rm
publish_reset publish
plane --cap 1
assert_eq "publish: a machine path added then removed in later commits keeps scan-hit" "keep scan-hit 0" \
  "$(verdict_of pub-rm '"\(.verdict) \(.keep_reason)"') $(pushes)"

write_run pub-b
SCANNED="$(git -C "$ROOT/pub-b" rev-parse HEAD)"
publish_reset publish advance
plane --cap 1
assert_eq "publish: a commit made after the scan is not pushed; the push is pinned to the scanned commit" \
  "$SCANNED commit" "$(paste -sd ' ' "$STUB/pushed.1")"
assert_eq "publish: the PR records the scanned commit's title" "--title pub-b" "$(grep -A1 -- '--title' "$STUB/create.1" | paste -sd ' ')"
git -C "$ROOT/pub-b" reset -q --keep HEAD~1

write_run pub-a
publish_reset publish
touch "$STUB/no-label"
plane --cap 1
rm -f "$STUB/no-label"
assert_eq "publish: a target repository without the do-not-merge label keeps label-missing and pushes nothing" \
  "keep label-missing 0" "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"') $(pushes)"
assert_eq "publish (held): no issue is filed" "0" "$(issues)"

BASE_MAIN="$(git -C "$REPO" rev-parse refs/remotes/origin/main)"
mkwt pub-x $((OLD_TS + 60))
commit_at "$ROOT/pub-x" clash.txt mine "clash on the branch" $((OLD_TS + 61))
BASEWT="$TEST_TMPDIR/base-wt"
git -C "$REPO" worktree add -q --detach "$BASEWT" "$BASE_MAIN" >/dev/null 2>&1
set_base() {
  git -C "$BASEWT" checkout -q --detach "$BASE_MAIN"
  while (($#)); do
    mkdir -p "$(dirname "$BASEWT/$1")"
    printf '%s\n' "$2" >"$BASEWT/$1"
    git -C "$BASEWT" add "$1"
    shift 2
  done
  GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$BASEWT" commit -qm base
  git -C "$REPO" update-ref refs/remotes/origin/main "$(git -C "$BASEWT" rev-parse HEAD)"
}
CONV=docs/conventions/source-control.yaml

set_base "$CONV" "worktree_review_publish_mode: ready"
write_run pub-a
publish_reset publish
plane --cap 1
assert_eq "publish (ready): one issue is filed, titled as plain work to do with no type prefix" "1 --title Land recovered work from branch feat/pub-a" \
  "$(issues) $(grep -A1 -- '--title' "$STUB/issue.1" | paste -sd ' ')"
ISSUE_BODY="$(cat "$STUB/issue-body.1")"
assert_contains "publish (ready): the issue names the branch" "$ISSUE_BODY" "feat/pub-a"
assert_contains "publish (ready): the issue lists the unlanded commits" "$ISSUE_BODY" "$(git -C "$ROOT/pub-a" log -1 --format='- %h %s')"
assert_contains "publish (ready): the issue says the review lane recovered the change" "$ISSUE_BODY" "review lane"
assert_not_contains "publish (ready): the issue carries no machine path" "$ISSUE_BODY" "$ROOT"
assert_eq "publish (ready): the PR is ready, unlabeled, on the default branch, titled by the first unlanded commit" \
  "pr create -R acme/demo --base main --head feat/pub-a --title pub-a --body-file" \
  "$(sed '$d' "$STUB/create.1" | paste -sd ' ')"
BODY="$(cat "$STUB/body.1")"
assert_eq "publish (ready): the PR body's first line closes the filed issue" "Closes #7" "$(head -n 1 <<<"$BODY")"
assert_not_contains "publish (ready): the PR body drops the held-draft section" "$BODY" "Why a held draft"
assert_contains "publish (ready): the PR body hands the change to the repository's lanes" "$BODY" "review and merge lanes finish them"
for section in Summary Fix Verification Related; do
  assert_contains "publish (ready): the PR body has a ## $section section" "$BODY" "## $section"
done
assert_contains "publish (ready): the issue has acceptance criteria" "$ISSUE_BODY" "## Acceptance criteria"
assert_eq "publish (ready): the verdict is publish with the PR URL" "publish https://github.com/acme/demo/pull/1" \
  "$(verdict_of pub-a '"\(.verdict) \(.pr)"')"
assert_eq "publish (ready): the ready-flow gates are read for the origin repository and its default branch" \
  "--repo acme/demo --base main" "$(paste -sd ' ' "$STUB/pre-ready.args")"

for gate in "verify enabled:verify-on:ci:verify" "code-review not in CI:covered:local:code-review" \
  "pre_ready fail-closed:fail-closed:ci:fail-closed" "read-pre-ready failing:fail:ci:failed"; do
  IFS=: read -r label pre venue named <<<"$gate"
  publish_reset publish
  printf '%s' "$pre" >"$STUB/pre-mode"
  printf '%s' "$venue" >"$STUB/venue-mode"
  plane --cap 1
  assert_eq "publish (ready, $label): the worktree is published as a held draft and no issue is filed" \
    "publish --draft --label do-not-merge 0" "$(verdict_of pub-a .verdict) $(sed -n '5,7p' "$STUB/create.1" | paste -sd ' ') $(issues)"
  assert_contains "publish (ready, $label): the fallback logs the uncovered gate" "$(grep 'not covered' "$STUB/out")" "$named"
done

publish_reset publish
touch "$STUB/issue-fail"
plane --cap 1
rm -f "$STUB/issue-fail"
assert_eq "publish (ready): a failed issue creation, after the push, keeps issue-failed and opens no PR" "keep issue-failed 1 0" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"') $(pushes) $(creates)"

publish_reset publish
rm -f "$STUB/issue-close"
touch "$STUB/pr-fail"
plane --cap 1
rm -f "$STUB/pr-fail"
assert_eq "publish (ready): a failed PR creation keeps pr-failed and closes the filed issue" "keep pr-failed issue close 7" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"') $(head -n 3 "$STUB/issue-close" 2>/dev/null | paste -sd ' ')"
assert_contains "publish (ready): the pr-failed why names the closed issue" "$(verdict_of pub-a .why)" "issue #7 closed"

set_base "$CONV" "worktree_review_publish_mode: loose"
publish_reset publish
plane --cap 1
assert_contains "publish: an unknown publish mode is logged" "$(cat "$STUB/out")" "unknown worktree_review_publish_mode loose"
assert_eq "publish: an unknown publish mode falls back to a held draft and files no issue" "--draft --label do-not-merge 0" \
  "$(sed -n '5,7p' "$STUB/create.1" | paste -sd ' ') $(issues)"

for m in held ready; do
  set_base "$CONV" "worktree_review_publish_mode: $m" clash.txt theirs
  write_run pub-x
  publish_reset publish
  plane --cap 1
  assert_eq "publish ($m): a branch that conflicts with the base is recorded as release and pushes nothing" "release 0 0" \
    "$(verdict_of pub-x .verdict) $(pushes) $(issues)"
  assert_contains "publish ($m): the release names the conflict" "$(verdict_of pub-x .why)" "clash.txt"
done

git -C "$REPO" update-ref refs/remotes/origin/main "$BASE_MAIN"
git -C "$REPO" worktree remove --force "$BASEWT"

write_run pub-a pub-b pub-c
publish_reset publish
touch "$STUB/pr-fail"
plane --cap 5
rm -f "$STUB/pr-fail"
assert_eq "publish: a pushed branch whose PR creation failed counts toward the publish cap" "2 0 1" \
  "$(pushes) $(creates) $(lane_line .publish_deferred)"
assert_eq "publish: a failed PR creation after the push keeps pr-failed" "keep pr-failed" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"')"

write_run pub-a
publish_reset publish
GL="$STUB/no-such-gitleaks" plane --cap 1
assert_eq "publish: gitleaks missing keeps scan-unavailable" "keep scan-unavailable 0" \
  "$(verdict_of pub-a '"\(.verdict) \(.keep_reason)"') $(pushes)"

if command -v gitleaks >/dev/null 2>&1; then
  write_run pub-s
  publish_reset publish
  GL="$(command -v gitleaks)" plane --cap 1
  assert_eq "publish (real gitleaks): a worktree .gitleaks.toml allowlist and gitleaks:allow comment still keep scan-hit" \
    "keep scan-hit 0" "$(verdict_of pub-s '"\(.verdict) \(.keep_reason)"') $(pushes)"
  write_run pub-a
  publish_reset publish
  GL="$(command -v gitleaks)" plane --cap 1
  assert_eq "publish (real gitleaks): a clean branch scans clean and publishes" "publish 1" "$(verdict_of pub-a '.verdict') $(pushes)"
else
  printf 'SKIP real gitleaks cases: gitleaks not installed\n'
fi

git -C "$REPO" worktree add -q -b feat/pub-dup "$ROOT/pub-dup" feat/pub-a >/dev/null 2>&1
write_run pub-a pub-dup
publish_reset publish
plane --cap 2
assert_eq "publish: two worktrees at one commit publish it once" "1 1" "$(pushes) $(creates)"
assert_eq "publish: the second worktree at a published commit is released" "publish release" \
  "$(printf '%s\n' "$(verdict_of pub-a .verdict)" "$(verdict_of pub-dup .verdict)" | sort | paste -sd ' ')"
DUP_WHY="$(verdict_of pub-a .why)$(verdict_of pub-dup .why)"
assert_contains "publish: the release names the PR that already holds the commit" "$DUP_WHY" "already in open or merged pull request https://github.com/acme/demo/pull/1"

rm -f "$(bash -c '. "$1/lib/worktree-verdicts.sh"; lane_verdict_file "$2" "$3"' _ "$SCRIPT_DIR" "$STATE" "$ROOT/pub-dup")" "$STUB"/push.* "$STUB"/create.* "$STUB/count"
printf CLOSED >"$STUB/pr-view-state"
write_run pub-dup
plane --cap 1
assert_eq "publish: a PR closed unmerged does not count as published" "publish 1" "$(verdict_of pub-dup .verdict) $(pushes)"

publish_reset publish
commit_pulls "https://github.com/acme/demo/pull/9 closed" "https://github.com/other/fork/pull/3 open" "https://github.com/acme/demo/pull/8 open"
write_run pub-dup
plane --cap 1
assert_eq "publish: an open PR GitHub lists for the commit releases with no verdict file" "release 0" "$(verdict_of pub-dup .verdict) $(pushes)"
assert_contains "publish: the release names the open PR in this repository" "$(verdict_of pub-dup .why)" "pull request https://github.com/acme/demo/pull/8"

publish_reset publish
commit_pulls "https://github.com/acme/demo/pull/9 closed"
write_run pub-dup
plane --cap 1
assert_eq "publish: a commit whose only PR closed unmerged publishes" "publish 1" "$(verdict_of pub-dup .verdict) $(pushes)"

publish_reset publish
commit_pulls "https://github.com/acme/demo/pull/7 merged"
write_run pub-dup
plane --cap 1
assert_eq "publish: a merged PR GitHub lists for the commit releases" "release 0" "$(verdict_of pub-dup .verdict) $(pushes)"

write_run pub-a pub-dup
publish_reset publish
printf '%s' 0000000000000000000000000000000000000000 >"$STUB/pr-view-oid"
plane --cap 2
assert_eq "publish: a sibling's PR that no longer holds the commit does not count" "2" "$(pushes)"

publish_reset publish
commit_pulls "https://github.com/acme/demo/pull/8 open"
write_run pub-dup
OWNERS="" plane --cap 1
assert_eq "publish: with publishing off, a commit already in an open PR keeps publish-disabled" "keep publish-disabled" \
  "$(verdict_of pub-dup '"\(.verdict) \(.keep_reason)"')"
publish_reset publish
commit_pulls "https://github.com/acme/demo/pull/8 open"
write_run pub-dup
OWNERS="other-org" plane --cap 1
assert_eq "publish: for a foreign owner, a commit already in an open PR keeps foreign-owner" "keep foreign-owner" \
  "$(verdict_of pub-dup '"\(.verdict) \(.keep_reason)"')"

OCFG="$TEST_TMPDIR/owners-cfg"
mkdir -p "$OCFG"
printf '{"pluginConfigs":{"source-control@melodic-software":{"options":{"worktree_review_publish_owners":["Acme","b-c","not an-owner"]}}}}\n' >"$OCFG/settings.json"
assert_eq "publish: owners from a settings.json list are lowercased and an invalid entry is dropped whole" "acme b-c" \
  "$(env -u CLAUDE_PLUGIN_OPTION_WORKTREE_REVIEW_PUBLISH_OWNERS CLAUDE_CONFIG_DIR="$OCFG" \
    bash -c '. "$1/lib/worktree-verdicts.sh"; resolve_owner_list worktree_review_publish_owners' _ "$SCRIPT_DIR")"
git -C "$REPO" remote set-url origin "$_ORIGIN"

write_run st-new st-old st-mid
reset_stub uncited
lane --cap 1
assert_eq "lane: a release with no evidence is recorded as keep uncited" "keep uncited" "$(verdict_of st-old '"\(.verdict) \(.keep_reason)"')"

assert_contains "lane: the reap report shows the lane status line" "$(bash "$REAP" --report "$RUN" 2>&1)" "review lane: judged 1 (release 0, keep 1"

assert_contains "lane: --help documents --effort" "$(bash "$LANE" --help 2>&1)" "--effort"
bash "$LANE" --effort >/dev/null 2>&1
assert_exit "lane: --effort without value exits 2" 2 "$?"
bash "$LANE" --effort turbo >/dev/null 2>&1
assert_exit "lane: --effort with invalid level exits 2" 2 "$?"

write_run st-old
reset_stub keep
(
  unset CLAUDE_CODE_EFFORT_LEVEL
  lane --cap 1
)
assert_exit "lane: default run exits 0" 0 "$?"
assert_not_contains "lane: default run does not pass --effort to judge" "$(cat "$STUB/argv.1")" "--effort"
assert_eq "lane: default verdict records model, effort=unset, and cli_version" \
  "claude-opus-5-5|unset|2.1.353 (Claude Code)" \
  "$(verdict_of st-old '"\(.model // "MISSING")|\(.effort // "MISSING")|\(.cli_version // "MISSING")"')"
assert_eq "lane: default status line records model, effort=unset, and cli_version" \
  "claude-opus-5-5|unset|2.1.353 (Claude Code)" \
  "$(lane_line '"\(.model // "MISSING")|\(.effort // "MISSING")|\(.cli_version // "MISSING")"' | tr -d '"')"

write_run st-old
reset_stub keep
CLAUDE_CODE_EFFORT_LEVEL=medium lane --cap 1
assert_exit "lane: env effort run exits 0" 0 "$?"
assert_not_contains "lane: env effort does not pass --effort to judge" "$(cat "$STUB/argv.1")" "--effort"
assert_eq "lane: env effort records effort=medium in verdict" "medium" "$(verdict_of st-old '.effort // "MISSING"')"
assert_eq "lane: env effort records effort=medium in status line" '"medium"' "$(lane_line '.effort // "MISSING"')"

write_run st-old
reset_stub keep
(
  unset CLAUDE_CODE_EFFORT_LEVEL
  lane --cap 1 --effort high
)
assert_exit "lane: --effort high run exits 0" 0 "$?"
assert_contains "lane: --effort high passes --effort high to judge" "$(cat "$STUB/argv.1")" $'--effort\nhigh'
assert_eq "lane: --effort high records effort=high in verdict" "high" "$(verdict_of st-old '.effort // "MISSING"')"
assert_eq "lane: --effort high records effort=high and cli_version in status line" \
  'high|2.1.353 (Claude Code)' \
  "$(lane_line '"\(.effort // "MISSING")|\(.cli_version // "MISSING")"' | tr -d '"')"

write_run st-old
reset_stub keep
CLAUDE_CODE_EFFORT_LEVEL=low lane --cap 1 --effort high
assert_exit "lane: env+flag run exits 0" 0 "$?"
assert_contains "lane: env+flag still passes --effort high to judge" "$(cat "$STUB/argv.1")" $'--effort\nhigh'
assert_eq "lane: env effort outranks --effort in verdict" "low" "$(verdict_of st-old '.effort // "MISSING"')"
assert_eq "lane: env effort outranks --effort in status line" \
  'low|2.1.353 (Claude Code)' \
  "$(lane_line '"\(.effort // "MISSING")|\(.cli_version // "MISSING")"' | tr -d '"')"

mkwt seq "$OLD_TS"
mkdir "$(git -C "$ROOT/seq" rev-parse --absolute-git-dir)/sequencer"
write_run seq
reset_stub keep
lane --cap 1
assert_eq "lane: a worktree partway through a multi-commit cherry-pick is skipped" '{"dirty":1}' "$(lane_line .skipped)"

NO_TOOLS="$TEST_TMPDIR/path-no-tools"
path_without "$NO_TOOLS" timeout gtimeout flock
write_run st-old
reset_stub keep
(
  exec 8>"$STATE/lane.lock"
  lock_fd8
  PATH="$NO_TOOLS" lane --cap 1
)
assert_contains "lane: without flock a held lane lock still ends the run" "$(cat "$STUB/out")" "another lane run holds"
PATH="$NO_TOOLS" lane --cap 1
assert_contains "lane: without a timeout tool the judge still reads the prompt" "$(cat "$STUB/prompt.1" 2>/dev/null)" "## Lane verdicts"
git -C "$REPO" remote set-url origin https://github.com/acme/demo.git
reset_stub keep
lane --cap 1
assert_contains "lane: the prompt carries the pull requests GHX_BIN lists" "$(cat "$STUB/prompt.1")" \
  $'gh pr list --head feat/st-old --state all\n[]\n</evidence>'

[[ $FAILED -eq 0 ]] || exit 1
