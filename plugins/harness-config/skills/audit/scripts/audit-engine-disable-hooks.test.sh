#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit/scripts/audit-engine.sh plugins/harness-config/skills/audit/scripts/inventory-fields.jq plugins/harness-config/skills/audit/scripts/check-hook-coverage.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-engine.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi

TEST_TMPDIR="$(mktemp -d)" || exit 2
TEST_TMPDIR="$(cd "$TEST_TMPDIR" && pwd -P)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
while IFS= read -r v; do unset "$v"; done < <(compgen -e | grep -E '^SETTINGS_AUDIT_')
unset CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_ROOT
export SETTINGS_AUDIT_ENGINE_PROGRESS=0
export SETTINGS_AUDIT_ENGINE_TODAY=2026-10-30
mkdir -p "$TEST_TMPDIR/home/.claude"
export HOME="$TEST_TMPDIR/home"
export CLAUDE_CONFIG_DIR="$TEST_TMPDIR/home/.claude"
export CLAUDE_SETTINGS_FILE="$TEST_TMPDIR/inherited/settings.json"
while IFS= read -r v; do unset "$v"; done < <(compgen -e DOCS_CACHE_)
export DOCS_CACHE_DIR="$TEST_TMPDIR/cache" XDG_CONFIG_HOME="$TEST_TMPDIR/config"

PASS=0
FAIL=0
assert_eq() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $name — expected '$want', got '$got'" >&2
  fi
}

BASELINE="$TEST_TMPDIR/baseline.md"
cat >"$BASELINE" <<'EOF'
# Baseline permission patterns

## sensitive-file-deny (Read deny)

| Pattern | Purpose |
| --- | --- |
| `Read(./.env)` | Block reading .env |
| `Read(**/*.pem)` | Block PEM files |

## destructive-bash-deny (Bash deny)

| Pattern | Blocks |
| --- | --- |
| `Bash(git push --force *)` | Force push |
| `Bash(git reset --hard *)` | Hard reset |

## ask-rules (Bash ask)

| Pattern | Purpose |
| --- | --- |
| `Bash(git push *)` | Confirm pushes |
EOF

DOCS="$TEST_TMPDIR/docs"
mkdir -p "$DOCS/plugins/mods"
cat >"$DOCS/llms.txt" <<'EOF'
- [Hooks reference](https://code.claude.com/docs/en/hooks.md)
- [Environment variables](https://code.claude.com/docs/en/env-vars.md)
- [All settings](https://code.claude.com/docs/en/settings-reference.md)
- [Mods overview](https://code.claude.com/docs/en/plugins/mods/overview.md)
EOF
printf '%s\n' '# Mods overview' '' '## Mods built into Claude Code' '' \
  'The settings and flags that stop installed mods, such as `disableAllHooks`, `--bare`, and `--safe-mode`, don'"'"'t stop built-in mods.' \
  >"$DOCS/plugins/mods/overview.md"
printf '%s\n' '# Environment variables' '' '| Variable | Purpose |' '| :--- | :--- |' >"$DOCS/env-vars.md"
{
  printf '# All settings\n\n## Other settings\n\n'
  for k in enabledPlugins extraKnownMarketplaces disableAllHooks permissions permissions.allow permissions.ask permissions.deny hooks; do
    printf '### `%s`\n\nWhat %s does.\n\n* **Scope**: [`Any file`](#scopes)\n* **Type**: Boolean\n* **Default**: unset\n\n' "$k" "$k"
  done
} >"$DOCS/settings-reference.md"
printf '%s\n' '# Hooks reference' '' '| Event | When it fires |' '| :- | :- |' '| `PreToolUse` | Before |' >"$DOCS/hooks.md"

CLI="$TEST_TMPDIR/claude-stub"
printf '#!/usr/bin/env bash\necho "2.1.353 (Claude Code)"\n' >"$CLI"
OLD_CLI="$TEST_TMPDIR/claude-old-stub"
printf '#!/usr/bin/env bash\necho "2.1.352 (Claude Code)"\n' >"$OLD_CLI"
UNVERSIONED_CLI="$TEST_TMPDIR/claude-unversioned-stub"
printf '#!/usr/bin/env bash\necho "development build"\n' >"$UNVERSIONED_CLI"
chmod +x "$CLI" "$OLD_CLI" "$UNVERSIONED_CLI"

GUARD_SETTINGS='{"$schema":"https://json.schemastore.org/claude-code-settings.json","permissions":{"deny":["Read(./.env)","Read(**/*.pem)"],"ask":["Bash(git push *)"]},"enabledPlugins":{"guard@mkt":true},"extraKnownMarketplaces":{"mkt":{"source":{"source":"directory","path":"../mkt"}}}}'

make_guard_machine() {
  local m="$TEST_TMPDIR/$1"
  mkdir -p "$m/project/.claude" "$m/user" "$m/debug" "$m/mkt/.claude-plugin" "$m/mkt/plugins/guard/hooks"
  printf '%s\n' '{"plugins":{}}' >"$m/registry.json"
  printf '%s\n' '{"name":"mkt","plugins":[{"name":"guard","source":"./plugins/guard"}]}' >"$m/mkt/.claude-plugin/marketplace.json"
  printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"\"${CLAUDE_PLUGIN_ROOT}\"/hooks/git.sh"}]}]}}' \
    >"$m/mkt/plugins/guard/hooks/hooks.json"
  printf '%s\n' '{"schemaVersion":1,"coverage":[{"hook":"hooks/git.sh","event":"PreToolUse","matcher":"Bash","decision":"block","families":["destructive-bash-deny"],"patterns":["Bash(git push --force *)","Bash(git reset --hard *)"],"levers":[]}]}' \
    >"$m/mkt/plugins/guard/hooks/coverage.json"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$m/mkt/plugins/guard/hooks/git.sh"
  chmod +x "$m/mkt/plugins/guard/hooks/git.sh"
  printf '%s\n' "$GUARD_SETTINGS" >"$m/project/.claude/settings.json"
  echo "$m"
}

