#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-trace-deps.sh .github/scripts/pr-require-checks/fixtures/plan-test-lanes.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-trace-deps.sh"
FIXTURE="$SELF_DIR/fixtures/plan-test-lanes.txt"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

bash_needs="$(sed -n 's/^bash_needs=//p' "$FIXTURE")"

mkdir -p "$TMP/repo/.github/scripts/pr-require-checks" "$TMP/with-strace" "$TMP/no-strace"
cat >"$TMP/repo/.github/scripts/pr-require-checks/setup-bash-toolchains.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$TMP/toolchains.txt"
EOF
cat >"$TMP/with-strace/strace" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat >"$TMP/no-strace/sudo" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$TMP/sudo.txt"
exit "\${FAIL_APT:-0}"
EOF
chmod +x "$TMP/repo/.github/scripts/pr-require-checks/setup-bash-toolchains.sh" "$TMP/with-strace/strace" "$TMP/no-strace/sudo"

jq_bin="$(command -v jq)"
bash_bin="$(command -v bash)"
ln -s "$jq_bin" "$TMP/with-strace/jq"
ln -s "$bash_bin" "$TMP/with-strace/bash"
ln -s "$jq_bin" "$TMP/no-strace/jq"
ln -s "$bash_bin" "$TMP/no-strace/bash"

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/with-strace" SHARD="1" LEG_PLAN="$bash_needs" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/toolchains.txt")" == "duckdb" ]]; then
  ok "forwards shard toolchains when strace is already installed"
else
  bad "forwards shard toolchains when strace is already installed" "rc=$rc tc=$(cat "$TMP/toolchains.txt" 2>/dev/null)"
fi

(
  cd "$TMP/repo" || exit 1
  rm -f "$TMP/sudo.txt" "$TMP/toolchains.txt"
  PATH="$TMP/no-strace" SHARD="0" LEG_PLAN="$bash_needs" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/sudo.txt")" == "apt-get install -y --no-install-recommends strace" && -e "$TMP/toolchains.txt" && -z "$(cat "$TMP/toolchains.txt")" ]]; then
  ok "installs strace via sudo apt-get when missing and runs setup-bash-toolchains"
else
  bad "installs strace via sudo apt-get when missing and runs setup-bash-toolchains" "rc=$rc"
fi

out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/no-strace" FAIL_APT=1 SHARD="0" LEG_PLAN="$bash_needs" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 && "$out" == *"::error::strace is missing and could not be installed"* ]]; then
  ok "fails closed when strace cannot be installed"
else
  bad "fails closed when strace cannot be installed" "rc=$rc out=$out"
fi

out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/with-strace" SHARD="0" LEG_PLAN='not-json' bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 && "$out" == *"::error::LEG_PLAN could not be parsed for shard 0"* ]]; then
  ok "fails closed when LEG_PLAN cannot be parsed for shard"
else
  bad "fails closed when LEG_PLAN cannot be parsed for shard" "rc=$rc out=$out"
fi

out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/with-strace" SHARD="99" LEG_PLAN="$bash_needs" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 && "$out" == *"::error::LEG_PLAN could not be parsed for shard 99"* ]]; then
  ok "fails closed when SHARD is missing from LEG_PLAN"
else
  bad "fails closed when SHARD is missing from LEG_PLAN" "rc=$rc out=$out"
fi

test_harness::report
