#!/usr/bin/env bash
# test-scope: .github/scripts/release/write-dependabot-fragments-pr.sh .github/workflows/release-generate-dependabot-changelog-fragments.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release/write-dependabot-fragments-pr.sh"
WORKFLOW="$ROOT/.github/workflows/release-generate-dependabot-changelog-fragments.yml"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

if grep -qF 'run: bash .github/scripts/release/write-dependabot-fragments-pr.sh' "$WORKFLOW"; then
  ok "workflow invokes write-dependabot-fragments-pr.sh"
else
  fail "workflow does not invoke write-dependabot-fragments-pr.sh"
fi

WORK="$TMP_ROOT/work"
BIN="$TMP_ROOT/bin"
RUNNER="$TMP_ROOT/runner"
mkdir -p "$WORK/.changes/alpha" "$BIN" "$RUNNER"
printf -- '---\nbump: patch\n---\n\n### Changed\n\n- Bump.\n' >"$WORK/.changes/alpha/dependabot-1-12345678.md"
printf '%s\n' '.changes/alpha/dependabot-1-12345678.md' >"$RUNNER/fragments.txt"

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
  *"pr list"*)
    echo "${FAKE_PR_NUMBER:-}"
    ;;
  *"pulls/"*"/files"*)
    printf '%s\n' '.changes/alpha/dependabot-1-12345678.md'
    ;;
  *"git/ref/heads/"*)
    exit 1
    ;;
  *"api graphql"*)
    cat >/dev/null
    printf '{"data":{"createCommitOnBranch":{"commit":{"oid":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}}}\n'
    ;;
  *"pr create"*)
    echo "https://github.com/o/r/pull/42"
    ;;
esac
SH
chmod +x "$BIN/gh"

log="$TMP_ROOT/gh.log"
: >"$log"
out="$(cd "$WORK" && PATH="$BIN:$PATH" GH_LOG="$log" GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'pr create' "$log" && grep -q 'pr merge 42 --repo o/r --auto --squash' "$log"; then
  ok "creates branch commit, opens PR, and enables auto-merge"
else
  fail "create path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
out="$(cd "$WORK" && PATH="$BIN:$PATH" GH_LOG="$log" FAKE_PR_NUMBER=42 GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"Pull request #42 already holds these fragments; leaving it alone."* ]] && ! grep -q 'api graphql' "$log"; then
  ok "exits cleanly when open PR already carries the exact fragment set"
else
  fail "idempotent path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

test_harness::report
