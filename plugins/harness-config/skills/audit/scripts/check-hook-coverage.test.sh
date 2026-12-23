#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/check-hook-coverage.sh"
TEST_TMPDIR="$(mktemp -d)"
if command -v cygpath >/dev/null 2>&1; then TEST_TMPDIR="$(cygpath -m "$TEST_TMPDIR")"; fi
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi
unset HOOK_COVERAGE_MANAGED_JSON

make_machine() {
  local root="$TEST_TMPDIR/$1"
  mkdir -p "$root/project/.claude" "$root/user" "$root/plugins"
  printf '%s' "$root"
}

reg() {
  local root="$1" key="$2" path="$3" scope="${4:-user}" project="${5:-}"
  local f="$1/registry.json"
  [[ -f "$f" ]] || printf '{"plugins":{}}\n' >"$f"
  jq --arg k "$key" --arg p "$path" --arg s "$scope" --arg proj "$project" \
    '.plugins[$k] += [{"scope":$s,"installPath":$p,"version":"1.0.0","projectPath":$proj}]' \
    "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}

mkt_catalog() {
  mkdir -p "$1/.claude-plugin"
  jq -n --arg m "$2" --arg n "$3" --arg s "$4" \
    '{name:$m,owner:{name:"fixture"},plugins:[{name:$n,source:$s}]}' \
    >"$1/.claude-plugin/marketplace.json"
}

settings_mkt() {
  local f="$1/project/.claude/settings.json"
  [[ -f "$f" ]] || printf '{}\n' >"$f"
  jq --arg m "$2" --arg p "$3" '.extraKnownMarketplaces[$m] = {source:{source:"directory",path:$p}}' \
    "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}

known_mkt() {
  local f="$1/user/plugins/known_marketplaces.json"
  mkdir -p "$1/user/plugins"
  [[ -f "$f" ]] || printf '{}\n' >"$f"
  jq --arg m "$2" --arg p "$3" '.[$m] = {source:{source:"directory",path:$p},installLocation:$p}' \
    "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}

hook_file() {
  mkdir -p "$(dirname "$1")"
  jq -n --arg e "$2" --arg m "$3" --arg c "$4" \
    '{hooks:{($e):[{matcher:$m,hooks:[{type:"command",command:$c}]}]}}' >"$1"
}

run() {
  HOOK_COVERAGE_FIXTURE_DIR="$1/project" \
    HOOK_COVERAGE_USER_DIR="$1/user" \
    HOOK_COVERAGE_INSTALLED_JSON="$1/registry.json" \
    HOOK_COVERAGE_MANAGED_JSON="${HOOK_COVERAGE_MANAGED_JSON:-$1/managed-settings.json}" \
    bash "$SCRIPT" "${@:2}"
}

json_field() {
  printf '%s' "$1" | jq -r "$2" 2>/dev/null
}

m="$(make_machine plugin-hooks)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard/hooks"
# shellcheck disable=SC2016  # ${CLAUDE_PLUGIN_ROOT} is the literal placeholder a plugin hook ships; it must stay unexpanded
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"${CLAUDE_PLUGIN_ROOT}/hooks/block-force-push.sh"}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 1: complete inventory exits 0" 0 "$rc"
assert_contains "case 1: plugin hook enumerated" "$out" "plugin:guard@mkt"
assert_contains "case 1: event surfaced" "$out" "PreToolUse"
assert_contains "case 1: matcher surfaced" "$out" "Bash"
assert_contains "case 1: command surfaced" "$out" "block-force-push.sh"
assert_contains "case 1: inventory declared complete" "$out" "INVENTORY: complete"

m="$(make_machine settings-hooks)"
printf '%s\n' '{"hooks":{"PostToolUse":[{"matcher":"Write","hooks":[{"type":"command","command":"fmt.sh"}]}]}}' \
  >"$m/project/.claude/settings.json"
printf '%s\n' '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"greet.sh"}]}]}}' \
  >"$m/user/settings.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 2: exit 0" 0 "$rc"
assert_contains "case 2: project scope labeled" "$out" "settings:project"
assert_contains "case 2: user scope labeled" "$out" "settings:user"
assert_contains "case 2: missing matcher defaults to *" "$out" "SessionStart"

m="$(make_machine unresolved)"
printf '{"enabledPlugins":{"ghost@mkt":true}}\n' >"$m/project/.claude/settings.json"
printf '{"plugins":{}}\n' >"$m/registry.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 3: partial inventory exits 1" 1 "$rc"
assert_contains "case 3: plugin marked UNRESOLVED" "$out" "UNRESOLVED"
assert_contains "case 3: inventory declared partial" "$out" "INVENTORY: partial"
assert_not_contains "case 3: never claims completeness" "$out" "INVENTORY: complete"

m="$(make_machine crlf)"
printf '{\r\n  "enabledPlugins": {\r\n    "guard@mkt": true\r\n  }\r\n}\r\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard/hooks"
printf '%s\r\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"crlf-hook.sh"}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 4: CRLF settings still complete" 0 "$rc"
assert_contains "case 4: CRLF plugin resolved" "$out" "crlf-hook.sh"
assert_not_contains "case 4: not reported unresolved" "$out" "UNRESOLVED"

m="$(make_machine inline-hooks)"
printf '{"enabledPlugins":{"inline@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/inline/.claude-plugin"
printf '%s\n' '{"name":"inline","version":"1.0.0","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"inline-guard.sh"}]}]}}' \
  >"$m/plugins/inline/.claude-plugin/plugin.json"
reg "$m" "inline@mkt" "$m/plugins/inline"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 5: exit 0" 0 "$rc"
assert_contains "case 5: inline hook enumerated" "$out" "inline-guard.sh"

m="$(make_machine custom-path)"
printf '{"enabledPlugins":{"custom@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/custom/.claude-plugin" "$m/plugins/custom/config"
printf '%s\n' '{"name":"custom","version":"1.0.0","hooks":"./config/hooks.json"}' \
  >"$m/plugins/custom/.claude-plugin/plugin.json"
printf '%s\n' '{"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"custom-path-hook.sh"}]}]}}' \
  >"$m/plugins/custom/config/hooks.json"
reg "$m" "custom@mkt" "$m/plugins/custom"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 6: exit 0" 0 "$rc"
assert_contains "case 6: custom-path hook enumerated" "$out" "custom-path-hook.sh"

printf '%s\n' '{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"bare-map.sh"}]}]}' \
  >"$m/plugins/custom/config/hooks.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 6: a hooks file without its hooks key is partial" 1 "$rc"
assert_contains "case 6: and is named" "$out" "config/hooks.json has no top-level hooks key"
rm "$m/plugins/custom/.claude-plugin/plugin.json"
mkdir -p "$m/plugins/custom/hooks"
cp "$m/plugins/custom/config/hooks.json" "$m/plugins/custom/hooks/hooks.json"
assert_not_contains "case 6: the default file gets the same reading" "$(run "$m" 2>&1)" "bare-map.sh"
printf '%s\n' '{"description":"a mod","modules":["./mod.js"]}' >"$m/plugins/custom/hooks/hooks.json"
rc=0
run "$m" >/dev/null 2>&1 || rc=$?
assert_exit "case 6: a hooks file that only loads modules is complete" 0 "$rc"

m="$(make_machine missing-path)"
printf '{"enabledPlugins":{"broken@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/broken/.claude-plugin"
printf '%s\n' '{"name":"broken","version":"1.0.0","hooks":"./config/hooks.json"}' \
  >"$m/plugins/broken/.claude-plugin/plugin.json"
reg "$m" "broken@mkt" "$m/plugins/broken"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 7: missing declared path is partial" 1 "$rc"
assert_contains "case 7: names the missing path" "$out" "config/hooks.json"

m="$(make_machine levers)"
printf '{"disableAllHooks":true,"enabledPlugins":{}}\n' >"$m/project/.claude/settings.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 8: exit 0" 0 "$rc"
assert_contains "case 8: lever reported" "$out" "disableAllHooks"
assert_contains "case 8: lever value reported" "$out" "true"

m="$(make_machine surfaces)"
printf '%s\n' '{"strictPluginOnlyCustomization":["mcp"]}' >"$m/project/.claude/settings.json"
rc=0
out=$(run "$m" --json 2>&1) || rc=$?
assert_exit "case 8b: exit 0" 0 "$rc"
assert_eq "case 8b: mcp is an array value" '["mcp"]' \
  "$(json_field "$out" '.levers[0].value | tojson')"

m="$(make_machine modplane)"
printf '%s\n' '{"prependPlugins":["acme-guard@acme","sec-default@builtin"]}' >"$m/user/settings.json"
printf '%s\n' '{"pluginConfigs":{"cc-plugin-sec-default@builtin":{"options":{"allowManagedModsOnly":true}},"sec-default@builtin":{"options":{"allowModsToOverrideDenyRules":true}}}}' >"$m/project/.claude/settings.json"
printf '%s\n' '{"disableSideloadFlags":true}' >"$m/managed.json"
rc=0
out=$(HOOK_COVERAGE_MANAGED_JSON="$m/managed.json" run "$m" --json 2>&1) || rc=$?
assert_exit "case 8c: exit 0" 0 "$rc"
assert_eq "case 8c: no mod-plane key lands among the levers" "0" "$(json_field "$out" '.levers | length')"
assert_eq "case 8c: every mod-plane key is listed with its scope" \
  "managed:disableSideloadFlags:true project:allowManagedModsOnly:true user:prependPlugins:[\"acme-guard@acme\",\"sec-default@builtin\"]" \
  "$(json_field "$out" '[.mod_plane[] | "\(.scope):\(.key):\(.value|tojson)"] | sort | join(" ")')"
assert_eq "case 8c: a managed base file sets managed_scope" "true" "$(json_field "$out" '.managed_scope')"

m="$(make_machine managedscope)"
printf '%s\n' '{}' >"$m/project/.claude/settings.json"
rc=0
out=$(HOOK_COVERAGE_MANAGED_JSON="$m/mgd/managed-settings.json" run "$m" --json 2>&1) || rc=$?
assert_eq "case 8d: no managed file leaves managed_scope false" "false" "$(json_field "$out" '.managed_scope')"
mkdir -p "$m/mgd/managed-settings.d"
printf '%s\n' '{}' >"$m/mgd/managed-settings.d/10-org.json"
rc=0
out=$(HOOK_COVERAGE_MANAGED_JSON="$m/mgd/managed-settings.json" run "$m" --json 2>&1) || rc=$?
assert_exit "case 8d: exit 0" 0 "$rc"
assert_eq "case 8d: a drop-in without a base file sets managed_scope" "true" "$(json_field "$out" '.managed_scope')"

m="$(make_machine jsonout)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard/hooks"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"j.sh","timeout":30,"if":"Bash(git *)","shell":"bash","args":["-x","--y"]}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" --json 2>&1) || rc=$?
assert_exit "case 9: exit 0" 0 "$rc"
if printf '%s' "$out" | jq empty 2>/dev/null; then
  pass "case 9: --json output is valid JSON"
else
  fail "case 9: --json output is valid JSON" "jq could not parse it"
fi
assert_contains "case 9: inventory verdict present" "$out" '"inventory": "complete"'
assert_contains "case 9: hook command present" "$out" "j.sh"
assert_contains "case 9: project_root carried" "$(json_field "$out" '.project_root')" "$m/project"
assert_contains "case 9: hook timeout carried as a number" "$(json_field "$out" '.hooks[0].timeout')" "30"
assert_contains "case 9: hook type carried" "$(json_field "$out" '.hooks[0].type')" "command"
assert_contains "case 9: hook if carried" "$(json_field "$out" '.hooks[0].if')" "Bash(git *)"
assert_contains "case 9: hook shell carried" "$(json_field "$out" '.hooks[0].shell')" "bash"
assert_contains "case 9: hook args carried as an array" "$(json_field "$out" '.hooks[0].args | tojson')" '["-x","--y"]'
assert_contains "case 9: plugin path carried" "$(json_field "$out" '.plugins[0].path')" "$m/plugins/guard"
assert_contains "case 9: divergence array present" "$(json_field "$out" '.divergence | type')" "array"

m="$(make_machine nosettings)"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 10: exit 2 with no readable scope" 2 "$rc"
assert_contains "case 10: says why" "$out" "no readable settings scope"

real_bash=$(command -v bash)
empty_path_dir="$TEST_TMPDIR/empty-path"
mkdir -p "$empty_path_dir"
rc=0
err_out=$(PATH="$empty_path_dir" "$real_bash" "$SCRIPT" 2>&1) || rc=$?
assert_exit "case 11: exit 2 when jq missing" 2 "$rc"
assert_contains "case 11: jq required message" "$err_out" "jq required"

m="$(make_machine scope-precedence)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/user/settings.json"
printf '{"enabledPlugins":{"guard@mkt":false}}\n' >"$m/project/.claude/settings.local.json"
mkdir -p "$m/plugins/guard/hooks"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"should-not-run.sh"}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 12: exit 0" 0 "$rc"
assert_not_contains "case 12: locally disabled plugin not enumerated" "$out" "should-not-run.sh"

