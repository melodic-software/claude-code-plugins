#!/usr/bin/env bash
# test-scope: scripts/plugin-mod-gate/*.mjs scripts/plugin-bundles/*.ts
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
cp "$ROOT/scripts/lib/plugin-bundle-manifests.sh" "$probe/scripts/lib/"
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
probe_reports="$ROOT/scripts/fixtures/plugin-mod-gate/probe-mods.json"
real_node="$(command -v node)"
install_validator() {
  mkdir -p "$1/scripts/plugin-mod-gate" "$1/scripts/plugin-bundles" "$1/scripts/lib"
  cp "$SCRIPT" "$ROOT/scripts/"{plugin-validate-report,plugin-validate-exempt}.mjs "$1/scripts/"
  cp "$ROOT/scripts/plugin-mod-gate/"*.mjs "$1/scripts/plugin-mod-gate/"
  cp "$ROOT/scripts/plugin-bundles/"{*.ts,package.json} "$1/scripts/plugin-bundles/"
  cp "$ROOT/scripts/lib/plugin-bundle-manifests.sh" "$1/scripts/lib/"
  : >"$1/scripts/check-publisher-token-alignment.sh"
  echo 'exit 0' >"$1/scripts/test-plugin-mods.sh"
  echo '{"exemptions":[]}' >"$1/scripts/plugin-validate-exemptions.json"
  cat >"$1/scripts/plugin-mod-gate/mod-policy.json" <<'JSON'
{
  "restricted": [
    { "capability": "network egress", "calls": ["http.*"], "hooks": ["http.*"], "hosts": ["*"] }
  ],
  "unrestricted": { "calls": ["audio.play"], "hooks": ["turn.complete"] },
  "guardPlugins": ["guardrails"],
  "settingsGuardEvents": ["PreToolUse"],
  "mods": {}
}
JSON
}
install_validator "$gated"
guard_hook='"hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"guard.sh"}]}]}'
write_plugins() {
  local plugin
  for plugin in plain ui guardrails; do
    mkdir -p "$1/plugins/$plugin/.claude-plugin" "$1/plugins/$plugin/hooks"
    echo "{\"name\":\"$plugin\"}" >"$1/plugins/$plugin/.claude-plugin/plugin.json"
  done
  echo '{"modules":["./register.ts"]}' >"$1/plugins/ui/hooks/hooks.json"
  echo "{$guard_hook}" >"$1/plugins/guardrails/hooks/hooks.json"
}
write_plugins "$gated"
write_stub node <<STUB
#!/usr/bin/env bash
case "\$1" in
  */plugin-bundles/cli.ts)
    "$real_node" "\$@" || exit
    out="" root=""
    while ((\$#)); do
      case "\$1" in
        --out-dir) out="\$2" ;;
        --root) root="\$2" ;;
        *) ;;
      esac
      shift
    done
    [[ -z "\${LOSE:-}" ]] || rm -r "\${root:?}/\${out:?}/plugins/\$LOSE"
    ;;
  */plugin-mod-gate/* | */plugin-bundles/* | */plugin-validate-*.mjs | -e) exec "$real_node" "\$@" ;;
  *) ;;
esac
STUB
write_stub claude <<STUB
#!/usr/bin/env bash
echo "claude \$*" >>"\$LOG"
[[ "\$*" == *--json* ]] || { echo "plain text"; exit 0; }
"$real_node" "$TMP_ROOT/report.mjs" "\${@: -1}"
STUB
cat >"$TMP_ROOT/report.mjs" <<STUB
import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";

