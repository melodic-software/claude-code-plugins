#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

SCAN="$SCRIPT_DIR/scan.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
REPO="$TEST_TMPDIR/repo"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
FAILED=0

run_scan() {
  GIT_DIR="$REPO/.git" GIT_WORK_TREE="$REPO" \
    bash -c "cd '$REPO' && bash '$SCAN'"
}

rc=0
bash "$SCAN" --help >/dev/null 2>&1 || rc=$?
assert_exit "--help exits 0" 0 "$rc"

git_test_init "$REPO"
mkdir -p "$REPO/.pytest_cache"
echo x >"$REPO/.pytest_cache/x"
git -C "$REPO" add .pytest_cache/x
git -C "$REPO" commit -m "tracked cache" >/dev/null
mkdir -p "$REPO/node_modules/pkg"
echo junk >"$REPO/node_modules/pkg/j"

out="$(run_scan)"
assert_not_contains "protected node_modules not inventoried" "$out" "node_modules"

git -C "$REPO" rm -r --cached .pytest_cache >/dev/null 2>&1
mkdir -p "$REPO/.ruff_cache"
echo y >"$REPO/.ruff_cache/y"

out="$(run_scan)"
assert_contains "finds untracked cache" "$out" ".ruff_cache"
assert_contains "emits category" "$out" "Category:"
assert_contains "emits total" "$out" "Total reclaimable:"

mkdir -p "$REPO/node_modules/pkg/bin"
echo z >"$REPO/node_modules/pkg/bin/z"
mkdir -p "$REPO/src/bin"
echo z >"$REPO/src/bin/z"
out="$(run_scan)"
assert_contains "top-level build dir inventoried" "$out" "src/bin"
assert_not_contains "build dir under pruned node_modules skipped" "$out" "node_modules/pkg/bin"

OFF="$TEST_TMPDIR/offline"
git_test_init "$OFF" -b main
git -C "$OFF" config commit.gpgsign false
echo a >"$OFF/a"
git -C "$OFF" add a
git -C "$OFF" commit -qm init
git -C "$OFF" remote add origin git@unknown-host.invalid:owner/repo.git
REC="$TEST_TMPDIR/scan-record"
mkdir -p "$REC"
write_recorder() {
  cat >"$REC/$1" <<EOF
#!/bin/sh
printf '%s\n' "\$0 \$*" >> "$REC/$1.log"
${2:-}
exit 1
EOF
  chmod +x "$REC/$1"
}
write_recorder ssh
write_recorder askpass
write_recorder cred 'cat >/dev/null'
git config --file "$REC/gitconfig" core.sshCommand "$REC/ssh"
git config --file "$REC/gitconfig" credential.helper ""
git config --file "$REC/gitconfig" --add credential.helper "!$REC/cred"
rc=0
out="$(
  GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$REC/gitconfig" \
    GIT_SSH_COMMAND="$REC/ssh" \
    GIT_ASKPASS="$REC/askpass" \
    SSH_ASKPASS="$REC/askpass" \
    bash -c "cd '$OFF' && bash '$SCAN'"
)" || rc=$?
assert_exit "unreachable origin scan exits 0" 0 "$rc"
assert_contains "stale-refs line does not contact the remote" "$out" "Git stale refs dry-run: remote prune not measured"
assert_file_absent "scan starts no ssh" "$REC/ssh.log"
assert_file_absent "scan starts no askpass" "$REC/askpass.log"
assert_file_absent "scan starts no credential helper" "$REC/cred.log"

if [[ $FAILED -ne 0 ]]; then
  echo "FAILED: $FAILED test(s)"
  exit 1
fi
echo "OK: scan.sh tests passed"
