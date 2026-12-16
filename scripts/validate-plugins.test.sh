#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/validate-plugins.sh"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

expect_usage() {
  local label="$1" needle="$2" out rc=0
  shift 2
  out="$(bash "$SCRIPT" "$@" 2>&1)" || rc=$?
  if [[ "$rc" -eq 2 && "$out" == *"$needle"* ]]; then
    ok "$label"
  else
    fail "$label: expected exit 2 naming '$needle', got rc=$rc: $out"
  fi
}

expect_usage "an unknown flag is a usage error" "usage: validate-plugins.sh" --everything
expect_usage "--only without its list is a usage error" "usage: validate-plugins.sh" --only
expect_usage "--only with a stray second argument is a usage error" "usage: validate-plugins.sh" --only "guardrails" extra
expect_usage "a name that is not a plugin is refused" "'no-such-plugin' is not a plugin" --only "guardrails no-such-plugin"
expect_usage "a path in place of a name is refused" "is not a plugin" --only "../scripts"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT
printf '#!/usr/bin/env bash\necho "warning: plugins/x/.claude-plugin/plugin.json: probe" >&2\nexit 0\n' >"$TMP_ROOT/node"
chmod +x "$TMP_ROOT/node"
rc=0
out="$(PATH="$TMP_ROOT:$PATH" bash "$SCRIPT" --only "" 2>&1)" || rc=$?
if [[ "$rc" -eq 1 && "$out" == *"warning: plugins/x/.claude-plugin/plugin.json: probe"* &&
  "$out" == *"printed a warning"* && "$out" != *"=== validate"* ]]; then
  ok "a contract warning fails the run and is printed"
else
  fail "a contract warning should fail the run with the warning shown, got rc=$rc: $out"
fi

printf '#!/usr/bin/env bash\necho "node ran: $*"\nexit 1\n' >"$TMP_ROOT/node"
mkdir -p "$TMP_ROOT/checked"
rc=0
out="$(PATH="$TMP_ROOT:$PATH" CHECK_DATA_ROOT="$TMP_ROOT/checked" CHECK_SKIP_CONTRACTS="the branch changes the validator" bash "$SCRIPT" --only "" 2>&1)" || rc=$?
if [[ "$out" == *"SKIP contract-validator (the branch changes the validator)"* && "$out" != *"validate-plugin-contracts.mjs"* ]]; then
  ok "a foreign checked tree skips the contract step, naming why, when told to"
else
  fail "a foreign checked tree should skip the contract step with its reason, got rc=$rc: $out"
fi
rc=0
out="$(PATH="$TMP_ROOT:$PATH" CHECK_SKIP_CONTRACTS="the branch changes the validator" bash "$SCRIPT" --only "" 2>&1)" || rc=$?
if [[ "$rc" -eq 1 && "$out" == *"node ran: "*"/scripts/validate-plugin-contracts.mjs"* && "$out" != *"SKIP contract-validator"* ]]; then
  ok "the script's own tree runs the contract validator whatever CHECK_SKIP_CONTRACTS says"
else
  fail "the script's own tree should run the contract validator, got rc=$rc: $out"
fi

probe="$TMP_ROOT/probe"
mkdir -p "$probe/scripts/lib" "$TMP_ROOT/checked/plugins/"{one,two}
cp "$SCRIPT" "$probe/scripts/"
: >"$probe/scripts/lib/python-probe.sh"
: >"$probe/scripts/check-publisher-token-alignment.sh"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP_ROOT/node"
cat >"$TMP_ROOT/claude" <<'STUB'
#!/usr/bin/env bash
echo start >>"$LOG"
sleep 0.1
echo done >>"$LOG"
echo '{}'
STUB
chmod +x "$TMP_ROOT/claude"
rc=0
out="$(PATH="$TMP_ROOT:$PATH" CHECK_DATA_ROOT="$TMP_ROOT/checked" CHECK_AFFECTED_JOBS=1 LOG="$TMP_ROOT/calls" \
  bash "$probe/scripts/validate-plugins.sh" --only "one two" 2>&1)" || rc=$?
serial=$'start\ndone\nstart\ndone\nstart\ndone'
if [[ $rc == 0 && "$(cat "$TMP_ROOT/calls")" == "$serial" ]]; then
  ok "one job serializes two manifests and the catalog"
else
  fail "one job must validate all three in sequence, got rc=$rc: $out"
fi

mkdir -p "$probe/plugins/"{one,two} "$probe/plugins/harness-ops/skills/audit-native-overlap/scripts"
echo 'MIN_PYTHON = (3, 8)' >"$probe/plugins/harness-ops/skills/audit-native-overlap/scripts/overlap.py"
cat >"$probe/scripts/lib/python-probe.sh" <<'STUB'
python_probe::find_to() { printf -v "$1" "%s" true; }
STUB
cat >"$probe/scripts/test-plugin-mods.sh" <<'STUB'
echo "mods: $MOD_TEST_JOBS" >>"$LOG"
echo "module failure"
exit 1
STUB
printf '#!/usr/bin/env bash\necho 8\n' >"$TMP_ROOT/nproc"
chmod +x "$TMP_ROOT/nproc"
for limit in 1 3; do
  : >"$TMP_ROOT/calls"
  rc=0
  out="$(PATH="$TMP_ROOT:$PATH" CHECK_DATA_ROOT="$probe" CHECK_AFFECTED_JOBS="$limit" MOD_TEST_JOBS=8 LOG="$TMP_ROOT/calls" \
    bash "$probe/scripts/validate-plugins.sh" --only "one two" 2>&1)" || rc=$?
  expected=2
  if ((limit == 1)); then
    expected=1
    [[ $(tail -n 1 "$TMP_ROOT/calls") == "mods: 1" ]] || fail "serial modules must follow the catalog"
  fi
  if [[ $rc == 1 && "$out" == *"catalog manifest)"*"module failure"* ]] &&
    grep -qx "mods: $expected" "$TMP_ROOT/calls" &&
    [[ $(grep -v '^mods: ' "$TMP_ROOT/calls") == "$serial" ]]; then
    ok "$limit jobs bound module tests and surface their failure after the catalog"
  else
    fail "module limit or failure reporting broke for $limit jobs: $out"
  fi
done

test_harness::report
