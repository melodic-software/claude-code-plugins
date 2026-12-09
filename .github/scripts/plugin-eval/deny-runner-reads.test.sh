#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/deny-runner-reads.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/deny-runner-reads.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

BIN_NONE="$TMP_ROOT/bin-none"
mkdir -p "$BIN_NONE"
cat >"$BIN_NONE/readlink" <<'SH'
#!/usr/bin/env bash
echo "/usr/bin/bash"
SH
chmod +x "$BIN_NONE/readlink"

gh_out="$TMP_ROOT/out"
: >"$gh_out"
out="$(PATH="$BIN_NONE:$PATH" RUNNER_WORKSPACE="$TMP_ROOT/work/repo" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::no Runner.Worker process above this step"* ]]; then
  ok "fails closed when no Runner.Worker ancestor process exists"
else
  fail "missing Runner.Worker: rc=$rc out='$out'"
fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN"
cat >"$BIN/readlink" <<'SH'
#!/usr/bin/env bash
echo "/opt/actions-runner/bin/Runner.Worker"
SH
cat >"$BIN/sudo" <<'SH'
#!/usr/bin/env bash
shift
while [ $# -gt 0 ]; do
  case "$1" in
    -D) shift ;;
    -m | -o | -g) shift 2 ;;
    *) break ;;
  esac
done
cp "$1" "$CAPTURED_POLICY"
SH
cat >"$BIN/jq" <<'SH'
#!/usr/bin/env bash
args=()
for a in "$@"; do
  if [ "$a" = "/etc/claude-code/managed-settings.json" ]; then
    args+=("$CAPTURED_POLICY")
  else
    args+=("$a")
  fi
done
exec "$REAL_JQ" "${args[@]}"
SH
chmod +x "$BIN/readlink" "$BIN/sudo" "$BIN/jq"

policy="$TMP_ROOT/managed-settings.json"
real_jq="$(command -v jq)"
: >"$gh_out"
out="$(PATH="$BIN:$PATH" REAL_JQ="$real_jq" CAPTURED_POLICY="$policy" \
  RUNNER_WORKSPACE="$TMP_ROOT/w/repo" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$gh_out")" == "runner-root=/opt/actions-runner" ]] &&
  jq -e '.permissions.deny | index("Read(//opt/actions-runner/**)")' "$policy" >/dev/null; then
  ok "writes deny policy with runner root and records runner-root output"
else
  fail "policy write failed: rc=$rc out='$out' gh_out='$(cat "$gh_out")'"
fi
if jq -e '.permissions.disableBypassPermissionsMode == "disable"' "$policy" >/dev/null; then
  ok "policy disables bypassPermissions mode"
else
  fail "policy lacks disableBypassPermissionsMode: $(cat "$policy")"
fi

test_harness::report
