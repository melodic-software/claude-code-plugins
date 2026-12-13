#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-node-package-step.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-node-package-step.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/miro/server"
cat >"$TMP/cmd.sh" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "\$PWD" "\$*" >"$TMP/ran.txt"
exit "\${CMD_RC:-0}"
EOF
chmod +x "$TMP/cmd.sh"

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
