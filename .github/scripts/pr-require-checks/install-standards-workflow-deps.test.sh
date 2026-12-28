#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-standards-workflow-deps.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-standards-workflow-deps.sh"

# shellcheck source=scripts/lib/test-harness.sh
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
  [[ "$(wc -l <"$TMP/npm.log")" -eq 1 ]]; then
  ok "installs standards root package with --ignore-scripts"
else
  bad "installs standards root package with --ignore-scripts" "rc=$rc log=$(cat "$TMP/npm.log")"
fi

PATH="$TMP/bin:$PATH" bash -c 'unset STANDARDS_DIR; bash "$1"' _ "$SCRIPT" >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 0 ]]; then
  bad "fails when STANDARDS_DIR is unset" "rc=$rc"
else
  ok "fails when STANDARDS_DIR is unset"
fi

PATH="$TMP/bin:$PATH" STANDARDS_DIR="/std" FAIL_ON="--ignore-scripts" bash "$SCRIPT" >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 0 ]]; then
  bad "propagates npm ci failure" "rc=$rc"
else
  ok "propagates npm ci failure"
fi

test_harness::report
