#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/probe-policy.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/probe-policy.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

gh_out="$TMP_ROOT/out"
: >"$gh_out"
out="$(LANE_API_KEY="" CLAUDE_CODE_OAUTH_TOKEN="" ANTHROPIC_API_KEY="" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::the leg's credential is empty"* ]]; then
  ok "fails closed when credential is empty"
else
  fail "empty credential: rc=$rc out='$out'"
fi

WORK="$TMP_ROOT/work"
BIN="$TMP_ROOT/bin"
mkdir -p "$WORK/.base/.github/scripts/plugin-eval" "$BIN"
printf 'Probe RUNNER_ROOT\n' >"$WORK/.base/.github/scripts/plugin-eval/policy-probe-prompt.txt"
printf 'console.log("handoff=false");\n' >"$WORK/.base/.github/scripts/plugin-eval/eval-handoff.mjs"
printf 'console.log("policy ok");\n' >"$WORK/.base/.github/scripts/plugin-eval/policy-probe.mjs"
cat >"$BIN/claude" <<'SH'
#!/usr/bin/env bash
if [ "${LEAK_CRED:-0}" = 1 ]; then
  echo "leaked $ANTHROPIC_API_KEY"
else
  echo '{"type":"result"}'
fi
SH
chmod +x "$BIN/claude"

: >"$gh_out"
out="$(cd "$WORK" && PATH="$BIN:$PATH" LANE_API_KEY=sk-test-secret CLAUDE_CODE_OAUTH_TOKEN="" \
  RUNNER_ROOT=/opt/runner EVAL_MODEL=sonnet GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"policy ok"* ]] && grep -qx 'handoff=false' "$gh_out"; then
  ok "passes when probe succeeds without leaking credential"
else
  fail "clean probe failed: rc=$rc out='$out' gh_out='$(cat "$gh_out")'"
fi

out="$(cd "$WORK" && PATH="$BIN:$PATH" LEAK_CRED=1 LANE_API_KEY=sk-test-secret CLAUDE_CODE_OAUTH_TOKEN="" \
  RUNNER_ROOT=/opt/runner EVAL_MODEL=sonnet GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::the probe's result holds the credential"* ]]; then
  ok "fails closed when probe output contains the credential"
else
  fail "credential leak check failed: rc=$rc out='$out'"
fi

test_harness::report
