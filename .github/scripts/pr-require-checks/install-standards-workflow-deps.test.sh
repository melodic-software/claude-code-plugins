#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-standards-workflow-deps.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-standards-workflow-deps.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
cat >"$TMP/bin/npm" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/npm.log"
if [[ "\${FAIL_ON:-}" != "" && "\$*" == *"\${FAIL_ON}"* ]]; then
  exit 1
fi
EOF
chmod +x "$TMP/bin/npm"

: >"$TMP/npm.log"
PATH="$TMP/bin:$PATH" STANDARDS_DIR="/std" bash "$SCRIPT"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF -- 'ci --prefix /std --ignore-scripts' "$TMP/npm.log" &&
  grep -qxF -- 'ci --prefix /std/components/runner-policy' "$TMP/npm.log" &&
  grep -qxF -- 'ci --prefix /std/components/concurrency-policy' "$TMP/npm.log"; then
  ok "installs standards root, runner-policy, and concurrency-policy packages"
else
  bad "installs standards root, runner-policy, and concurrency-policy packages" "rc=$rc"
fi

PATH="$TMP/bin:$PATH" bash -c 'unset STANDARDS_DIR; bash "$1"' _ "$SCRIPT" >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails when STANDARDS_DIR is unset"
else
  bad "fails when STANDARDS_DIR is unset" "rc=$rc"
fi

PATH="$TMP/bin:$PATH" STANDARDS_DIR="/std" FAIL_ON="concurrency-policy" bash "$SCRIPT" >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "propagates component npm ci failure"
else
  bad "propagates component npm ci failure" "rc=$rc"
fi

test_harness::report
