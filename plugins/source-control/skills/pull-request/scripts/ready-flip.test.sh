#!/usr/bin/env bash
# test-scope: plugins/source-control/skills/pull-request/scripts/pr-worktree.sh
# test-scope: plugins/source-control/skills/pull-request/scripts/ready-wait.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REF="${SCRIPT_DIR%/*/*/*}/reference/providers/github/pull-request/ready-for-review.md"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

REPORT_REF="$SKILL_DIR/reference/ready-for-review-publish.md"

block() {
  # shellcheck disable=SC2016 # ${FLOW_CHECKOUT:-.} expands in the generated script
  awk -v h="$1" -v n="${2:-1}" '$0 == h { on = 1; next } on && !f && /^## / { exit }
    on && /^```bash/ { if (++i == n) f = 1; next } f && /^```/ { exit } f' "${3:-$REF}" |
    sed -e "s#<skill-dir>#$SKILL_DIR#g" -e 's#<checkout>#${FLOW_CHECKOUT:-.}#g'
}

FLOW="$TEST_TMPDIR/flow.sh"
# shellcheck disable=SC2016 # the echoed lines expand in the generated script, not this one
{
  block "## Wait for the push's CI run"
  echo 'echo "WAITED=${FOUND:-skipped} HEAD_SHA=$HEAD_SHA"'
  block "## Flip to ready"
  echo 'echo "FLIP_EXIT=$FLIP"'
  block "## Confirm a ready run" 1
  block "## Confirm a ready run" 2
  echo 'echo "CONFIRM=$?"'
} >"$FLOW"
if ! grep -q 'verify-gate.sh" check --head' "$FLOW" || ! grep -q ' != 0 \] && ready_run_seen$' "$FLOW"; then
  echo "FAIL: the wait, flip and confirmation blocks were not found in $REF" >&2
  exit 1
fi

inline_wait() {
  grep -Eq '(^|[^[:alnum:]_])(sleep|for|while|until)([^[:alnum:]_]|$)' <<<"$1" && echo yes || echo no
}
REFRESH=$(block "## Refresh the base with a merge")
assert_contains "the base refresh block waits through ready-wait.sh" "$REFRESH" "ready-wait.sh\" head-left"
assert_contains "the push's CI run wait goes through ready-wait.sh" "$(cat "$FLOW")" "ready-wait.sh\" push-runs"
assert_eq "the wait, flip and confirm blocks hold no inline sleep or loop" no "$(inline_wait "$(cat "$FLOW")")"
assert_eq "the base refresh block holds no inline sleep or loop" no "$(inline_wait "$REFRESH")"
assert_eq "an inline PR poll loop is seen as an inline wait" yes \
  "$(inline_wait "for _ in \$(seq 12); do gh pr view 5 --json headRefOid; sleep 5; done")"

REPORT="$TEST_TMPDIR/report.sh"
block "## 2.5.7 Report" 1 "$REPORT_REF" >"$REPORT"
if ! grep -q 'confirm-verdict.sh" show --head' "$REPORT"; then
  echo "FAIL: the confirm verdict block was not found in $REPORT_REF" >&2
  exit 1
fi

REPO="$TEST_TMPDIR/repo"
git init -q "$REPO"
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m before
BEFORE=$(git -C "$REPO" rev-parse HEAD)
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m review-fix
PUSHED=$(git -C "$REPO" rev-parse HEAD)

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
printf '#!/usr/bin/env bash\nexit 0\n' >"$STUB_DIR/sleep"
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
if [[ "${GH_REPO:-}" != acme/tool && " $* " != *" -R acme/tool "* ]]; then
  echo "stub gh: no repository named for: $*" >&2
  exit 1
fi
pr_head() {
  if [[ ! -e "$STUB_STATE/read" ]]; then
    : >"$STUB_STATE/read"
    echo "$STUB_STALE"
  else
    echo "${STUB_FORGE:-$STUB_PUSHED}"
  fi
}
runs() {
  echo "$1" >>"$STUB_STATE/runs"
  if [[ "$2" == *index* ]]; then
    echo "$1" >>"$STUB_STATE/confirm-polls"
    [[ "$1" == "$STUB_PUSHED" && -e "$STUB_STATE/flipped" ]] && echo 1 || echo 0
  elif [[ "$1" == "$STUB_PUSHED" ]]; then
    [[ "$2" == *length* ]] && echo 2 || echo '[11,12]'
  else
    [[ "$2" == *length* ]] && echo 0 || echo '[]'
  fi
}
case "$1 $2" in
"pr view")
  if [[ "$*" == *headRefName* ]]; then
    echo "$STUB_BRANCH $STUB_OID"
  else
    pr_head
  fi
  ;;