const { reports } = JSON.parse(readFileSync("$probe_reports", "utf8"));
const hooks = process.argv[2] + "/hooks/hooks.json";
const isMod = existsSync(hooks) && readFileSync(hooks, "utf8").includes("modules");
const report = structuredClone(reports[isMod ? process.env.REPORT : "audio-own-file"]);
const dir = resolve(process.argv[2]);
report.target = report.manifest.file = join(dir, ".claude-plugin", "plugin.json");
report.contents[0].file = join(dir, "hooks", "hooks.json");
if (!isMod) {
  report.contents = [];
  report.provides.modules = [];
}
const edits = {
  asIs: () => {},
  text: () => {},
  noSuccess: () => delete report.success,
  failed: () => {
    report.success = false;
  },
  noStrict: () => delete report.strict,
  notStrict: () => {
    report.strict = false;
  },
  noTarget: () => delete report.target,
  otherTarget: () => {
    report.target = join(dir, "..", "plain", ".claude-plugin", "plugin.json");
  },
  brokenErrors: () => {
    report.contents[0].errors = "none";
  },
};
edits[process.env.EDIT]();
process.stdout.write(process.env.EDIT === "text" ? "plain text" : JSON.stringify(report));
process.exitCode = Number(process.env.VALIDATE_RC);
STUB
run_gated() {
  : >"$TMP_ROOT/calls"
  run_stubbed LOG="$TMP_ROOT/calls" REPORT="$1" EDIT="${3:-asIs}" VALIDATE_RC="${4:-0}" CHECK_DATA_ROOT="${5:-$gated}" \
    bash "$gated/scripts/validate-plugins.sh" --only "$2"
}
expect_gated() {
  local label="$1" want="$2" needle="$3"
  if [[ $rc == "$want" && "$out" == *"$needle"* ]]; then
    ok "$label"
  else
    fail "$label: expected exit $want naming '$needle', got rc=$rc: $out"
  fi
}

run_gated audio-own-file plain
if [[ $rc == 0 ]] && grep -q 'plugins/ui/' "$TMP_ROOT/calls"; then
  ok "a mod is validated even when --only names another plugin"
else
  fail "--only must still validate every mod, got rc=$rc: $out"
fi
run_gated http-fetch ui
expect_gated "an unapproved mod capability fails the run and names the fix" 1 'add "http.fetch" to mods.ui.calls'
run_gated audio-named-host ui
expect_gated "an unapproved host fails the run and names the fix" 1 'add "sounds.example.com" to mods.ui.hosts'
run_gated audio-own-file ui failed 1
expect_gated "a failed validate that lists nothing stays failed" 1 "did not succeed"
run_gated audio-own-file ui asIs 1
expect_gated "a failing validate exit under a clean report stays failed" 1 "lists no error or warning to exempt"
for edit in text noSuccess noStrict notStrict noTarget otherTarget brokenErrors; do
  run_gated audio-own-file ui "$edit"
  if [[ $rc == 1 && "$out" == *"text output cannot clear a mod"* ]] ||
    [[ $rc == 1 && "$out" == *"mod gate: ui: "* && "$out" != *"plain text"* ]]; then
    ok "a mod with a malformed report ($edit) fails without the text fallback"
  else
    fail "a mod must not fall back to text ($edit), got rc=$rc: $out"
  fi
  if grep -q 'validate --strict plugins/ui/' "$TMP_ROOT/calls"; then
    fail "the text validator ran for a mod ($edit)"
  fi
done

echo '{}' >"$gated/plugins/ui/hooks/hooks.json"
run_gated audio-own-file plain text
expect_gated "a plugin without a mod still falls back to text" 0 "falling back to text"

mkdir -p "$gated/scripts/plugin-bundles.d" "$gated/lib"
echo '{"modules":["./register.ts"]}' >"$gated/lib/hooks.json"
echo 'lib/hooks.json plugins/ui/hooks/hooks.json' >"$gated/scripts/plugin-bundles.d/hooks.txt"
rm "$gated/plugins/ui/hooks/hooks.json"
cp "$ROOT/scripts/"{ensure-assembled-plugins,assemble-plugins}.sh "$gated/scripts/"
run_gated http-fetch ""
expect_gated "a mod that only a bundle supplies is found and checked" 1 'add "http.fetch" to mods.ui.calls'

