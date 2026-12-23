#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

PRUNE="$SCRIPT_DIR/git-prune.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
FAILED=0

rc=0
bash "$PRUNE" --help >/dev/null 2>&1 || rc=$?
assert_exit "--help exits 0" 0 "$rc"

git init "$TEST_TMPDIR/repo" >/dev/null 2>&1
out="$(GIT_DIR="$TEST_TMPDIR/repo/.git" GIT_WORK_TREE="$TEST_TMPDIR/repo" bash -c "cd '$TEST_TMPDIR/repo' && bash '$PRUNE'")"
assert_contains "dry-run lists worktree prune" "$out" "Planned: git worktree prune"
assert_contains "dry-run lists gc" "$out" "Planned: git gc --auto --quiet"

REAL_GIT="$(command -v git)"
SHIM_DIR="$TEST_TMPDIR/shim"
mkdir -p "$SHIM_DIR"
cat >"$SHIM_DIR/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1 \$2" == "worktree prune" || "\$1" == "gc" ]]; then exit 1; fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$SHIM_DIR/git"
rc=0
out="$(PATH="$SHIM_DIR:$PATH" bash -c "cd '$TEST_TMPDIR/repo' && bash '$PRUNE' --apply" 2>&1)" || rc=$?
assert_exit "failed local ops still exit 0" 0 "$rc"
assert_contains "failed worktree prune is labeled" "$out" "OpFailed: git worktree prune"
assert_contains "later ops still run after a failed op" "$out" "Running: git gc --auto --quiet"
assert_contains "failed gc is labeled" "$out" "OpFailed: git gc --auto --quiet"
rc=0
out="$(bash -c "cd '$TEST_TMPDIR/repo' && bash '$PRUNE' --apply" 2>&1)" || rc=$?
assert_exit "clean apply exits 0" 0 "$rc"
assert_not_contains "succeeding local ops print no OpFailed" "$out" "OpFailed:"

if [[ $FAILED -ne 0 ]]; then
  echo "FAILED: $FAILED test(s)"
  exit 1
fi
echo "OK: git-prune.sh tests passed"
