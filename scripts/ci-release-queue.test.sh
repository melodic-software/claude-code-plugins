#!/usr/bin/env bash
# test-scope: .github/workflows/release-publish-plugins.yml .github/scripts/release-publish-plugins/decide-rebuild.sh .github/capabilities/plugin-release/run-release-plugins.ts .github/capabilities/plugin-release/dist-release-pipeline.ts .github/capabilities/plugin-release/dist-git-adapter.ts .github/capabilities/plugin-release/dist-publisher.ts .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/plugin-release/release-planner.ts .github/capabilities/plugin-release/run-circuit-breaker.ts .github/capabilities/plugin-release/run-release-blocker.ts .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/scripts/lib/step-runtime.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/scripts/release-publish-plugins/ci-status.sh .github/scripts/release-publish-plugins/note-skipped-plugins.sh .github/scripts/release-publish-plugins/queue-ahead.sh .github/scripts/release-publish-plugins/queue-checked-head.sh .github/scripts/release-publish-plugins/release-breaker.bash .github/scripts/release-publish-plugins/open-or-update-pr.sh .github/scripts/pr-merge/fixtures/status-api.json scripts/release-plugins.sh scripts/lib/changelog-fragments.sh scripts/lib/fixture-tree.sh scripts/test-git-helpers.sh .github/package.json scripts/plugin-bundles/package.json .github/scripts/plugin-bundles.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/tree-digest.ts scripts/plugin-bundles/ports.ts .github/capabilities/package.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/release-publish-plugins.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"
# shellcheck source=lib/fixture-tree.sh
. "$ROOT/scripts/lib/fixture-tree.sh"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

QUEUE_SCRIPT="$ROOT/.github/scripts/release-publish-plugins/queue-checked-head.sh"
OPEN_SCRIPT="$ROOT/.github/scripts/release-publish-plugins/open-or-update-pr.sh"
NOTE_SKIPPED_SCRIPT="$ROOT/.github/scripts/release-publish-plugins/note-skipped-plugins.sh"
if grep -qF 'run: bash .github/scripts/release-publish-plugins/queue-checked-head.sh' "$WORKFLOW"; then
  ok "the workflow invokes queue-checked-head.sh"
else
  fail "the workflow does not invoke queue-checked-head.sh"
fi
if grep -qF 'run: bash .github/scripts/release-publish-plugins/open-or-update-pr.sh' "$WORKFLOW"; then
  ok "the workflow invokes open-or-update-pr.sh"
else
  fail "the workflow does not invoke open-or-update-pr.sh"
fi
if grep -qF 'run: bash .github/scripts/release-publish-plugins/note-skipped-plugins.sh' "$WORKFLOW"; then
  ok "the workflow invokes note-skipped-plugins.sh"
else
  fail "the workflow does not invoke note-skipped-plugins.sh"
fi
if grep -qF 'run: node .github/capabilities/plugin-release/run-release-blocker.ts' "$WORKFLOW"; then
  ok "the workflow invokes run-release-blocker.ts"
else
  fail "the workflow does not invoke run-release-blocker.ts"
fi

for line in "    - cron: '41 6,18 * * *'" \
  "  group: release-plugins" \
  "  cancel-in-progress: \${{ github.event_name != 'push' }}" \
  "      github.ref == 'refs/heads/main' && github.event_name != 'push'" \
  "      && (github.event_name == 'push'" \
  "        options: [build, merge]" \
  "      found: \${{ steps.decide.outputs.found }}" \
  "      needs-blocker-reconcile: \${{ steps.decide.outputs.tripped == 'true' || steps.decide.outputs.found == 'false' }}" \
  "      needs.build.outputs.needs-blocker-reconcile == 'true')" \
  "          RELEASE_PR_FOUND: \${{ needs.merge.outputs.found || needs.build.outputs.found }}"; do
  if grep -qxF -- "$line" "$WORKFLOW"; then ok "the workflow carries '${line#"${line%%[! ]*}"}'"; else fail "the workflow lost '$line'"; fi
done
if ! grep -qE '^  workflow_run:' "$WORKFLOW"; then
  ok "the workflow drops workflow_run so release PRs wait for the 2x/day train or Ship Now"
else
  fail "the workflow still triggers merge on workflow_run"
fi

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
*isInMergeQueue*)
  if [[ -n "${FAKE_NODE_JSON:-}" ]]; then
    json="$FAKE_NODE_JSON"
  else
    json='{"data":{"node":{"isInMergeQueue":false}}}'
  fi
  ;;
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
  local fake_statuses="$1"
  shift
  LAST_OUTPUT="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" GH_LOG="$TMP_ROOT/gh.log" GITHUB_REPOSITORY=o/r GH_TOKEN=t \
    PR_ID=PR_7 PR_NUMBER=7 HEAD_SHA="$SHA" FAKE_STATUSES="$fake_statuses" "$@" bash --noprofile --norc "$QUEUE_SCRIPT" 2>&1)"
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

