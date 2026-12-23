#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
IFS=$'\t' read -r REPO_FF _ORIGIN_FF < <(mkrepo_with_origin) || exit 2
ROOT_FF="$TEST_TMPDIR/root-ff"
mkdir -p "$ROOT_FF"
git -C "$REPO_FF" worktree add -q --no-track -b feat/ff "$ROOT_FF/wt-ff" origin/main >/dev/null 2>&1
git -C "$REPO_FF" remote set-url origin "$TEST_TMPDIR/no-such-origin"
RUN_FF="$(run_reap --root "$ROOT_FF")"
assert_eq "record: a failed fetch records the repo's worktree" "keep fetch-failed kept" "$(row "$RUN_FF" /wt-ff)"

IFS=$'\t' read -r REPO_MISS _ORIGIN_MISS < <(mkrepo_with_origin) || exit 2
ROOT_MISS="$TEST_TMPDIR/root-miss"
mkdir -p "$ROOT_MISS"
git -C "$REPO_MISS" worktree add -q --no-track -b feat/miss "$ROOT_MISS/wt-miss" origin/main >/dev/null 2>&1
git -C "$REPO_MISS" worktree add -q --no-track -b feat/present "$ROOT_MISS/wt-present" origin/main >/dev/null 2>&1
rm -rf "${ROOT_MISS:?}/wt-miss"
RUN_MISS="$(run_reap --root "$ROOT_MISS" --dry-run)"
assert_eq "record: a missing directory is keep missing" "keep missing kept" "$(row "$RUN_MISS" /wt-miss)"

IFS=$'\t' read -r REPO_ST _ORIGIN_ST < <(mkrepo_with_origin) || exit 2
ROOT_ST="$TEST_TMPDIR/root-st"
mkdir -p "$ROOT_ST"
git -C "$REPO_ST" worktree add -q --no-track -b feat/st "$ROOT_ST/wt-st" origin/main >/dev/null 2>&1
commit_at "$ROOT_ST/wt-st" "st.txt" "st" "st" "$OLD_TS"
touch -d "@$OLD_TS" "$ROOT_ST/wt-st/.git"
RUN_ST="$(run_reap --root "$ROOT_ST" --dry-run)"
assert_eq "record: stranded work is review" "review stranded kept" "$(row "$RUN_ST" /wt-st)"

WEIRD_SCRIPTS="$TEST_TMPDIR/weird-scripts"
mkdir -p "$WEIRD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/worktree-claim-stale.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$WEIRD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$WEIRD_SCRIPTS/"
cat >"$WEIRD_SCRIPTS/landed-work.sh" <<EOF
#!/usr/bin/env bash
bash "$SCRIPT_DIR/landed-work.sh" "\$@" | awk 'BEGIN { FS = OFS = "\t" } NR > 1 { \$14 = "weird" } { print }'
exit "\${PIPESTATUS[0]}"
EOF
RUN_WEIRD="$(WORKTREE_REAP_SCRIPTS="$WEIRD_SCRIPTS" run_reap --root "$ROOT_ST" --dry-run)"
assert_eq "record: a fact value no case names is keep unknown" "keep unknown kept" "$(row "$RUN_WEIRD" /wt-st)"

IFS=$'\t' read -r REPO_OK _ORIGIN_OK < <(mkrepo_with_origin) || exit 2
ROOT_OK="$TEST_TMPDIR/root-ok"
mkdir -p "$ROOT_OK"
git -C "$REPO_OK" worktree add -q -b feat/ok "$ROOT_OK/wt-ok" origin/main >/dev/null 2>&1
commit_at "$ROOT_OK/wt-ok" "ok.txt" "ok" "ok" "$OLD_TS"
{
  git -C "$ROOT_OK/wt-ok" push -q -u origin feat/ok
  git -C "$ROOT_OK/wt-ok" push -q origin HEAD:refs/heads/keep-ok
  git -C "$REPO_OK" push -q origin --delete feat/ok
} >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_OK/wt-ok/.git"
RUN_OK="$(run_reap --root "$ROOT_OK" --dry-run)"
assert_eq "record: a [gone] worktree whose commits a remote holds (risk ok) is removable" \
  "remove landed would-remove" "$(row "$RUN_OK" /wt-ok)"

ODD_SCRIPTS="$TEST_TMPDIR/odd-scripts"
mkdir -p "$ODD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/worktree-claim-stale.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$ODD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/landed-work.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$ODD_SCRIPTS/"
printf '#!/usr/bin/env bash\nprintf '"'"'ODDSTATUS\\tx\\ty\\n'"'"'\nexit 1\n' >"$ODD_SCRIPTS/worktree-include.sh"
RUN_ODD="$(WORKTREE_REAP_SCRIPTS="$ODD_SCRIPTS" run_reap --root "$ROOT_OK" --dry-run)"
assert_eq "record: carried diff exit 1 with an unlisted status is keep carried-unreadable" \
  "keep carried-unreadable kept" "$(row "$RUN_ODD" /wt-ok)"

if $is_windows; then
  skip_case "record: a path holding a quote and a backslash: Windows file names cannot hold either"
