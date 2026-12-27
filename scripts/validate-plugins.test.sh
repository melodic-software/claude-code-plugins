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
write_stub() {
  cat >"$TMP_ROOT/$1"
  chmod +x "$TMP_ROOT/$1"
}
run_stubbed() {
  rc=0
  out="$(env PATH="$TMP_ROOT:$PATH" "$@" 2>&1)" || rc=$?
}

write_stub node <<'STUB'
#!/usr/bin/env bash
echo "warning: plugins/x/.claude-plugin/plugin.json: probe" >&2
STUB
run_stubbed bash "$SCRIPT" --only ""
if [[ "$rc" -eq 1 && "$out" == *"warning: plugins/x/.claude-plugin/plugin.json: probe"* &&
  "$out" == *"printed a warning"* && "$out" != *"=== validate"* ]]; then
  ok "a contract warning fails the run and is printed"
else
  fail "a contract warning should fail the run with the warning shown, got rc=$rc: $out"
fi

write_stub node <<'STUB'
#!/usr/bin/env bash
echo "node ran: $*"
exit 1
STUB
mkdir -p "$TMP_ROOT/checked"
run_stubbed CHECK_DATA_ROOT="$TMP_ROOT/checked" CHECK_SKIP_CONTRACTS="the branch changes the validator" bash "$SCRIPT" --only ""
if [[ "$out" == *"SKIP contract-validator (the branch changes the validator)"* && "$out" != *"validate-plugin-contracts.mjs"* ]]; then
  ok "a foreign checked tree skips the contract step, naming why, when told to"
else
  fail "a foreign checked tree should skip the contract step with its reason, got rc=$rc: $out"
fi
run_stubbed CHECK_SKIP_CONTRACTS="the branch changes the validator" bash "$SCRIPT" --only ""
if [[ "$rc" -eq 1 && "$out" == *"node ran: "*"/scripts/validate-plugin-contracts.mjs"* && "$out" != *"SKIP contract-validator"* ]]; then
  ok "the script's own tree runs the contract validator whatever CHECK_SKIP_CONTRACTS says"
else
  fail "the script's own tree should run the contract validator, got rc=$rc: $out"
fi

probe="$TMP_ROOT/probe"
mkdir -p "$probe/scripts/lib" "$TMP_ROOT/checked/plugins/"{one,two}
cp "$SCRIPT" "$probe/scripts/"
: >"$probe/scripts/check-publisher-token-alignment.sh"
write_stub node <<<'#!/usr/bin/env bash'
write_stub claude <<'STUB'
#!/usr/bin/env bash
echo start >>"$LOG"
sleep 0.1
echo done >>"$LOG"
echo '{}'
STUB
run_stubbed CHECK_DATA_ROOT="$TMP_ROOT/checked" CHECK_AFFECTED_JOBS=1 LOG="$TMP_ROOT/calls" \
  bash "$probe/scripts/validate-plugins.sh" --only "one two"
serial=$'start\ndone\nstart\ndone\nstart\ndone'
if [[ $rc == 0 && "$(cat "$TMP_ROOT/calls")" == "$serial" ]]; then
  ok "one job serializes two manifests and the catalog"
else
  fail "one job must validate all three in sequence, got rc=$rc: $out"
fi

mkdir -p "$probe/plugins/"{one,two}
cat >"$probe/scripts/test-plugin-mods.sh" <<'STUB'
echo "mods: $MOD_TEST_JOBS" >>"$LOG"
echo "module failure"
exit 1
STUB
write_stub nproc <<'STUB'
#!/usr/bin/env bash
echo 8
STUB
for limit in 1 3; do
  : >"$TMP_ROOT/calls"
  run_stubbed CHECK_DATA_ROOT="$probe" CHECK_AFFECTED_JOBS="$limit" MOD_TEST_JOBS=8 LOG="$TMP_ROOT/calls" \
    bash "$probe/scripts/validate-plugins.sh" --only "one two"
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