run "" CIRCUIT_TRIPPED=true CIRCUIT_ACTION=trip-blocker
if [[ $LAST_STATUS -eq 0 && $ENQUEUED -eq 0 && "$LAST_OUTPUT" == *"circuit breaker blocked queuing"* ]]; then
  ok "queue-checked-head.sh refuses to enqueue when CIRCUIT_TRIPPED=true"
else
  fail "tripped env guard: status $LAST_STATUS, $ENQUEUED enqueues, output '$LAST_OUTPUT'"
fi

TRIPPED_NODE="$(jq -cn '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T01:00:00Z",beforeCommit:{oid:"392afb0b5572a99f08994676857b7c978dc0cc30"}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T02:00:00Z",beforeCommit:{oid:"4c46c12fcc0afde795976b7305b1f520a7ae2d23"}}
]}}}}')"
run "" FAKE_NODE_JSON="$TRIPPED_NODE"
if [[ $LAST_STATUS -eq 0 && $ENQUEUED -eq 0 && "$LAST_OUTPUT" == *"refused re-enqueue"* ]]; then
  ok "queue-checked-head.sh refuses to re-enqueue on synthesized merge-group beforeCommit.oid ejections"
else
  fail "tripped timeline guard: status $LAST_STATUS, $ENQUEUED enqueues, output '$LAST_OUTPUT'"
fi

FORCE_PUSHED_NODE="$(jq -cn '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T01:00:00Z",beforeCommit:{oid:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T02:00:00Z",beforeCommit:{oid:"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}},
  {__typename:"HeadRefForcePushedEvent",createdAt:"2026-12-17T02:30:00Z"},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T03:00:00Z",beforeCommit:{oid:"cccccccccccccccccccccccccccccccccccccccc"}}
]}}}}')"
run "" FAKE_NODE_JSON="$FORCE_PUSHED_NODE"
if [[ $LAST_STATUS -eq 0 && $ENQUEUED -eq 1 ]]; then
  ok "queue-checked-head.sh excludes removals before latest HeadRefForcePushedEvent"
else
  fail "post-force-push timeline guard: status $LAST_STATUS, $ENQUEUED enqueues, output '$LAST_OUTPUT'"
fi

RELEASE_SCRIPT="$ROOT/.github/capabilities/plugin-release/run-release-plugins.ts"
if grep -qF 'run: node .github/capabilities/plugin-release/run-release-plugins.ts' "$WORKFLOW"; then
  ok "the workflow invokes run-release-plugins.ts"
else
  fail "the workflow does not invoke run-release-plugins.ts"
fi

REL_TREE=""
fixture_tree::build REL_TREE --sut "$ROOT/scripts/release-plugins.sh" --git --plugins --label release-pr-body || exit 1
for name in alpha beta gamma; do
  mkdir -p "$REL_TREE/plugins/$name/.claude-plugin"
  printf '# Changelog\n\nIntro.\n\n## [1.0.0] - 2026-01-01\n\n### Added\n\n- Initial.\n' >"$REL_TREE/plugins/$name/CHANGELOG.md"
  printf '{\n  "name": "%s",\n  "version": "1.0.0"\n}\n' "$name" >"$REL_TREE/plugins/$name/.claude-plugin/plugin.json"
done
printf 'alpha\nbeta\ngamma\n' >"$REL_TREE/scripts/fragment-plugins.txt"
git_test_config "$REL_TREE" add -A
git_test_config "$REL_TREE" commit -qm base
mkdir -p "$REL_TREE/.changes/alpha" "$REL_TREE/.changes/beta" "$REL_TREE/.changes/gamma"
printf -- '---\nbump: patch\n---\n\n### Fixed\n\n- Alpha fix.\n' >"$REL_TREE/.changes/alpha/fix-a-11111111.md"
printf -- '---\nbump: none\n---\n\nDocs only.\n' >"$REL_TREE/.changes/beta/chore-b-22222222.md"
printf -- '---\nbump: bogus\n---\n\nInvalid bump.\n' >"$REL_TREE/.changes/gamma/bad-c-33333333.md"
git_test_config "$REL_TREE" add -A
git_test_config "$REL_TREE" commit -qm fragments

mkdir -p "$TMP_ROOT/runner-temp"
GH_OUT="$TMP_ROOT/github-output.txt"
: >"$GH_OUT"
REL_OUT="$(cd "$REL_TREE" && RUNNER_TEMP="$TMP_ROOT/runner-temp" GITHUB_OUTPUT="$GH_OUT" \
  node "$RELEASE_SCRIPT" 2>&1)"