m="$(make_machine install-scope)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard-user/hooks" "$m/plugins/guard-project/hooks"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"user-hook.sh"}]}]}}' \
  >"$m/plugins/guard-user/hooks/hooks.json"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"project-hook.sh"}]}]}}' \
  >"$m/plugins/guard-project/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard-user" "user" ""
reg "$m" "guard@mkt" "$m/plugins/guard-project" "project" "$m/project"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 13: exit 0" 0 "$rc"
assert_contains "case 13: project install record used" "$out" "project-hook.sh"
assert_not_contains "case 13: user install record not used" "$out" "user-hook.sh"

m="$(make_machine mkt-directory)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "$m/mkt"
mkt_catalog "$m/mkt" "mkt" "guard" "./plugins/guard"
hook_file "$m/mkt/plugins/guard/hooks/hooks.json" PreToolUse '^mcp__github__(push_files|create_or_update_file)$' "loaded-hook.sh"
hook_file "$m/cache/mkt/guard/0.9.0/hooks/hooks.json" PreToolUse Bash "cache-only-hook.sh"
reg "$m" "guard@mkt" "$m/cache/mkt/guard/0.9.0"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 14: exit 0" 0 "$rc"
assert_contains "case 14: hook from the marketplace directory enumerated" "$out" "loaded-hook.sh"
assert_not_contains "case 14: cache-only hook not enumerated" "$out" "cache-only-hook.sh"
assert_contains "case 14: plugin row says where it loaded from" "$out" "(loaded from marketplace directory)"
assert_contains "case 14: divergence block present" "$out" "Cache-versus-loaded divergence (1):"
assert_contains "case 14: divergence names the loaded path" "$out" "guard@mkt: loads $m/mkt/plugins/guard;"
assert_contains "case 14: divergence names the cache path" "$out" "registry cache at $m/cache/mkt/guard/0.9.0"
assert_contains "case 14: divergence is info" "$out" "Info: the session loads the marketplace directory"
assert_contains "case 14: inventory complete" "$out" "INVENTORY: complete"