run_audit() {
  local m="$1"
  shift
  local cache
  cache="$(mktemp -d "$TEST_TMPDIR/cache.XXXXXX")" || exit 2
  SETTINGS_AUDIT_ENGINE_FIXTURE_DIR="$m/project" \
    SETTINGS_AUDIT_ENGINE_USER_DIR="$m/user" \
    SETTINGS_AUDIT_ENGINE_INSTALLED_JSON="$m/registry.json" \
    SETTINGS_AUDIT_ENGINE_BASELINE_FILE="$BASELINE" \
    SETTINGS_AUDIT_ENGINE_DEBUG_DIR="$m/debug" \
    SETTINGS_AUDIT_ENGINE_SKIP_DRIFT=1 \
    FETCH_DOCS_FIXTURE_DIR="$DOCS" \
    DOCS_CACHE_DIR="$cache" \
    SETTINGS_AUDIT_ENGINE_CLAUDE_BIN="${AUDIT_CLI:-$CLI}" \
    SETTINGS_AUDIT_MANAGED_PATH="$m/managed.json" \
    HOOK_COVERAGE_MANAGED_JSON="$m/managed.json" \
    CLAUDE_CODE_DEBUG_LOGS_DIR="" \
    bash "$SCRIPT" --json --docs-dir "$DOCS" "$@"
}

finding_sev() {
  jq -r --arg c "$1" '.findings[] | select(.identity.claim == $c) | .severity' <<<"$2" | head -n1
}

builtin_mod_status() {
  jq -r '.rows[] | select(.claim == "builtin-mods-survive-levers") | .status' <<<"$1" | head -n1
}

m="$(make_guard_machine proj-only)"
jq '.disableAllHooks = true' "$m/project/.claude/settings.json" >"$m/tmp.json" && mv "$m/tmp.json" "$m/project/.claude/settings.json"
rc=0
out="$(run_audit "$m" 2>&1)" || rc=$?
assert_eq "project=true alone fails coverage" "1" "$rc"
assert_eq "project=true alone keeps force-push error" "error" "$(finding_sev "missing-pattern:Bash(git push --force *)" "$out")"
assert_eq "project=true alone flags builtin-mods-survive-levers" "finding" "$(builtin_mod_status "$out")"

printf '%s\n' '{"disableAllHooks":false}' >"$m/user/settings.json"
rc=0
out="$(run_audit "$m" 2>&1)" || rc=$?
assert_eq "user=false overrides project=true exits 0" "0" "$rc"
assert_eq "user=false overrides project=true demotes force-push to info" "info" "$(finding_sev "missing-pattern:Bash(git push --force *)" "$out")"
assert_eq "user=false overrides project=true leaves builtin-mods ok" "ok" "$(builtin_mod_status "$out")"