"api repos/{owner}/{repo}/pulls/5") echo "$(pr_head) https://github.com/acme/tool/pull/5" ;;
"api repos/{owner}/{repo}/actions/runs?"*)
  commit=${2#*head_sha=}
  runs "${commit%%&*}" "$*"
  ;;
"run list")
  args="$*" commit=""
  while (($# > 0)); do
    [[ "$1" == --commit ]] && commit="$2"
    shift
  done
  runs "$commit" "$args"
  ;;
"pr ready") echo "$*" >>"$STUB_STATE/flipped" ;;
*) exit 1 ;;
esac
STUB_EOF
chmod +x "$STUB_DIR/gh" "$STUB_DIR/sleep"

RUN=0
new_state() {
  RUN=$((RUN + 1))
  STATE="$TEST_TMPDIR/state-$RUN"
  mkdir -p "$STATE/verify"
  [[ -z "${1:-}" ]] || READY_VERIFY_DIR="$STATE/verify" bash "$SKILL_DIR/scripts/verify-gate.sh" record --head "$1" --result pass
}

STUB_BRANCH=$(git -C "$REPO" branch --show-current)
run_flow() {
  (
    unset GH_REPO
    [[ -z "${FLOW_GH_REPO-acme/tool}" ]] || export GH_REPO="${FLOW_GH_REPO-acme/tool}"
    cd "${FLOW_CWD:-$REPO}" && PATH="$STUB_DIR:$PATH" FLOW_CHECKOUT="${FLOW_CHECKOUT:-.}" STUB_STATE="$STATE" STUB_STALE="$1" STUB_PUSHED="$PUSHED" \
      STUB_FORGE="${3:-$PUSHED}" STUB_BRANCH="$STUB_BRANCH" STUB_OID="${STUB_OID:-$BEFORE}" \
      READY_VERIFY_DIR="$STATE/verify" PR_NUMBER=5 REPO=acme/tool HEAD_BEFORE="$2" timeout 30 bash "$FLOW" 2>&1
  )
}

new_state "$PUSHED"
out=$(run_flow "$BEFORE" "$BEFORE")
assert_contains "lagging forge: the wait finds the pushed commit's runs" "$out" "WAITED=1 HEAD_SHA=$PUSHED"
assert_contains "lagging forge: the guarded flip passes on the pushed commit" "$out" "FLIP_EXIT=0"
assert_eq "lagging forge: the PR is flipped once" "pr ready 5 -R acme/tool" "$(cat "$STATE/flipped" 2>/dev/null)"
assert_not_contains "lagging forge: no run list asks about the pre-push commit" "$(cat "$STATE/runs")" "$BEFORE"
assert_contains "lagging forge: the confirmation sees the ready run, so no toggle" "$out" "CONFIRM=0"

new_state ""
out=$(run_flow "$BEFORE" "$BEFORE")
assert_contains "no verify record for the pushed commit: the guard refuses" "$out" "FLIP_EXIT=2"
[[ -e "$STATE/flipped" ]] && flipped=yes || flipped=no
assert_eq "no verify record for the pushed commit: the PR is not flipped" "no" "$flipped"
assert_contains "no verify record for the pushed commit: the confirmation returns 1" "$out" "CONFIRM=1"
[[ -e "$STATE/confirm-polls" ]] && polled=yes || polled=no
assert_eq "no verify record for the pushed commit: the refused flip polls for no ready run" "no" "$polled"

new_state "$BEFORE"
out=$(run_flow "$BEFORE" "$BEFORE")
assert_contains "a record for the pre-push commit only: the guard refuses" "$out" "FLIP_EXIT=2"

confirm_record() { CONFIRM_VERDICT_DIR="$STATE/confirm" bash "$SKILL_DIR/scripts/confirm-verdict.sh" record "$@"; }
run_report() {
  (cd "$REPO" && PATH="$STUB_DIR:$PATH" GH_REPO=acme/tool STUB_STATE="$STATE" STUB_BRANCH="$STUB_BRANCH" STUB_OID="$PUSHED" \
    CONFIRM_VERDICT_DIR="$STATE/confirm" PR_NUMBER=5 timeout 30 bash "$REPORT" 2>&1)
}