else
  ROOT_Q="$TEST_TMPDIR/root-q"
  mkdir -p "$ROOT_Q"
  QNAME='wt-q"b\s' # portability-ok: a literal directory name, not a regex
  git -C "$REPO_ST" worktree add -q --no-track -b feat/q "$ROOT_Q/$QNAME" origin/main >/dev/null 2>&1
  touch -d "@$OLD_TS" "$ROOT_Q/$QNAME/.git"
  RUN_Q="$(run_reap --root "$ROOT_Q" --dry-run)"
  assert_eq "record: a path holding a quote and a backslash round-trips" "$ROOT_Q/$QNAME" \
    "$(jq -rs '.[] | select(.type == "worktree") | .path' "$RUN_Q" | sed "s|^$(physical_dir "$ROOT_Q")|$ROOT_Q|")"
fi

all_parse=yes
for f in "$RUNS"/*.jsonl; do
  jq -s . "$f" >/dev/null 2>&1 || all_parse="no: $f"
done
assert_eq "record: every run file parses as JSON lines" "yes" "$all_parse"

REVIEWS="$XDG_STATE_HOME/worktree-reap/reviews"
mkdir -p "$REVIEWS"
touch -d '15 days ago' "$RUNS/20200101T000000.000000Z.jsonl" "$REVIEWS/20200101T000000.000000Z.1.jsonl"
touch -d '13 days ago' "$RUNS/20200102T000000.000000Z.jsonl"
run_reap --root "$ROOT_MISS" --dry-run >/dev/null
assert_eq "a preview retains both old logs" "yes" \
  "$([[ -e "$RUNS/20200101T000000.000000Z.jsonl" && -e "$REVIEWS/20200101T000000.000000Z.1.jsonl" ]] && echo yes || echo no)"
run_reap --root "$ROOT_MISS" >/dev/null
assert_eq "record: a 15-day-old run file is deleted" "no" "$([[ -e "$RUNS/20200101T000000.000000Z.jsonl" ]] && echo yes || echo no)"
assert_eq "record: a 15-day-old review file is deleted" "no" "$([[ -e "$REVIEWS/20200101T000000.000000Z.1.jsonl" ]] && echo yes || echo no)"
assert_eq "record: a 13-day-old run file is kept" "yes" "$([[ -e "$RUNS/20200102T000000.000000Z.jsonl" ]] && echo yes || echo no)"

BEFORE_NOROOT="$(latest_run)"
bash "$REAP" --no-log --root "$TEST_TMPDIR/no-such-root" >/dev/null 2>&1
assert_eq "record: a run with no resolvable root writes no run file" "$BEFORE_NOROOT" "$(latest_run)"
: >"$RUNS/20990101T000000.000000Z.jsonl"
UNFINISHED_OUT="$(bash "$REAP" --report 2>&1)"
assert_exit "record: --report on a run file with no run line exits 1" 1 "$?"
assert_contains "record: --report names an unfinished run" "$UNFINISHED_OUT" "run did not finish"
rm -f "$RUNS/20990101T000000.000000Z.jsonl"

mkdir -p "$REPO_MISS/.work/old-item" "$REPO_MISS/.work/fresh-item"
printf 'old\n' >"$REPO_MISS/.work/old-item/notes.md"
printf 'new\n' >"$REPO_MISS/.work/fresh-item/notes.md"
touch -d '31 days ago' "$REPO_MISS/.work/old-item/notes.md" "$REPO_MISS/.work/old-item"
RUN_WORK="$(run_reap --root "$ROOT_MISS" --dry-run)"
STALE_WORK="$(tail -n 1 "$RUN_WORK" | jq -r '.stale_work[].path')"
assert_contains "report: a .work item with no file modified in 30 days is listed" "$STALE_WORK" "/.work/old-item"
assert_not_contains "report: a .work item with a fresh file is not listed" "$STALE_WORK" "fresh-item"
assert_eq "report: the run line names every phase" "carried,fetch,held-files,landed-work,remove,stale" \
  "$(tail -n 1 "$RUN_WORK" | jq -r '.phases_ms | keys | join(",")')"
assert_eq "report: phase times are integers" "true" \
  "$(tail -n 1 "$RUN_WORK" | jq '[.phases_ms[] | type == "number" and . == floor] | all')"
LOCALES="$(locale -a 2>/dev/null)"
if grep -qix 'de_DE.utf8' <<<"$LOCALES"; then
  RUN_DE="$(LC_ALL=de_DE.UTF-8 run_reap --root "$ROOT_MISS" --dry-run)"
  assert_eq "report: phase times stay integers under a comma-decimal locale" "true" \
    "$(tail -n 1 "$RUN_DE" | jq '[.phases_ms[] | type == "number" and . == floor] | all')"
fi
REPORT_WORK="$(bash "$REAP" --report "$RUN_WORK" 2>&1)"
assert_contains "report: prints the stale .work items" "$REPORT_WORK" "stale .work: 1 item(s)"
assert_contains "report: prints the phase times" "$REPORT_WORK" "phases: fetch="

printf '%s\n' '{"type":"lane","judged":3,"release":0,"keep":3,"schema_invalid":0,"skipped":{"verdicted":2,"dirty":1},"errors":{},"stopped_on":"","keeps":{"held-draft":3}}' >>"$RUN_WORK"
NO_JQ="$TEST_TMPDIR/path-no-jq"
path_without "$NO_JQ" jq
assert_eq "report: the python3 renderer prints what the jq renderer prints" "$(bash "$REAP" --report "$RUN_WORK" 2>&1)" \
  "$(PATH="$NO_JQ" bash "$REAP" --report "$RUN_WORK" 2>&1)"

[[ $FAILED -eq 0 ]] || exit 1