REL_STATUS=$?
if [[ $REL_STATUS -eq 0 ]]; then
  ok "release step runs release-plugins.sh and captures report and skipped outputs"
else
  fail "release step failed: status=$REL_STATUS output='$REL_OUT'"
fi
RELEASED_COUNT="$(sed -n 's/^released=//p' "$GH_OUT")"
REPORT_FILE="$(sed -n 's/^report=//p' "$GH_OUT")"
SKIPPED_LIST="$(sed -n 's/^skipped=//p' "$GH_OUT")"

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

CAPTURED="$TMP_ROOT/pr-body.md"
BODY_OUT="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$TMP_ROOT/runner-temp" \
  GITHUB_REPOSITORY=o/r GH_TOKEN=t MAIN_SHA="$SHA" RELEASED="$RELEASED_COUNT" REPORT="$REPORT_FILE" \
  SKIPPED="$SKIPPED_LIST" CAPTURED_BODY="$CAPTURED" bash --noprofile --norc "$OPEN_SCRIPT" 2>&1)"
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
if grep -qF -- '| `alpha` | 1.0.0 | 1.0.1 | patch | `.changes/alpha/fix-a-11111111.md` |' "$CAPTURED" &&
  grep -qF -- 'Deleted with no release (`bump: none`) for `beta`: `.changes/beta/chore-b-22222222.md`' "$CAPTURED" &&
  grep -qF -- '**Not released:** `gamma`.' "$CAPTURED" &&
  ! grep -qE '^#[0-9]+' "$CAPTURED"; then
  ok "release PR body keeps plugin table, bump-none note, skipped warning, and zero col-0 bare issue refs"
else
  fail "release PR body content mismatch: $(cat "$CAPTURED")"
fi

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
if [ "$1" = pr ] && [ "$2" = list ]; then
  echo "42"
  exit 0
fi
if [ "$1" = pr ] && [ "$2" = view ]; then
  cat "$STORED_BODY"
  exit 0
fi
if [ "$1" = pr ] && [ "$2" = edit ]; then
  prev=
  for a in "$@"; do
    if [ "$prev" = --body-file ]; then
      cp "$a" "$STORED_BODY"
    fi
    prev=$a
  done
  printf 'edit\n' >>"$EDIT_LOG"
  exit 0
fi
exit 9
SH
chmod +x "$BIN/gh"

STORED="$TMP_ROOT/stored-body.md"
EDIT_LOG="$TMP_ROOT/edit.log"
printf 'Existing release body.\n' >"$STORED"
: >"$EDIT_LOG"
NOTE_OUT1="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$TMP_ROOT/runner-temp" \
  GITHUB_REPOSITORY=o/r GH_TOKEN=t SKIPPED="gamma delta" STORED_BODY="$STORED" EDIT_LOG="$EDIT_LOG" \
  bash --noprofile --norc "$NOTE_SKIPPED_SCRIPT" 2>&1)"
NOTE_STATUS1=$?
NOTE_OUT2="$(cd "$ROOT" && env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$TMP_ROOT/runner-temp" \
  GITHUB_REPOSITORY=o/r GH_TOKEN=t SKIPPED="gamma delta" STORED_BODY="$STORED" EDIT_LOG="$EDIT_LOG" \
  bash --noprofile --norc "$NOTE_SKIPPED_SCRIPT" 2>&1)"
NOTE_STATUS2=$?
EXPECTED_NOTE="**Not released, a fragment failed validation:** \`gamma\` \`delta\` (each stays on \`main\` until fixed)."
if [[ $NOTE_STATUS1 -eq 0 && $NOTE_STATUS2 -eq 0 && "$(wc -l <"$EDIT_LOG" | tr -d ' ')" -eq 1 ]] &&
  grep -qxF -- "$EXPECTED_NOTE" "$STORED"; then
  ok "note-skipped-plugins.sh appends the skipped warning once and stays idempotent"
else
  fail "note-skipped-plugins.sh failed: s1=$NOTE_STATUS1 s2=$NOTE_STATUS2 edits=$(wc -l <"$EDIT_LOG") out1='$NOTE_OUT1' out2='$NOTE_OUT2' body='$(cat "$STORED")'"
fi

DECIDE_SCRIPT="$ROOT/.github/scripts/release-publish-plugins/decide-rebuild.sh"
ACCUM_ORIGIN="$TMP_ROOT/accum-origin.git"
ACCUM_REPO="$TMP_ROOT/accum-repo"
ACCUM_BIN="$TMP_ROOT/accum-bin"
mkdir -p "$ACCUM_BIN"
cat >"$ACCUM_BIN/gh" <<'SH'
#!/usr/bin/env bash
jq_expr=. prev=
for a in "$@"; do
  [ "$prev" = --jq ] && jq_expr=$a
  prev=$a