expect_same_tree() {
  local where="$1" root="$2"
  LOSE=ui run_gated audio-own-file ui asIs 0 "$root"
  expect_gated "$where: a plugin missing from the assembly fails" 1 "the assembled tree has no plugins/ui/"
  if grep -q ' plugins/ui/$' "$TMP_ROOT/calls"; then
    fail "$where: a plugin missing from the assembly was validated from its source"
  else
    ok "$where: a plugin missing from the assembly is not validated from its source"
  fi
  LOSE=ui/hooks run_gated audio-own-file ui asIs 0 "$root"
  expect_gated "$where: a bundled mod missing from the assembly fails" 1 "ui: declares a mod, but the tree validated"
  mv "$root/scripts/plugin-bundles.d/hooks.txt" "$root/scripts/shared-copies.txt"
  run_gated http-fetch plain asIs 0 "$root"
  expect_gated "$where: a mod only the legacy manifest supplies is checked" 1 'add "http.fetch" to mods.ui.calls'
  LOSE=ui run_gated audio-own-file ui asIs 0 "$root"
  expect_gated "$where: a legacy bundled plugin missing from the assembly fails" 1 "the assembled tree has no plugins/ui/"
  mv "$root/scripts/shared-copies.txt" "$root/scripts/plugin-bundles.d/hooks.txt"
}
expect_same_tree "own tree" "$gated"
export USE_ASSEMBLED_PLUGINS=0
run_gated http-fetch ""
expect_gated "USE_ASSEMBLED_PLUGINS=0 cannot send a bundled plugin back to its source" 1 'add "http.fetch" to mods.ui.calls'
unset USE_ASSEMBLED_PLUGINS
rm -rf "${gated:?}/.dist" "${gated:?}/scripts/plugin-bundles.d" "${gated:?}/lib"

echo "{\"modules\":[\"./register.ts\"],$guard_hook}" >"$gated/plugins/guardrails/hooks/hooks.json"
run_gated audio-own-file plain
if [[ $rc == 1 && "$out" == *"guardrails: a guard plugin may not declare"* && ! -s "$TMP_ROOT/calls" ]]; then
  ok "a guard plugin that declares modules fails before the claude CLI is needed"
else
  fail "a guard plugin must fail without the CLI, got rc=$rc: $out"
fi

tree="$TMP_ROOT/foreign"
write_plugins "$tree"
run_gated http-fetch plain asIs 0 "$tree"
expect_gated "a foreign tree's mods are checked though --only names another plugin" 1 'add "http.fetch" to mods.ui.calls'

mkdir -p "$tree/scripts/plugin-bundles.d" "$tree/lib"
rm "$tree/plugins/ui/hooks/hooks.json"
echo '{"modules":["./register.ts"]}' >"$tree/lib/hooks.json"
echo 'lib/hooks.json plugins/ui/hooks/hooks.json' >"$tree/scripts/plugin-bundles.d/hooks.txt"
# shellcheck disable=SC2016 # false-positive: the stub expands LOG when it runs
echo 'echo ran >>"$LOG"' >"$tree/scripts/assemble-plugins.sh"
run_gated audio-own-file plain asIs 0 "$tree"
if [[ $rc == 0 && "$out" == *"ui: mod gate passed"* ]] && grep -q '\.dist/validate-plugins\..*/plugins/ui/' "$TMP_ROOT/calls" &&
  ! grep -qx ran "$TMP_ROOT/calls" && [[ -z "$(ls "$tree/.dist")" ]]; then
  ok "a foreign tree's bundled mod is assembled by the trusted tools, checked and cleaned up"
else
  fail "a foreign bundled mod must be checked from a trusted assembly, got rc=$rc: $out"
fi
expect_same_tree "foreign tree" "$tree"
rm -rf "$tree/.dist"
mkdir "$TMP_ROOT/elsewhere"
ln -s "$TMP_ROOT/elsewhere" "$tree/.dist"
run_gated audio-own-file plain asIs 0 "$tree"
expect_gated "a foreign tree whose .dist is a link is refused" 1 "cannot assemble the bundled plugin files"
rm "$tree/.dist"
echo 'lib/missing.json plugins/ui/hooks/hooks.json' >"$tree/scripts/plugin-bundles.d/hooks.txt"
run_gated audio-own-file plain asIs 0 "$tree"
expect_gated "a foreign tree whose bundle cannot be read fails" 1 "mod gate: "

test_harness::report