m="$(make_machine mkt-no-registry)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "./mkt"
mkt_catalog "$m/project/mkt" "mkt" "guard" "./plugins/guard"
hook_file "$m/project/mkt/plugins/guard/hooks/hooks.json" PreToolUse Bash "no-registry-hook.sh"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 15: exit 0 without a registry" 0 "$rc"
assert_contains "case 15: hook enumerated" "$out" "no-registry-hook.sh"
assert_contains "case 15: inventory complete" "$out" "INVENTORY: complete"
assert_not_contains "case 15: missing registry not reported" "$out" "installed_plugins.json not found"
assert_not_contains "case 15: no divergence without a cache path" "$out" "Cache-versus-loaded divergence"
mkt_catalog "$m/project/mkt" "mkt" "guard" ".//"
hook_file "$m/project/mkt/hooks/hooks.json" PreToolUse Bash "same-folder-hook.sh"
assert_contains "case 15: a plugin in the marketplace folder itself is read" "$(run "$m" 2>&1)" "same-folder-hook.sh"

m="$(make_machine converted-project)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
hook_file "$m/cache/guard/hooks/hooks.json" PreToolUse Bash "project-scope-hook.sh"
reg "$m" "guard@mkt" "$m/cache/guard" project 'C:\here\project'
mkdir -p "$m/bin"
printf '#!/bin/sh\necho C:/here/project\n' >"$m/bin/cygpath"
chmod +x "$m/bin/cygpath"
assert_contains "case 15a: on Windows the project is matched in the form the registry holds" \
  "$(PATH="$(cd "$m/bin" && pwd):$PATH" OSTYPE=msys run "$m" 2>&1)" "project-scope-hook.sh"

