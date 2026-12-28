#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-node-package-step.sh .github/actions/pr-require-checks/test-node/action.yml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-node-package-step.sh"
ACTION="$ROOT/.github/actions/pr-require-checks/test-node/action.yml"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/miro/server"
cat >"$TMP/cmd.sh" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "\$PWD" "\$*" >>"$TMP/ran.txt"
exit "\${CMD_RC:-0}"
EOF
chmod +x "$TMP/cmd.sh"
cp "$TMP/cmd.sh" "$TMP/npm"

check_root_install() {
  local packages="$1" expected="$2" rc calls
  local prefix="run: bash ${SCRIPT#"$ROOT"/} "
  : >"$TMP/ran.txt"
  (
    cd "$TMP/repo" || exit 1
    export PACKAGES="$packages" PATH="$TMP:$PATH"
    while read -r line; do
      [[ "$line" == "$prefix"*" npm ci "* ]] || continue
      read -r -a args <<<"${line#"$prefix"}"
      bash "$SCRIPT" "${args[@]}" || exit $?
    done <"$ACTION"
  )
  rc=$?
  calls="$(wc -l <"$TMP/ran.txt")"
  if ((rc != 0 || calls != expected)); then
    bad "Test Node root install for PACKAGES='$packages'" "expected $expected npm ci --ignore-scripts, got $calls calls (rc=$rc)"
  elif ((calls)) && [[ "$(<"$TMP/ran.txt")" != "$TMP/repo:ci --ignore-scripts" ]]; then
    bad "Test Node root install for PACKAGES='$packages'" "unexpected invocation: $(<"$TMP/ran.txt")"
  else
    ok "Test Node root install count is $expected for PACKAGES='$packages'"
  fi
}

check_root_install ".github/scripts/pr-merge" 1
check_root_install ".github/capabilities" 1
check_root_install ".github/scripts/pr-merge .github/capabilities" 1
check_root_install ".github/scripts/pr-merge-extra .github/scripts/lib" 0

test_harness::expect_run 2 "--any requires a package" -- bash "$SCRIPT" --any -- true
test_harness::expect_run 2 "--any requires a separator" -- bash "$SCRIPT" --any pkg true
test_harness::expect_run 2 "--any requires a command" -- bash "$SCRIPT" --any pkg --

rm -f "$TMP/ran.txt"
(
  cd "$TMP/repo" || exit 1
  PACKAGES="plugins/other/pkg" bash "$SCRIPT" plugins/miro/server "$TMP/cmd.sh" arg1
)
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/ran.txt" ]]; then
  ok "skips silently when package is absent from PACKAGES"
else
  bad "skips silently when package is absent from PACKAGES" "rc=$rc"
fi

rm -f "$TMP/ran.txt"
(
  cd "$TMP/repo" || exit 1
  PACKAGES="plugins/other plugins/miro/server" bash "$SCRIPT" --dir plugins/miro/server plugins/miro/server "$TMP/cmd.sh" test
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/ran.txt")" == "$TMP/repo/plugins/miro/server:test" ]]; then
  ok "changes to --dir and executes command when package is selected"
else
  bad "changes to --dir and executes command when package is selected" "rc=$rc ran=$(cat "$TMP/ran.txt" 2>/dev/null)"
fi

(
  cd "$TMP/repo" || exit 1
  PACKAGES="plugins/miro/server" CMD_RC=4 bash "$SCRIPT" plugins/miro/server "$TMP/cmd.sh" run >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 4 ]]; then
  ok "propagates command failure"
else
  bad "propagates command failure" "rc=$rc"
fi

bash "$SCRIPT" plugins/miro/server >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "exits 2 when command is omitted"
else
  bad "exits 2 when command is omitted" "rc=$rc"
fi

test_harness::report
