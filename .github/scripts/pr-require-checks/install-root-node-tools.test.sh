#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-root-node-tools.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-root-node-tools.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
cat >"$TMP/bin/npm" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/npm.log"
exit "\${FAIL_NPM:-0}"
EOF
chmod +x "$TMP/bin/npm"

: >"$TMP/npm.log"
: >"$TMP/path"
PATH="$TMP/bin:$PATH" GITHUB_WORKSPACE="/ws" GITHUB_PATH="$TMP/path" bash "$SCRIPT" --add-path
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF -- 'ci --ignore-scripts' "$TMP/npm.log" &&
  grep -qxF -- '/ws/node_modules/.bin' "$TMP/path"; then
  ok "--add-path runs npm ci --ignore-scripts and appends workspace .bin to GITHUB_PATH"
else
  bad "--add-path runs npm ci --ignore-scripts and appends workspace .bin to GITHUB_PATH" "rc=$rc"
fi

: >"$TMP/npm.log"
: >"$TMP/path"
PATH="$TMP/bin:$PATH" GITHUB_WORKSPACE="/ws" GITHUB_PATH="$TMP/path" bash "$SCRIPT" --loglevel-http
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF -- 'ci --loglevel http' "$TMP/npm.log" &&
  grep -qxF -- 'install --no-save @anthropic-ai/claude-code@latest' "$TMP/npm.log" &&
  grep -qxF -- '/ws/node_modules/.bin' "$TMP/path"; then
  ok "--loglevel-http runs npm ci --loglevel http, installs the latest Claude Code and appends workspace .bin to GITHUB_PATH"
else
  bad "--loglevel-http runs npm ci --loglevel http, installs the latest Claude Code and appends workspace .bin to GITHUB_PATH" "rc=$rc"
fi

: >"$TMP/npm.log"
PATH="$TMP/bin:$PATH" bash "$SCRIPT" --ci-deps
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF -- 'ci --ignore-scripts' "$TMP/npm.log" &&
  grep -qxF -- 'ci --prefix scripts/ci-deps --ignore-scripts' "$TMP/npm.log"; then
  ok "--ci-deps installs root and scripts/ci-deps with --ignore-scripts"
else
  bad "--ci-deps installs root and scripts/ci-deps with --ignore-scripts" "rc=$rc"
fi

PATH="$TMP/bin:$PATH" GITHUB_WORKSPACE="/ws" GITHUB_PATH="$TMP/path" FAIL_NPM=1 bash "$SCRIPT" --add-path >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "propagates npm failure"
else
  bad "propagates npm failure" "rc=$rc"
fi

PATH="$TMP/bin:$PATH" bash "$SCRIPT" --unknown >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown option exits 2"
else
  bad "unknown option exits 2" "rc=$rc"
fi

test_harness::report