new_state "$PUSHED"
confirm_record --head "$PUSHED" --verdict 'NEEDS WORK' --missing 'AC1: unmet' --partial 'AC2: half'
assert_exit "a NEEDS WORK verdict with items is recorded for the head" 0 "$?"
READY_VERIFY_DIR="$STATE/verify" bash "$SKILL_DIR/scripts/verify-gate.sh" check --head "$PUSHED"
assert_exit "a NEEDS WORK verdict leaves the head's verify pass as it was" 0 "$?"
out=$(CONFIRM_VERDICT_DIR="$STATE/confirm" run_flow "$BEFORE" "$BEFORE")
assert_contains "a NEEDS WORK verdict for the head: the guarded flip passes" "$out" "FLIP_EXIT=0"
assert_eq "a NEEDS WORK verdict for the head: the PR is flipped once" "pr ready 5 -R acme/tool" "$(cat "$STATE/flipped" 2>/dev/null)"
out=$(run_report)
assert_exit "the report's confirm verdict line exits 0 after the flip" 0 "$?"
assert_eq "the report names NEEDS WORK for the head and each MISSING or PARTIAL item" "confirm: NEEDS WORK for head $PUSHED
  MISSING: AC1: unmet
  PARTIAL: AC2: half" "$out"

new_state ""
confirm_record --head "$PUSHED" --verdict CONFIRMED
assert_exit "a CONFIRMED verdict with no items is recorded for the head" 0 "$?"
out=$(CONFIRM_VERDICT_DIR="$STATE/confirm" run_flow "$BEFORE" "$BEFORE")
assert_contains "a CONFIRMED verdict does not stand in for a missing verify record" "$out" "FLIP_EXIT=2"
assert_eq "the report names a CONFIRMED verdict for the head" "confirm: CONFIRMED for head $PUSHED" "$(run_report)"

new_state "$PUSHED"
confirm_record --head "$BEFORE" --verdict 'NEEDS WORK' --missing 'AC1: unmet'
assert_exit "a verdict is recorded for the pre-push head only" 0 "$?"
out=$(CONFIRM_VERDICT_DIR="$STATE/confirm" run_flow "$BEFORE" "$BEFORE")
assert_contains "no confirm verdict for the head: the guarded flip passes" "$out" "FLIP_EXIT=0"
out=$(run_report)
assert_exit "the report's confirm verdict line exits 0 with no verdict for the head" 0 "$?"
assert_eq "a verdict for an earlier head only: the report says none is recorded for this head" \
  "confirm: no verdict recorded for head $PUSHED" "$out"

measure_record() { CONFIRM_VERDICT_DIR="$STATE/confirm" bash "$SKILL_DIR/scripts/confirm-verdict.sh" record --of measure "$@"; }

for verdict in 'CANNOT QUANTIFY' DEGRADED 'NOT CONFIRMED' INCONCLUSIVE MIXED CONFIRMED; do
  new_state "$PUSHED"
  measure_record --head "$PUSHED" --verdict "$verdict"
  assert_exit "a $verdict measure verdict is recorded for the head" 0 "$?"
  out=$(CONFIRM_VERDICT_DIR="$STATE/confirm" run_flow "$BEFORE" "$BEFORE")
  assert_contains "a $verdict measure verdict for the head: the guarded flip passes" "$out" "FLIP_EXIT=0"
  assert_eq "a $verdict measure verdict for the head: the PR is flipped once" "pr ready 5 -R acme/tool" "$(cat "$STATE/flipped" 2>/dev/null)"
done

new_state "$PUSHED"
measure_record --head "$PUSHED" --verdict 'CANNOT QUANTIFY' --claim 'startup is twice as fast'
assert_exit "a CANNOT QUANTIFY measure verdict with its claim is recorded for the head" 0 "$?"
out=$(run_report)
assert_exit "the report's verdict lines exit 0 with a CANNOT QUANTIFY verdict" 0 "$?"
assert_eq "the report says cannot quantify for the head and names the claim" "confirm: no verdict recorded for head $PUSHED
measure: CANNOT QUANTIFY for head $PUSHED: no baseline was captured before the change
  CLAIM: startup is twice as fast" "$out"

new_state "$PUSHED"
confirm_record --head "$PUSHED" --verdict CONFIRMED
measure_record --head "$PUSHED" --verdict DEGRADED
assert_eq "the report names both verdicts for the head" "confirm: CONFIRMED for head $PUSHED
measure: DEGRADED for head $PUSHED" "$(run_report)"

new_state "$PUSHED"
measure_record --head "$BEFORE" --verdict CONFIRMED
out=$(run_report)
assert_eq "a measure verdict for an earlier head only adds no line for this head" \
  "confirm: no verdict recorded for head $PUSHED" "$out"