for DRIVE in 'c:\here\project' 'd:\here\project'; do
  m="$(make_machine "converted-project-${DRIVE:0:1}")"
  printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
  hook_file "$m/cache/guard/hooks/hooks.json" PreToolUse Bash "project-scope-hook.sh"
  reg "$m" "guard@mkt" "$m/cache/guard" project "$DRIVE"
  mkdir -p "$m/bin"
  printf '#!/bin/sh\necho C:/here/project\n' >"$m/bin/cygpath"
  chmod +x "$m/bin/cygpath"
  out="$(PATH="$(cd "$m/bin" && pwd):$PATH" OSTYPE=msys run "$m" 2>&1)"
  if [[ "$DRIVE" == c* ]]; then
    assert_contains "case 15a: the drive letter's case does not matter" "$out" "project-scope-hook.sh"
  else
    assert_not_contains "case 15a: another drive does not match" "$out" "project-scope-hook.sh"
  fi
done

for NET in "marketplace folder" "backslash marketplace folder" "plugin folder" "dotted plugin folder" "slash-only marketplace folder" "slash-only plugin folder"; do
  m="$(make_machine "mkt-network-${NET// /-}")"
  printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
  source_dir="./plugins/guard"
  case "$NET" in
    plugin* | dotted*)
      settings_mkt "$m" "mkt" "$m/mkt"
      source_dir="//$m/mkt/plugins/guard"
      [[ "$NET" == plugin* ]] || source_dir="././$source_dir"
      ;;
    back*) settings_mkt "$m" "mkt" "\\\\host\\files\\mkt" ;;
    *-only\ market*) MSYS2_ARG_CONV_EXCL='*' settings_mkt "$m" "mkt" "//" ;;
    *-only*)
      settings_mkt "$m" "mkt" "$m/mkt"
      source_dir="//"
      ;;
    *) settings_mkt "$m" "mkt" "//$m/mkt" ;;
  esac
  MSYS2_ARG_CONV_EXCL='*' mkt_catalog "$m/mkt" "mkt" "guard" "$source_dir"
  hook_file "$m/mkt/plugins/guard/hooks/hooks.json" PreToolUse Bash "network-hook.sh"
  hook_file "$m/cache/guard/hooks/hooks.json" PreToolUse Bash "cached-hook.sh"
  reg "$m" "guard@mkt" "$m/cache/guard"
  rc=0
  out=$(run "$m" --json 2>&1) || rc=$?
  assert_exit "case 15b: a network $NET leaves the inventory partial" 1 "$rc"
  assert_eq "case 15b: the plugin is not checked: $NET" "NOT-CHECKED" "$(json_field "$out" '.plugins[0].status')"
  assert_eq "case 15b: no hook is listed from it: $NET" "0" "$(json_field "$out" '.hooks | length')"
  assert_contains "case 15b: the unread list says why: $NET" "$(json_field "$out" '.unreadable[0]')" "network path, so it was not checked"