for old in "$OLD_CLI" "$UNVERSIONED_CLI"; do
  rc=0
  out="$(AUDIT_CLI="$old" run_audit "$m" 2>&1)" || rc=$?
  assert_eq "${old##*/}: user=false does not override project=true" "1 error finding" \
    "$rc $(finding_sev "missing-pattern:Bash(git push --force *)" "$out") $(builtin_mod_status "$out")"
done

m="$(make_guard_machine user-over-proj)"
jq '.disableAllHooks = false' "$m/project/.claude/settings.json" >"$m/tmp.json" && mv "$m/tmp.json" "$m/project/.claude/settings.json"
printf '%s\n' '{"disableAllHooks":true}' >"$m/user/settings.json"
rc=0
out="$(run_audit "$m" 2>&1)" || rc=$?
assert_eq "user=true overrides project=false exits 1" "1" "$rc"
assert_eq "user=true overrides project=false keeps force-push error" "error" "$(finding_sev "missing-pattern:Bash(git push --force *)" "$out")"
assert_eq "user=true overrides project=false flags builtin-mods" "finding" "$(builtin_mod_status "$out")"

printf '%s\n' '{"disableAllHooks":false}' >"$m/project/.claude/settings.local.json"
rc=0
out="$(run_audit "$m" 2>&1)" || rc=$?
assert_eq "local=false overrides user=true exits 0" "0" "$rc"
assert_eq "local=false overrides user=true demotes force-push to info" "info" "$(finding_sev "missing-pattern:Bash(git push --force *)" "$out")"
assert_eq "local=false overrides user=true leaves builtin-mods ok" "ok" "$(builtin_mod_status "$out")"

rc=0
out="$(AUDIT_CLI="$OLD_CLI" run_audit "$m" 2>&1)" || rc=$?
assert_eq "claude-old-stub: local=false overrides user=true" "0 info ok" \
  "$rc $(finding_sev "missing-pattern:Bash(git push --force *)" "$out") $(builtin_mod_status "$out")"

printf '%s\n' '{"disableAllHooks":true}' >"$m/managed.json"
rc=0
out="$(run_audit "$m" 2>&1)" || rc=$?
assert_eq "managed=true overrides local=false exits 1" "1" "$rc"
assert_eq "managed=true overrides local=false keeps force-push error" "error" "$(finding_sev "missing-pattern:Bash(git push --force *)" "$out")"
assert_eq "managed=true overrides local=false flags builtin-mods" "finding" "$(builtin_mod_status "$out")"

jq_disable_all() {
  jq -r -j --argjson user_outranks_project true -f "$SCRIPT_DIR/inventory-fields.jq" <<<"$1" | tr '\0' '\n' | sed -n '2p'
}
assert_eq "unknown scope false does not override managed true" "1" \
  "$(jq_disable_all '{"levers":[{"scope":"managed","key":"disableAllHooks","value":true},{"scope":"unknown","key":"disableAllHooks","value":false}]}')"
assert_eq "unknown scope true fails closed over managed false" "1" \
  "$(jq_disable_all '{"levers":[{"scope":"managed","key":"disableAllHooks","value":false},{"scope":"unknown","key":"disableAllHooks","value":true}]}')"
assert_eq "same-scope tie fails closed regardless of array order" "1" \
  "$(jq_disable_all '{"levers":[{"scope":"user","key":"disableAllHooks","value":true},{"scope":"user","key":"disableAllHooks","value":false}]}')"

mkdir -p "$TEST_TMPDIR/no-jq-program"
cp "$SCRIPT" "$TEST_TMPDIR/no-jq-program/audit-engine.sh"
rc=0
err="$(CLAUDE_PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)" bash "$TEST_TMPDIR/no-jq-program/audit-engine.sh" --json 2>&1 >/dev/null)" || rc=$?
assert_eq "a missing inventory-fields.jq exits 2" "2" "$rc"
assert_eq "a missing inventory-fields.jq is named on stderr" "1" "$(grep -c 'cannot read .*inventory-fields\.jq' <<<"$err")"

echo ""
if [[ $FAIL -gt 0 ]]; then
  echo "$FAIL of $((PASS + FAIL)) checks failed." >&2
  exit 1
fi
echo "All $PASS checks passed."