assert_not_contains "no measure verdict for the head: the report has no measure line" "$out" "measure"

new_state "$PUSHED"
out=$(run_flow "$PUSHED" "$PUSHED")
assert_contains "nothing pushed: the wait is skipped" "$out" "WAITED=skipped HEAD_SHA=$PUSHED"
assert_contains "nothing pushed: the guarded flip passes on the head" "$out" "FLIP_EXIT=0"

PEER=$(git -C "$REPO" -c user.name=t -c user.email=t@t commit-tree -p "$PUSHED" -m peer "$(git -C "$REPO" rev-parse "HEAD^{tree}")")
new_state "$PUSHED"
out=$(run_flow "$PEER" "$BEFORE" "$PEER")
assert_contains "the forge's head is a peer commit: the guard refuses" "$out" "FLIP_EXIT=1"
[[ -e "$STATE/flipped" ]] && flipped=yes || flipped=no
assert_eq "the forge's head is a peer commit: the PR is not flipped" "no" "$flipped"
[[ -e "$STATE/confirm-polls" ]] && polled=yes || polled=no
assert_eq "the forge's head is a peer commit: the refused flip polls for no ready run" "no" "$polled"

git -C "$REPO" worktree add -q -b other "$TEST_TMPDIR/other" "$BEFORE"
new_state "$PUSHED"
out=$(FLOW_CWD="$TEST_TMPDIR/other" run_flow "$BEFORE" "$BEFORE")
assert_contains "from another checkout: HEAD_SHA is the PR worktree's HEAD" "$out" "HEAD_SHA=$PUSHED"
assert_contains "from another checkout: the guarded flip passes on the PR's head" "$out" "FLIP_EXIT=0"

mkdir -p "$TEST_TMPDIR/outside"
new_state "$PUSHED"
out=$(FLOW_CWD="$TEST_TMPDIR/outside" FLOW_CHECKOUT="$REPO" run_flow "$BEFORE" "$BEFORE")
assert_contains "from outside every checkout: HEAD_SHA is the PR worktree's HEAD" "$out" "HEAD_SHA=$PUSHED"
assert_contains "from outside every checkout: the guarded flip passes on the PR's head" "$out" "FLIP_EXIT=0"

new_state "$PUSHED"
out=$(FLOW_GH_REPO='' FLOW_CWD="$TEST_TMPDIR/outside" FLOW_CHECKOUT="$REPO" run_flow "$BEFORE" "$BEFORE")
[[ -e "$STATE/flipped" ]] && flipped=yes || flipped=no
assert_eq "from outside every checkout without GH_REPO: the PR is not flipped" "no" "$flipped"

new_state "$PUSHED"
out=$(FLOW_CWD="$TEST_TMPDIR/other" STUB_BRANCH=gone run_flow "$BEFORE" "$BEFORE")
[[ -e "$STATE/flipped" ]] && flipped=yes || flipped=no
assert_eq "the PR's head branch is checked out nowhere: the PR is not flipped" "no" "$flipped"
assert_contains "the PR's head branch is checked out nowhere: the refusal names the branch" "$out" "'gone'"

new_state "$PUSHED"
out=$(FLOW_CWD="$TEST_TMPDIR/other" STUB_OID="$PEER" run_flow "$BEFORE" "$BEFORE")
[[ -e "$STATE/flipped" ]] && flipped=yes || flipped=no
assert_eq "the worktree on the head branch lacks the PR's head commit: the PR is not flipped" "no" "$flipped"
assert_contains "the worktree on the head branch lacks the PR's head commit: the refusal names it" "$out" "$PEER"

new_state ""
bash "$SKILL_DIR/scripts/confirm-verdict.sh" record --head "$PUSHED" --verdict CONFIRMED --dir "$REPO"
bash "$SKILL_DIR/scripts/confirm-verdict.sh" record --of measure --head "$PUSHED" --verdict MIXED --dir "$REPO"
out=$(cd "$TEST_TMPDIR/outside" && PATH="$STUB_DIR:$PATH" GH_REPO=acme/tool STUB_STATE="$STATE" STUB_BRANCH="$STUB_BRANCH" \
  STUB_OID="$PUSHED" FLOW_CHECKOUT="$REPO" PR_NUMBER=5 timeout 30 bash "$REPORT" 2>&1)
assert_eq "from outside every checkout: the report names both verdicts for the head" "confirm: CONFIRMED for head $PUSHED
measure: MIXED for head $PUSHED" "$out"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
