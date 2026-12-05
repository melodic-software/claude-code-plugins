#!/usr/bin/env bash
# test-scope: .github/workflows/release-publish-plugins.yml .github/scripts/release-publish-plugins/ci-status.sh .github/scripts/release-publish-plugins/queue-ahead.sh .github/scripts/pr-verify/fixtures/status-api.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/release-publish-plugins.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

NAME='Queue the checked head'
ci_step::read "$WORKFLOW" "$NAME" "$TMP_ROOT/body.sh" >/dev/null || ci_step::abort "$WORKFLOW" "$NAME"

for line in '    workflows: [PR Require Checks]' '    branches: [release/plugins]' \
  "      && github.event.workflow_run.head_branch == 'release/plugins')" \
  "    && !(github.event.workflow_run.head_repository.full_name == github.repository" \
  "    && github.event.workflow_run.head_branch == 'release/plugins')" \
  "  cancel-in-progress: \${{ github.event_name != 'push' && github.event_name != 'workflow_run' }}"; do
  if grep -qxF -- "$line" "$WORKFLOW"; then ok "the workflow carries '${line#"${line%%[! ]*}"}'"; else fail "the workflow lost '$line'"; fi
done

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN"
cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
jq_expr=. prev=
for a in "$@"; do
  [ "$prev" = --jq ] && jq_expr=$a
  prev=$a
done
case "$*" in
*isInMergeQueue*) json='{"data":{"node":{"isInMergeQueue":false}}}' ;;
*check-runs*) json='{"check_runs":[{"started_at":"2026-11-28T12:00:00Z","status":"completed","conclusion":"success"}]}' ;;
*/statuses\?*) json=$FAKE_STATUSES ;;
*'mergeQueue(branch'*) json='{"data":{"repository":{"mergeQueue":{"id":"Q","entries":{"totalCount":0,"nodes":[]}}}}}' ;;
*enqueuePullRequest*) json='{"data":{"enqueuePullRequest":{"mergeQueueEntry":{"position":1}}}}' ;;
*) exit 9 ;;
esac
jq -r "$jq_expr" <<<"$json"
SH
cat >"$BIN/git" <<'SH'
#!/usr/bin/env bash
if [ "$1" = rev-parse ]; then echo 1111111111111111111111111111111111111111; fi
SH
chmod +x "$BIN/gh" "$BIN/git"

SHA=0123456789abcdef0123456789abcdef01234567
run() {
  : >"$TMP_ROOT/gh.log"
  LAST_OUTPUT="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" GH_LOG="$TMP_ROOT/gh.log" GITHUB_REPOSITORY=o/r GH_TOKEN=t \
    PR_ID=PR_7 PR_NUMBER=7 HEAD_SHA="$SHA" FAKE_STATUSES="$1" bash --noprofile --norc -e "$TMP_ROOT/body.sh" 2>&1)"
  LAST_STATUS=$?
  ENQUEUED="$(grep -c enqueuePullRequest "$TMP_ROOT/gh.log")"
}
run ""
if [[ $LAST_STATUS -eq 0 && $ENQUEUED -eq 1 && "$(grep enqueuePullRequest "$TMP_ROOT/gh.log")" == *"-f head=$SHA"* &&
"$LAST_OUTPUT" == *"Queued release pull request #7 at $SHA."* ]]; then
  ok "clean release pull request queues the checked head without pr-verify"
else
  fail "release queue: status $LAST_STATUS, $ENQUEUED enqueues, output '$LAST_OUTPUT'"
fi

OPEN_NAME='Open or update the release pull request'
ci_step::read "$WORKFLOW" "$OPEN_NAME" "$TMP_ROOT/open-pr.sh" >/dev/null || ci_step::abort "$WORKFLOW" "$OPEN_NAME"

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
if [ "$1" = pr ] && [ "$2" = list ]; then
  exit 0
fi
prev=
for a in "$@"; do
  if [ "$prev" = --body-file ]; then
    cp "$a" "$CAPTURED_BODY"
  fi
  prev=$a
done
SH
chmod +x "$BIN/gh"

cat >"$TMP_ROOT/report.txt" <<'EOF'
source-control: 1.0.0 -> 1.0.1 (patch) from 1 fragment(s): .changes/source-control/fix-a.md
testing: no release; deleted 1 bump: none fragment(s): .changes/testing/chore-b.md
EOF
mkdir -p "$TMP_ROOT/runner-temp"
CAPTURED="$TMP_ROOT/pr-body.md"
BODY_OUT="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$TMP_ROOT/runner-temp" \
  GITHUB_REPOSITORY=o/r GH_TOKEN=t MAIN_SHA="$SHA" RELEASED=1 REPORT="$TMP_ROOT/report.txt" \
  SKIPPED="docs-hygiene" CAPTURED_BODY="$CAPTURED" bash --noprofile --norc -e "$TMP_ROOT/open-pr.sh" 2>&1)"
BODY_STATUS=$?
if [[ $BODY_STATUS -eq 0 && -s "$CAPTURED" ]]; then
  ok "release PR body step succeeds and writes body file"
else
  fail "release PR body step failed: status=$BODY_STATUS output='$BODY_OUT'"
fi

for heading in '## Summary' '## Fix' '## Verification' '## Related'; do
  if grep -qxF -- "$heading" "$CAPTURED"; then
    ok "release PR body contains '$heading'"
  else
    fail "release PR body missing '$heading'"
  fi
done
# shellcheck disable=SC2016  # literal Markdown backticks
if grep -qF -- '| `source-control` | 1.0.0 | 1.0.1 | patch | `.changes/source-control/fix-a.md` |' "$CAPTURED" &&
  grep -qF -- 'Deleted with no release (`bump: none`) for `testing`: `.changes/testing/chore-b.md`' "$CAPTURED" &&
  grep -qF -- '**Not released:** `docs-hygiene`.' "$CAPTURED" &&
  ! grep -qE '^#[0-9]+' "$CAPTURED"; then
  ok "release PR body keeps plugin table, bump-none note, skipped warning, and zero col-0 bare issue refs"
else
  fail "release PR body content mismatch: $(cat "$CAPTURED")"
fi

test_harness::report