done

if [[ -d "/proc/self/root$TEST_TMPDIR" ]]; then
  for WHERE in marketplace plugin hooks; do
    m="$(make_machine "mkt-windows-network-$WHERE")"
    printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
    mkt_path="$m/mkt" source_dir="./plugins/guard"
    hook_file "$m/mkt/plugins/guard/own/h.json" PreToolUse Bash "own-hook.sh"
    mkdir -p "$m/mkt/plugins/guard/.claude-plugin"
    hooks_path="./own/h.json"
    up="$(printf '%s' "$m/mkt/plugins/guard" | sed 's|/[^/]*|../|g')"
    case "$WHERE" in
      marketplace) mkt_path="/proc/self/root$m/mkt" ;;
      plugin) source_dir="$up../proc/self/root$m/mkt/plugins/guard" ;;
      *) hooks_path="${up}proc/self/root$m/mkt/plugins/guard/own/h.json" ;;
    esac
    settings_mkt "$m" "mkt" "$mkt_path"
    mkt_catalog "$m/mkt" "mkt" "guard" "$source_dir"
    jq -n --arg h "$hooks_path" '{name: "guard", hooks: $h}' >"$m/mkt/plugins/guard/.claude-plugin/plugin.json"
    for OS in msys linux-gnu darwin24; do
      rc=0
      out=$(OSTYPE="$OS" run "$m" --json 2>&1) || rc=$?
      listed="$(json_field "$out" '[.hooks[].command] | join(" ")')"
      if [[ "$OS" != darwin* ]]; then
        assert_exit "case 15c: a $WHERE path through /proc/self/root leaves the inventory partial: $OS" 1 "$rc"
        assert_eq "case 15c: and its hooks are not listed: $WHERE: $OS" "" "$listed"
        assert_contains "case 15c: the unread list says why: $WHERE: $OS" "$(json_field "$out" '.unreadable[0]')" "not checked"
      else
        assert_exit "case 15c: the same $WHERE path is checked elsewhere" 0 "$rc"
        assert_eq "case 15c: and its hook is listed: $WHERE" "own-hook.sh" "$listed"
      fi
    done
  done
fi