done
case "$1 $2" in
'pr list') json="$FAKE_PRS" ;;
'api graphql') json='{"data":{"node":{"isInMergeQueue":false,"timelineItems":{"nodes":[]}}}}' ;;
api\ repos/*/commits/*/check-runs*)
  json='{"check_runs":[{"started_at":"2026-10-18T01:00:00Z","status":"completed","conclusion":"success","app":{"id":15368},"name":"ci-status"}]}' ;;
api\ repos/*/commits/*/statuses*) json='[]' ;;
*) exit 9 ;;
esac
jq -r "$jq_expr" <<<"$json"
SH
chmod +x "$ACCUM_BIN/gh"

run_accum_case() {
  local event_name="$1" built_date="$2"
  rm -rf "$ACCUM_ORIGIN" "$ACCUM_REPO"
  git init -q --bare -b main "$ACCUM_ORIGIN"
  git clone -q "$ACCUM_ORIGIN" "$ACCUM_REPO" 2>/dev/null
  git_test_config "$ACCUM_REPO" checkout -q -b main
  mkdir -p "$ACCUM_REPO/scripts" "$ACCUM_REPO/.changes/alpha"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$ACCUM_REPO/scripts/check-changelog-fragments.sh"
  chmod +x "$ACCUM_REPO/scripts/check-changelog-fragments.sh"
  printf -- '---\nbump: patch\n---\n\n### Fixed\n\n- Alpha.\n' >"$ACCUM_REPO/.changes/alpha/a.md"
  git_test_config "$ACCUM_REPO" add -A
  git_test_config "$ACCUM_REPO" commit -qm base
  git_test_config "$ACCUM_REPO" checkout -q -b release
  rm "$ACCUM_REPO/.changes/alpha/a.md"
  git_test_config "$ACCUM_REPO" add -A
  GIT_COMMITTER_DATE="$built_date" git_test_config "$ACCUM_REPO" commit -qm release
  local head_sha main_sha ghout
  head_sha="$(git -C "$ACCUM_REPO" rev-parse HEAD)"
  git_test_config "$ACCUM_REPO" checkout -q main
  mkdir -p "$ACCUM_REPO/.changes/beta"
  printf -- '---\nbump: patch\n---\n\n### Fixed\n\n- Beta.\n' >"$ACCUM_REPO/.changes/beta/b.md"
  git_test_config "$ACCUM_REPO" add -A
  git_test_config "$ACCUM_REPO" commit -qm 'add beta fragment'
  git_test_config "$ACCUM_REPO" push -q origin main release:release/plugins
  main_sha="$(git -C "$ACCUM_REPO" rev-parse main)"
  ghout="$TMP_ROOT/accum-out"
  : >"$ghout"
  local fake_prs
  fake_prs="$(printf '[{"id":"PR_7","number":7,"headRefOid":"%s","mergeable":"MERGEABLE","isCrossRepository":false,"labels":[]}]' "$head_sha")"
  (cd "$ACCUM_REPO" && PATH="$ACCUM_BIN:$PATH" GH_TOKEN=t GITHUB_REPOSITORY=o/r \
    GITHUB_OUTPUT="$ghout" GITHUB_EVENT_NAME="$event_name" FAKE_PRS="$fake_prs" \
    bash "$DECIDE_SCRIPT" "$main_sha" >/dev/null 2>&1)
  ACCUM_RC=$?
  ACCUM_OUT="$(cat "$ghout")"
}

run_accum_case push "2026-10-18T00:00:00Z"
if [[ $ACCUM_RC -eq 0 ]] && grep -qxF 'rebuild=true' <<<"$ACCUM_OUT"; then
  ok "decide-rebuild.sh rebuilds open green release PR on push when main adds new fragments past settle window"
else
  fail "push accumulation past settle window failed: rc=$ACCUM_RC out='$ACCUM_OUT'"
fi

NOW_ISO="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
run_accum_case push "$NOW_ISO"
if [[ $ACCUM_RC -eq 0 ]] && grep -qxF 'rebuild=false' <<<"$ACCUM_OUT" && grep -qxF 'deferred=true' <<<"$ACCUM_OUT"; then
  ok "decide-rebuild.sh defers accumulating new fragments inside the settle window"
else
  fail "push accumulation inside settle window failed: rc=$ACCUM_RC out='$ACCUM_OUT'"
fi

run_accum_case schedule "2026-10-18T00:00:00Z"
if [[ $ACCUM_RC -eq 0 ]] && grep -qxF 'rebuild=false' <<<"$ACCUM_OUT"; then
  ok "decide-rebuild.sh leaves open green release PR ready to queue on scheduled train even when main adds new fragments"
else
  fail "scheduled train with new fragments failed: rc=$ACCUM_RC out='$ACCUM_OUT'"
fi

test_harness::report