gated="$TMP_ROOT/gated"
mkdir -p "$gated/scripts/plugin-mod-gate" "$gated/plugins/"{plain,ui/hooks,guardrails/hooks}
cp "$SCRIPT" "$gated/scripts/"
cp "$ROOT/scripts/plugin-mod-gate/"{check-mod-capabilities,check-mod-declarations,mod-capabilities,mod-declarations,mod-policy}.mjs \
  "$gated/scripts/plugin-mod-gate/"
: >"$gated/scripts/check-publisher-token-alignment.sh"
echo 'exit 0' >"$gated/scripts/test-plugin-mods.sh"
cat >"$gated/scripts/plugin-mod-gate/mod-policy.json" <<'JSON'
{
  "restricted": [{ "capability": "network egress", "calls": ["http.*"], "hooks": ["http.*"] }],
  "guardPlugins": ["guardrails"],
  "settingsGuardEvents": ["PreToolUse"],
  "mods": {}
}
JSON
echo '{"modules":["./register.ts"]}' >"$gated/plugins/ui/hooks/hooks.json"
echo '{}' >"$gated/plugins/guardrails/hooks/hooks.json"
write_stub node <<STUB
#!/usr/bin/env bash
case "\$1" in
  */plugin-mod-gate/*) exec "$(command -v node)" "\$@" ;;
  */plugin-validate-report.mjs) [[ "\$(cat)" == '{'* ]] ;;
  *) ;;
esac
STUB
write_stub claude <<'STUB'
#!/usr/bin/env bash
echo "claude $*" >>"$LOG"
[[ "$REPORT" == text ]] && { echo "plain text"; exit 0; }
printf '{"manifest":{"file":"/r/.claude-plugin/plugin.json"},"contents":[{"file":"/r/hooks/hooks.json","modules":[{"module":"./register.ts","uses":{"calls":[%s],"events":[]},"hooks":[]}]}]}\n' "$REPORT"
STUB
run_gated() {
  : >"$TMP_ROOT/calls"
  run_stubbed LOG="$TMP_ROOT/calls" REPORT="$1" bash "$gated/scripts/validate-plugins.sh" --only "$2"
}

run_gated '"ui.toast"' plain
if [[ $rc == 0 ]] && grep -q 'plugins/ui/' "$TMP_ROOT/calls"; then
  ok "a mod is validated even when --only names another plugin"
else
  fail "--only must still validate every mod, got rc=$rc: $out"
fi
run_gated '"http.fetch"' ui
if [[ $rc == 1 && "$out" == *'add "http.fetch" to mods.ui.calls'* ]]; then
  ok "an unapproved mod capability fails the run and names the fix"
else
  fail "an unapproved capability must fail the run, got rc=$rc: $out"
fi
run_gated text ui
if [[ $rc == 1 && "$out" == *"ui: "*"returned no JSON report"* ]]; then
  ok "a mod plugin without a JSON report fails though text validation passes"
else
  fail "a mod plugin must not fall back to text, got rc=$rc: $out"
fi
echo '{}' >"$gated/plugins/ui/hooks/hooks.json"
run_gated text plain
if [[ $rc == 0 && "$out" == *"falling back to text"* ]]; then
  ok "a plugin without a mod still falls back to text"
else
  fail "a plugin without a mod should fall back to text, got rc=$rc: $out"
fi
echo '{"modules":["./register.ts"]}' >"$gated/plugins/guardrails/hooks/hooks.json"
run_gated '' plain
if [[ $rc == 1 && "$out" == *"guardrails: a guard plugin may not declare"* && ! -s "$TMP_ROOT/calls" ]]; then
  ok "a guard plugin that declares modules fails before the claude CLI is needed"
else
  fail "a guard plugin must fail without the CLI, got rc=$rc: $out"
fi

test_harness::report