m="$(make_machine mkt-root)"
printf '{"enabledPlugins":{"guard@mkt":true,"base@top":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "$m/mkt"
MSYS2_ARG_CONV_EXCL='*' settings_mkt "$m" "top" "/"
MSYS2_ARG_CONV_EXCL='*' mkt_catalog "$m/mkt" "mkt" "guard" "/"
trace="$(HOOK_COVERAGE_FIXTURE_DIR="$m/project" HOOK_COVERAGE_USER_DIR="$m/user" HOOK_COVERAGE_INSTALLED_JSON="$m/none.json" \
  bash -x "$SCRIPT" --json 2>&1)" || true
assert_contains "case 15d: a plugin folder of / is looked up" "$trace" "-f /.claude-plugin/plugin.json"
assert_contains "case 15d: so is a marketplace folder of /" "$trace" "-f /.claude-plugin/marketplace.json"
assert_not_contains "case 15d: with one slash" "$trace" "-f //"
trace="$(HOOK_COVERAGE_FIXTURE_DIR=/ HOOK_COVERAGE_USER_DIR="$m/user" HOOK_COVERAGE_INSTALLED_JSON="$m/none.json" \
  bash -x "$SCRIPT" --json 2>&1)" || true
assert_contains "case 15d: the settings of a project at / are looked up" "$trace" "-f /.claude/settings.json"
assert_not_contains "case 15d: with one slash too" "$trace" "-f //"

m="$(make_machine mkt-known)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
known_mkt "$m" "mkt" "$m/mkt/"
mkt_catalog "$m/mkt" "mkt" "guard" "plugins/guard"
hook_file "$m/mkt/plugins/guard/hooks/hooks.json" PreToolUse Bash "known-mkt-hook.sh"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 16: exit 0" 0 "$rc"
assert_contains "case 16: hook enumerated via installLocation" "$out" "known-mkt-hook.sh"
assert_contains "case 16: plugin row says where it loaded from" "$out" "(loaded from marketplace directory)"
assert_contains "case 16: inventory complete" "$out" "INVENTORY: complete"

m="$(make_machine mkt-fallback)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "$m/mkt"
mkt_catalog "$m/mkt" "mkt" "other" "./plugins/other"
mkdir -p "$m/mkt/plugins/other"
hook_file "$m/plugins/guard/hooks/hooks.json" PreToolUse Bash "registry-hook.sh"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 17: exit 0" 0 "$rc"
assert_contains "case 17: registry path enumerated" "$out" "registry-hook.sh"
assert_not_contains "case 17: not marked as marketplace-loaded" "$out" "(loaded from marketplace directory)"
assert_not_contains "case 17: no divergence" "$out" "Cache-versus-loaded divergence"

m="$(make_machine mkt-json)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "$m/mkt"
mkt_catalog "$m/mkt" "mkt" "guard" "./plugins/guard"
hook_file "$m/mkt/plugins/guard/hooks/hooks.json" PreToolUse Bash "loaded-json-hook.sh"
hook_file "$m/cache/guard/hooks/hooks.json" PreToolUse Bash "cached-json-hook.sh"
reg "$m" "guard@mkt" "$m/cache/guard"
rc=0
out=$(run "$m" --json 2>&1) || rc=$?
assert_exit "case 18: exit 0" 0 "$rc"
if printf '%s' "$out" | jq empty 2>/dev/null; then
  pass "case 18: --json output is valid JSON"
else
  fail "case 18: --json output is valid JSON" "jq could not parse it"
fi
assert_contains "case 18: divergence plugin" "$(json_field "$out" '.divergence[0].plugin')" "guard@mkt"
assert_contains "case 18: divergence loaded path" "$(json_field "$out" '.divergence[0].loaded')" "$m/mkt/plugins/guard"
assert_contains "case 18: divergence cached path" "$(json_field "$out" '.divergence[0].cached')" "$m/cache/guard"
assert_contains "case 18: plugin path is the loaded directory" "$(json_field "$out" '.plugins[0].path')" "$m/mkt/plugins/guard"
assert_contains "case 18: inventory complete despite divergence" "$(json_field "$out" '.inventory')" "complete"
assert_contains "case 18: args is an array, encoded once" "$(json_field "$out" '.hooks[0].args | type')" "array"
assert_contains "case 18: lever state is complete when every scope parsed" "$(json_field "$out" '.lever_state')" "complete"

m="$(make_machine lever-unknown)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
printf '{not json\n' >"$m/project/.claude/settings.local.json"
settings_mkt "$m" "mkt" "$m/mkt"
mkt_catalog "$m/mkt" "mkt" "guard" "./plugins/guard"
hook_file "$m/mkt/plugins/guard/hooks/hooks.json" PreToolUse Bash "loaded-hook.sh"
rc=0
out=$(run "$m" --json 2>&1) || rc=$?
assert_exit "case 20: an unparsed scope leaves the inventory partial" 1 "$rc"
assert_contains "case 20: lever state is unknown" "$(json_field "$out" '.lever_state')" "unknown"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_contains "case 20: the text report says the lever state is unknown" "$out" "lever state: UNKNOWN"

m="$(make_machine mkt-badcatalog)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
settings_mkt "$m" "mkt" "$m/mkt"
mkdir -p "$m/mkt/.claude-plugin"
printf '{"name":"mkt","plugins":[\n' >"$m/mkt/.claude-plugin/marketplace.json"
hook_file "$m/plugins/guard/hooks/hooks.json" PreToolUse Bash "registry-hook.sh"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 19: an unparsable catalog leaves the inventory partial" 1 "$rc"
assert_contains "case 19: the catalog is named as unreadable" "$out" "marketplace:mkt"
assert_contains "case 19: the reason is the parse failure" "$out" "not valid JSON"
assert_contains "case 19: the registry route still enumerates the plugin" "$out" "registry-hook.sh"

m="$(make_machine foreign-project-record)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard/hooks"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"user-scope-hook.sh"}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard" "user" ""
reg "$m" "guard@mkt" 'C:\Other\Project\plugins\guard' "project" 'C:\Other\Project'
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 21: a foreign-project record leaves the inventory complete" 0 "$rc"
assert_contains "case 21: the record for this project still resolves" "$out" "user-scope-hook.sh"
assert_not_contains "case 21: the plugin is not reported unresolved" "$out" "UNRESOLVED"
assert_contains "case 21: inventory declared complete" "$out" "INVENTORY: complete"

m="$(make_machine msys-argconv)"
printf '{"enabledPlugins":{"guard@mkt":true}}\n' >"$m/project/.claude/settings.json"
mkdir -p "$m/plugins/guard/hooks"
# shellcheck disable=SC2016  # ${CLAUDE_PLUGIN_ROOT} is the literal placeholder a plugin hook ships; it must stay unexpanded
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"\"${CLAUDE_PLUGIN_ROOT}\"/hooks/msys-guard.sh"}]}]}}' \
  >"$m/plugins/guard/hooks/hooks.json"
reg "$m" "guard@mkt" "$m/plugins/guard"
rc=0
out=$(run "$m" --json 2>&1) || rc=$?
assert_exit "case 22: exit 0" 0 "$rc"
# shellcheck disable=SC2016  # the expected value is the literal placeholder, not a shell expansion
assert_eq "case 22: the placeholder command is emitted byte for byte" \
  '"${CLAUDE_PLUGIN_ROOT}"/hooks/msys-guard.sh' "$(json_field "$out" '.hooks[0].command' | tr -d '\r')"
assert_not_contains "case 22: no MSYS-injected interpreter prefix" "$out" "Program Files"
assert_eq "case 22: the emitted document carries no carriage return" \
  "0" "$(printf '%s' "$out" | tr -dc '\r' | wc -c | tr -d ' ')"

m="$(make_machine table-controls)"
jq -n '{enabledPlugins:{"gone\u001b[2J@mkt":true},
  hooks:{PreToolUse:[{matcher:"Wr\u009bite",hooks:[{type:"command",command:"run\u001b]0;title\u0007.sh\rhidden"}]}]}}' \
  >"$m/project/.claude/settings.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 23: an unresolved plugin still leaves the inventory partial" 1 "$rc"
assert_eq "case 23: the table prints no control character but the line ends" "0" \
  "$(printf '%s' "$out" | LC_ALL=C tr -d '\n' | LC_ALL=C tr -dc '\000-\037\177' | wc -c | tr -d ' ')"
assert_not_contains "case 23: the table prints no C1 control character" "$out" $'\302\233'
assert_contains "case 23: a control character in a command shows as a question mark" "$out" "run?]0;title?.sh hidden"
assert_contains "case 23: a C1 control character in a matcher shows as a question mark" "$out" "Wr?ite"
assert_contains "case 23: a control character in a plugin name shows as a question mark" "$out" "gone?[2J@mkt"
out=$(run "$m" --json 2>&1) || true
assert_eq "case 23: --json keeps the command's own characters" $'run\e]0;title\a.sh hidden' "$(json_field "$out" '.hooks[0].command')"

m="$(make_machine table-format-chars)"
jq -n '{hooks:{PreToolUse:[{matcher:"Ed\u202eit",hooks:[{type:"command",command:"fmt\u200bcmd\ufeff.sh"}]}]}}' \
  >"$m/project/.claude/settings.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 24: exit 0" 0 "$rc"
assert_not_contains "case 24: the table prints no right-to-left override" "$out" $'\342\200\256'
assert_not_contains "case 24: the table prints no zero-width space" "$out" $'\342\200\213'
assert_contains "case 24: a format character in a matcher shows as a question mark" "$out" "Ed?it"
assert_contains "case 24: format characters in a command show as question marks" "$out" "fmt?cmd?.sh"

m="$(make_machine table-jq-fails)"
hook_file "$m/project/.claude/settings.json" PreToolUse Bash plain.sh
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 25: the inventory is complete when the table prints" 0 "$rc"
stub="$m/bin"
mkdir -p "$stub"
# shellcheck disable=SC2016  # the stub's own script text; its expansions run inside the stub
printf '#!/usr/bin/env bash\n[[ "${1:-}" == -Rr ]] && exit 1\nexec %q "$@"\n' "$(command -v jq)" >"$stub/jq"
chmod +x "$stub/jq"
rc=0
stub_path="$stub"
if command -v cygpath >/dev/null 2>&1; then stub_path="$(cygpath -u "$stub")"; fi
out=$(PATH="$stub_path:$PATH" run "$m" 2>&1) || rc=$?
assert_exit "case 25: a failed table exits fatal" 2 "$rc"
assert_not_contains "case 25: a failed table does not report complete" "$out" "INVENTORY: complete"
assert_contains "case 25: a failed table says so" "$out" "ERROR: the hook inventory table could not be printed"

m="$(make_machine table-managed)"
hook_file "$m/project/.claude/settings.json" PreToolUse Bash plain.sh
printf '{}\n' >"$m/managed-settings.json"
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 26: a complete table with managed settings present exits 0" 0 "$rc"
assert_contains "case 26: the inventory is declared complete" "$out" "INVENTORY: complete"
assert_not_contains "case 26: no error is reported" "$out" "ERROR:"
assert_not_contains "case 26: the managed file is read, so no managed caveat prints" "$out" "Managed caveat"

m="$(make_machine table-reader-closes)"
jq -n '{hooks:{PreToolUse:[range(0; 3000) | {matcher:"Bash",hooks:[{type:"command",command:("long-command-" * 8 + (. | tostring) + ".sh")}]}]}}' \
  >"$m/project/.claude/settings.json"
assert_eq "case 28: the table is far larger than a pipe buffer, so the reader stops it early" "1" \
  "$(($(run "$m" 2>/dev/null | wc -c) > 262144))"
run "$m" 2>/dev/null | head -n 1 >/dev/null
rc=${PIPESTATUS[0]}
assert_exit "case 28: a reader that stops early leaves the complete exit code" 0 "$rc"
(
  trap '' PIPE
  run "$m" 2>/dev/null
) | head -n 1 >/dev/null
rc=${PIPESTATUS[0]}
assert_exit "case 28: an early reader still leaves the complete exit code when SIGPIPE is ignored" 0 "$rc"

m="$(make_machine table-build-crash)"
hook_file "$m/project/.claude/settings.json" PreToolUse Bash plain.sh
crash_env="$m/crash-env.sh"
# shellcheck disable=SC2016  # the stub's own script text; its expansions run inside the stub
printf '%s\n' 'printf() { [[ "${1:-}" == "  %-28s %-22s %-12s %s\n" ]] && exit 3; builtin printf "$@"; }' >"$crash_env"
rc=0
out=$(BASH_ENV="$crash_env" run "$m" 2>&1) || rc=$?
assert_exit "case 29: a crash while building the table exits fatal" 2 "$rc"
assert_not_contains "case 29: a cut-off table does not report complete" "$out" "INVENTORY: complete"
assert_contains "case 29: a cut-off table says so" "$out" "ERROR: the hook inventory table could not be printed"

m="$(make_machine table-managed-absent)"
hook_file "$m/project/.claude/settings.json" PreToolUse Bash plain.sh
rc=0
out=$(run "$m" 2>&1) || rc=$?
assert_exit "case 30: a complete table without managed settings exits 0" 0 "$rc"
assert_contains "case 30: the managed caveat prints when no managed file is read" "$out" "Managed caveat: Managed-settings JSON not present at $m/managed-settings.json"

report_and_exit
