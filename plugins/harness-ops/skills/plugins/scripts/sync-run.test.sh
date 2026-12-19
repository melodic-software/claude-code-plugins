#!/usr/bin/env bash
# test-scope: .claude/settings.json plugins/harness-ops/.claude-plugin/plugin.json
# test-scope: plugins/harness-ops/skills/plugins/scripts/question-groups.jq plugins/harness-ops/skills/plugins/scripts/verdict.jq
# test-scope: plugins/harness-ops/skills/plugins/scripts/version.jq
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/sync-run.sh"
SUITE_TMPDIR="$(mktemp -d)"
TEST_TMPDIR="$SUITE_TMPDIR"
trap 'rm -rf "$SUITE_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0

pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected exit $2, got $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3 — got: $2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "expected not to contain: $3 — got: $2" ;;
    *) pass "$1" ;;
  esac
}

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi

new_case_dir() {
  local case_dir="$TEST_TMPDIR/case-$CASE_NUM"
  mkdir -p "$case_dir/catalog" "$case_dir/journal" "$case_dir/stubs"
  echo "$case_dir"
}

write() { printf '%s' "$2" >"$1"; }

catalog_plugin() {
  local case_dir="$1" mp="$2" name="$3" version="$4"
  mkdir -p "$case_dir/catalog/$mp/$name/.claude-plugin"
  write "$case_dir/catalog/$mp/$name/.claude-plugin/plugin.json" \
    "{\"name\":\"$name\",\"version\":\"$version\"}"
}

norm_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s' "$1"
  fi
}

write_claude_stub() {
  local case_dir="$1"
  cat >"$case_dir/stubs/claude" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == --version ]]; then
  echo "${CLAUDE_STUB_VERSION:-unknown}"
  exit 0
fi
printf '%s\n' "$*" >>"$CLAUDE_STUB_LOG"
if IFS= read -r -t 1 _stdin_line; then printf 'stdin was open\n' >>"$CLAUDE_STUB_LOG.stdin"; fi
verb="${1:-} ${2:-}"
json=false
if [[ " $* " == *" --json "* && -n "${CLAUDE_STUB_TEXT:-}" ]]; then
  echo "error: unknown option '--json'" >&2
  exit 1
fi
[[ " $* " == *" --json "* ]] && json=true
# result <command> <outcome> <message> [extra-json]: the --json result line,
# or the message alone in text mode.
result() {
  if [[ "$json" == "true" ]]; then
    [[ -z "${CLAUDE_STUB_REWORD:-}" || "$1" != update ]] || set -- "$1" "$2" "$3" "Done: ${3:-}." "${5:-"{}"}"
    jq -c -n --arg c "$1" --arg o "$2" --arg id "${3:-}" --arg sc "$scope" --arg m "$4" --argjson x "${5:-"{}"}" \
      '{command: $c, outcome: $o, plugin: $id, pluginId: $id, scope: $sc, message: $m} + $x'
  else
    printf '%s\n' "$4"
  fi
}
scope="${5:-user}"
case "$verb" in
"plugin marketplace")
  mp="${4:-}"
  if [[ -n "${CLAUDE_STUB_REFRESH_FAIL_MP:-}" && "$mp" == "$CLAUDE_STUB_REFRESH_FAIL_MP" ]]; then
    echo "Checking for updates to marketplace $mp…"
    echo "✘ Failed to clone marketplace repository"
    exit 1
  fi
  # A refresh that only moves that file's mtime, or writes that settings file.
  [[ -z "${CLAUDE_STUB_REFRESH_TOUCH:-}" ]] || touch "$CLAUDE_STUB_REFRESH_TOUCH"
  [[ -z "${CLAUDE_STUB_REFRESH_SETTINGS:-}" ]] ||
    printf '{"enabledPlugins":{"alpha@market1":false}}\n' >"$CLAUDE_STUB_REFRESH_SETTINGS"
  # A refresh rewrites the marketplace's lastUpdated, as the real one does.
  if [[ -n "${CLAUDE_STUB_REFRESH_STAMP:-}" ]]; then
    jq --arg mp "$mp" --arg t "$CLAUDE_STUB_REFRESH_STAMP" '.[$mp].lastUpdated = $t' \
      "$FLEET_STATE_MARKETPLACES_JSON" >"$FLEET_STATE_MARKETPLACES_JSON.next" &&
      mv "$FLEET_STATE_MARKETPLACES_JSON.next" "$FLEET_STATE_MARKETPLACES_JSON"
  fi
  # A refresh that takes this many seconds after its writes, then moves that
  # file's ctime alone.
  [[ -z "${CLAUDE_STUB_REFRESH_PAUSE:-}" ]] || sleep "$CLAUDE_STUB_REFRESH_PAUSE"
  [[ -z "${CLAUDE_STUB_REFRESH_CHMOD:-}" ]] || chmod u+x "$CLAUDE_STUB_REFRESH_CHMOD"
  echo "Successfully updated marketplace: $mp"
  ;;
"plugin update")
  id="${3:-}"
  scope="${5:-user}"
  # CLAUDE_STUB_PEAK: hold each update until that many are in flight at once (at
  # most 5 s), then log how many it saw.
  if [[ -n "${CLAUDE_STUB_PEAK:-}" ]]; then
    flight="$CLAUDE_STUB_LOG.flight"
    mkdir -p "$flight/$$"
    for ((held = 0; held < 100; held++)); do
      in_flight=("$flight"/*)
      ((${#in_flight[@]} < CLAUDE_STUB_PEAK)) || : >"$CLAUDE_STUB_LOG.peak"
      [[ ! -f "$CLAUDE_STUB_LOG.peak" ]] || break
      sleep 0.05
    done
    sleep 0.3
    in_flight=("$flight"/*)
    echo "${#in_flight[@]}" >>"$CLAUDE_STUB_LOG.flights"
    rmdir "$flight/$$"
  fi
  if [[ -n "${CLAUDE_STUB_UPDATE_FAIL_ID:-}" && "$id" == "$CLAUDE_STUB_UPDATE_FAIL_ID" &&
    "${CLAUDE_STUB_UPDATE_FAIL_SCOPE:-$scope}" == "$scope" ]]; then
    echo "Checking for updates for plugin \"$id\" at ${scope} scope…"
    echo "✘ Failed to update plugin \"$id\": Plugin not found"
    [[ "$json" == "false" ]] || result update failed "$id" "Plugin \"${id%@*}\" not found" '{"failureCode":"not_found"}'
    exit 1
  fi
  if [[ -n "${CLAUDE_STUB_NOOP_ID:-}" && "$id" == "$CLAUDE_STUB_NOOP_ID" ]]; then
    cur=$(jq -r --arg id "$id" --arg sc "$scope" \
      'first(.plugins[$id][]? | select(.scope == $sc) | .version) // "0.0.0"' \
      "$CLAUDE_STUB_INSTALLED_JSON")
    result update ok "$id" "${id%@*} is already at the latest version ($cur)." \
      "$(jq -c -n --arg v "$cur" '{updateOutcome: "up_to_date", oldVersion: $v, newVersion: $v}')"
    exit 0
  fi
  # CLAUDE_STUB_CONCURRENT_IDS: something else already moved these ids since the
  # run's last read, so the CLI says they are current at the version that move
  # wrote, CLAUDE_STUB_CONCURRENT_VERSION (a different version from the installed
  # one), and this call writes nothing.
  case " ${CLAUDE_STUB_CONCURRENT_IDS:-} " in
  *" $id "*)
    moved_to="${CLAUDE_STUB_CONCURRENT_VERSION:-9.9.9}"
    jq --arg id "$id" --arg sc "$scope" --arg v "$moved_to" \
      '.plugins[$id] = [.plugins[$id][] | if .scope == $sc then .version = $v else . end]' \
      "$CLAUDE_STUB_INSTALLED_JSON" >"$CLAUDE_STUB_INSTALLED_JSON.next" &&
      mv "$CLAUDE_STUB_INSTALLED_JSON.next" "$CLAUDE_STUB_INSTALLED_JSON"
    result update ok "$id" "${id%@*} is already at the latest version ($moved_to)." \
      "$(jq -c -n --arg v "$moved_to" '{updateOutcome: "up_to_date", oldVersion: $v, newVersion: $v}')"
    exit 0
    ;;
  *) ;;
  esac
  new="${CLAUDE_STUB_NEW_VERSION:-9.9.9}"
  # CLAUDE_STUB_LOSE_ID: the first update of this id reports success and writes
  # nothing, as a concurrent registry write that was overwritten does.
  if [[ "$id" == "${CLAUDE_STUB_LOSE_ID:-}" ]] && mkdir "$CLAUDE_STUB_LOG.lost" 2>/dev/null; then
    result update ok "$id" "Plugin \"${id%@*}\" updated from 0.1.0 to $new for scope $scope. Restart to apply changes." \
      "$(jq -c -n --arg n "$new" '{updateOutcome: "updated", oldVersion: "0.1.0", newVersion: $n}')"
    exit 0
  fi
  # The registry rewrite below is not safe under the concurrent sweep.
  until mkdir "$CLAUDE_STUB_LOG.lock" 2>/dev/null; do sleep 0.05; done
  trap 'rmdir "$CLAUDE_STUB_LOG.lock"' EXIT
  # CLAUDE_STUB_MOVE_CATALOG: the catalog moves during the run: this manifest changes,
  # to CLAUDE_STUB_MOVE_CATALOG_VERSION when set.
  [[ -z "${CLAUDE_STUB_MOVE_CATALOG:-}" ]] ||
    printf '{"name":"moved","version":"%s"}\n' "${CLAUDE_STUB_MOVE_CATALOG_VERSION:-8.8.8}" >"$CLAUDE_STUB_MOVE_CATALOG"
  # CLAUDE_STUB_DIRTY_FILE: every update rewrites that settings file.
  [[ -z "${CLAUDE_STUB_DIRTY_FILE:-}" ]] || printf '{"enabledPlugins":{"%s":true}}\n' "$id" >"$CLAUDE_STUB_DIRTY_FILE"
  # CLAUDE_STUB_MISFIRE_PATH: the CLI moves only the record keyed to that path,
  # as it did to a sibling worktree's record, whatever the cwd.
  only="${CLAUDE_STUB_MISFIRE_PATH:-}"
  # CLAUDE_STUB_KEY_CWD=1: a project/local update moves only the record keyed to
  # the cwd, and the call is logged with that cwd. A cwd named in
  # CLAUDE_STUB_INEFFECTIVE_PATHS reports an update and writes nothing, as in a
  # linked worktree; one named in CLAUDE_STUB_DIRTY_PATHS also rewrites that
  # path's .claude/settings.json.
  if [[ -n "${CLAUDE_STUB_KEY_CWD:-}" && "$scope" != "user" ]]; then
    printf '%s\t%s\n' "$PWD" "$*" >>"$CLAUDE_STUB_LOG.cwd"
    [[ -n "$only" ]] || only="$PWD"
    case " ${CLAUDE_STUB_DIRTY_PATHS:-} " in
    *" $PWD "*) printf '{"enabledPlugins":{"%s":true}}\n' "$id" >"$PWD/.claude/settings.json" ;;
    *) ;;
    esac
    case " ${CLAUDE_STUB_INEFFECTIVE_PATHS:-} " in
    *" $PWD "*) only="/nonexistent/stub-path" ;;
    *) ;;
    esac
  fi
  old=$(jq -r --arg id "$id" --arg sc "$scope" --arg only "$only" \
    'first(.plugins[$id][]? | select(.scope == $sc and ($only == "" or .projectPath == $only)) | .version) // "0.0.0"' \
    "$CLAUDE_STUB_INSTALLED_JSON")
  tmp="$CLAUDE_STUB_INSTALLED_JSON.next"
  jq --arg id "$id" --arg sc "$scope" --arg v "$new" --arg only "$only" \
    '.plugins[$id] = [.plugins[$id][] | if .scope == $sc and ($only == "" or .projectPath == $only) then .version = $v else . end]' \
    "$CLAUDE_STUB_INSTALLED_JSON" >"$tmp" && mv "$tmp" "$CLAUDE_STUB_INSTALLED_JSON"
  result update ok "$id" "Plugin \"${id%@*}\" updated from $old to $new for scope $scope. Restart to apply changes." \
    "$(jq -c -n --arg o "$old" --arg n "$new" '{updateOutcome: "updated", oldVersion: $o, newVersion: $n}')"
  ;;
"plugin install")
  # A disabled-by-default notice. The padding sits in front so the notice is
  # past the 400 characters the digest keeps, and classification has to read
  # the untruncated output to see it. `1` marks every install; anything else is
  # the space-separated ids that print it.
  disabled=false
  case " ${CLAUDE_STUB_INSTALL_DISABLED:-} " in
  " 1 " | *" ${3:-} "*) disabled=true ;;
  *) ;;
  esac
  [[ "$disabled" == "false" ]] || printf '%400s\n' 'install progress'
  if [[ -n "${CLAUDE_STUB_INSTALL_FAIL_ID:-}" && "${3:-}" == "$CLAUDE_STUB_INSTALL_FAIL_ID" ]]; then
    echo "✘ Failed to install plugin \"${3:-}\""
    [[ "$json" == "false" ]] || result install failed "${3:-}" "Plugin install failed" '{"failureCode":"error"}' | jq -c 'del(.pluginId)'
    exit 1
  fi
  # The CLI's message: the install line, then the disabled-by-default sentence
  # and the sentence about userConfig options the user has not set, as the
  # shipped binary words them (the dash it uses is replaced by a hyphen here;
  # the parser keys on the words before it).
  message="Successfully installed plugin: ${3:-} (scope: user)"
  [[ "$disabled" == "false" ]] ||
    message+=". This plugin is disabled by default - enable it with: claude plugin enable ${3:-}"
  [[ -z "${CLAUDE_STUB_INSTALL_UNSET:-}" ]] ||
    message+=$'\n'"$CLAUDE_STUB_INSTALL_UNSET - run /plugin configure ${3:-} in Claude Code, or pass --config KEY=VALUE."
  # The result field 2.1.323 and later add beside that sentence.
  extra='{}'
  [[ -z "${CLAUDE_STUB_INSTALL_UNSET_COUNT:-}" ]] || extra="{\"unsetOptionCount\": $CLAUDE_STUB_INSTALL_UNSET_COUNT}"
  result install ok "${3:-}" "$message" "$extra"
  # Opt-in user-settings state: an install writes the user-scope key as the CLI
  # does, `false` for a disabled-by-default plugin and `true` otherwise.
  if [[ -n "${CLAUDE_STUB_SETTINGS_STATE:-}" ]]; then
    jq --arg id "${3:-}" --argjson v "$([[ "$disabled" == "true" ]] && echo false || echo true)" \
      '.enabledPlugins[$id] = $v' "$FLEET_STATE_USER_SETTINGS" >"$FLEET_STATE_USER_SETTINGS.next" &&
      mv "$FLEET_STATE_USER_SETTINGS.next" "$FLEET_STATE_USER_SETTINGS"
  fi
  ;;
"plugin enable")
  if [[ -n "${CLAUDE_STUB_ENABLE_FAIL_ID:-}" && "${3:-}" == "$CLAUDE_STUB_ENABLE_FAIL_ID" ]]; then
    echo "✘ Failed to enable plugin \"${3:-}\""
    exit 1
  fi
  # With settings state on, enabling a plugin that is already enabled exits 1,
  # as the CLI does.
  if [[ -n "${CLAUDE_STUB_SETTINGS_STATE:-}" ]]; then
    if [[ "$(jq -r --arg id "${3:-}" '.enabledPlugins[$id] // false' "$FLEET_STATE_USER_SETTINGS")" == "true" ]]; then
      echo "✘ Failed to enable plugin \"${3:-}\": Plugin \"${3:-}\" is already enabled at ${5:-user} scope"
      exit 1
    fi
    jq --arg id "${3:-}" '.enabledPlugins[$id] = true' "$FLEET_STATE_USER_SETTINGS" \
      >"$FLEET_STATE_USER_SETTINGS.next" && mv "$FLEET_STATE_USER_SETTINGS.next" "$FLEET_STATE_USER_SETTINGS"
  fi
  echo "Enabled ${3:-}"
  ;;
*)
  echo "unexpected stub invocation: $*" >&2
  exit 9
  ;;
esac
exit 0
STUB
  chmod +x "$case_dir/stubs/claude"
}

write_cache_stub() {
  local case_dir="$1"
  cat >"$case_dir/stubs/cache-content-check.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CC_STUB_LOG"
mp=""
ids=0
while [[ $# -gt 0 ]]; do
  case "$1" in
  --marketplace) mp="$2"; shift 2 ;;
  --ids) ids=1; shift ;;
  *) shift ;;
  esac
done
if ((ids == 1)); then
  printf '%s\n' "alpha@$mp"
  exit 0
fi
if [[ "${CC_STUB_BREAK_JSON:-0}" == "1" ]]; then
  echo "not json at all"
  exit 2
fi
if [[ "${CC_STUB_CLEAN:-0}" == "1" ]]; then
  cat <<JSON
{"marketplace":"$mp","scope":"user","checked":1,"match":1,"stale_content":0,
 "unverifiable":0,"not_checked":0,"skipped_absent_project_paths":0,
 "installs":[{"id":"alpha@$mp","version":"0.1.0","verdict":"match",
              "differing":0,"missing_from_cache":0,"extra_in_cache":0}]}
JSON
  exit 0
fi
cat <<JSON
{"marketplace":"$mp","scope":"user","checked":3,"match":1,"stale_content":1,
 "unverifiable":0,"not_checked":1,"skipped_absent_project_paths":0,
 "installs":[{"id":"alpha@$mp","version":"0.1.0","verdict":"stale-content",
              "differing":2,"missing_from_cache":1,"extra_in_cache":1},
             {"id":"beta@$mp","version":"0.1.0","verdict":"match",
              "differing":0,"missing_from_cache":0,"extra_in_cache":0},
             {"id":"gamma@$mp","version":"0.1.0","verdict":"not-at-head",
              "differing":0,"missing_from_cache":0,"extra_in_cache":0}]}
JSON
exit 0
STUB
  chmod +x "$case_dir/stubs/cache-content-check.sh"
}

write_normalize_stub() {
  local case_dir="$1"
  cat >"$case_dir/stubs/normalize-enabled-plugins.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${NORMALIZE_STUB_LOG:-/dev/null}"
echo "already-sorted"
exit 0
STUB
  chmod +x "$case_dir/stubs/normalize-enabled-plugins.sh"
}

setup_case() {
  local case_dir="$1"
  write_claude_stub "$case_dir"
  write_cache_stub "$case_dir"
  write_normalize_stub "$case_dir"
  : >"$case_dir/claude.log"
  : >"$case_dir/cc.log"
  : >"$case_dir/normalize.log"
  [[ -f "$case_dir/user_settings.json" ]] || write "$case_dir/user_settings.json" '{"enabledPlugins":{}}'
}

run_sync() {
  local case_dir="$1"
  shift
  env -u CLAUDE_CODE_REMOTE -u CLAUDE_PROJECT_DIR \
    FLEET_STATE_INSTALLED_JSON="$case_dir/installed_plugins.json" \
    FLEET_STATE_MARKETPLACES_JSON="$case_dir/known_marketplaces.json" \
    FLEET_STATE_USER_SETTINGS="$case_dir/user_settings.json" \
    FLEET_STATE_CATALOG_DIR="$case_dir/catalog" \
    SYNC_RUN_CLAUDE_BIN="$case_dir/stubs/claude" \
    SYNC_RUN_CACHE_CHECK="$case_dir/stubs/cache-content-check.sh" \
    SYNC_RUN_NORMALIZE="$case_dir/stubs/normalize-enabled-plugins.sh" \
    CLAUDE_STUB_LOG="$case_dir/claude.log" \
    CLAUDE_STUB_INSTALLED_JSON="$case_dir/installed_plugins.json" \
    CC_STUB_LOG="$case_dir/cc.log" \
    NORMALIZE_STUB_LOG="$case_dir/normalize.log" \
    PATH="$case_dir/stubs:$PATH" \
    "${EXTRA_ENV[@]}" \
    bash "$SCRIPT" "$@" 2>"$case_dir/stderr.txt"
}

STEPS_TABLE="$SCRIPT_DIR/steps.json"
step_names() { jq -r --arg mode "${1:-}" '[.[] | select($mode == "" or (.modes | index($mode))) | .name] | join(" ")' "$STEPS_TABLE"; }
assert_steps_ran() {
  local label="$1" digest="$2" mode="$3" skipped=" ${4:-} " name expected=""
  for name in $(step_names "$mode"); do
    [[ "$skipped" == *" $name "* ]] || expected+="${expected:+ }$name"
  done
  assert_eq "$label: the timed steps are the table's $mode steps that ran" "$expected" \
    "$(jq -r --slurpfile s "$STEPS_TABLE" '.marketplaces[0].timings as $t
      | [$s[0][].name | select($t[.] != null)] | join(" ")' <<<"$digest")"
  assert_eq "$label: the steps plus unattributed sum to the marketplace total" "true" \
    "$(jq -r --slurpfile s "$STEPS_TABLE" '.marketplaces[0].timings as $t | [($s[0][].name | $t[.]), $t.unattributed]
      | map(select(. != null)) | (add // 0) - $t.total | . < 0.0015 and . > -0.0015' <<<"$digest")"
}

GOLDEN_DIR="$SCRIPT_DIR/fixtures/render"
normalize_report() {
  sed -E -e "s|$1|<run_dir>|g" -e "s|$(norm_path "$2")|<case>|g" -e "s|$2|<case>|g" \
    -e 's/^(  ([^ :]+ )?(total|first pass|re-entry|block|slowest step|outside the steps|outside the blocks|clock resolution): +).*/\1<elided>/'
}
row_value() { sed -n -E "s/^  $2: +//p" <<<"$1" | head -n 1; }
report_of() {
  local case_dir="$1" out run_dir
  shift
  out=$(run_sync "$case_dir" --render "$@")
  REPORT_RC=$?
  REPORT_DIGEST=$(printf '%s\n' "$out" | head -n 1)
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST" 2>/dev/null)
  REPORT_TEXT=$(printf '%s\n' "$out" | tail -n +3 | normalize_report "$run_dir" "$case_dir")
}
assert_golden() {
  local label="$1" golden="$GOLDEN_DIR/$2" actual="$3" d
  if [[ -n "${SYNC_RUN_WRITE_GOLDENS:-}" ]]; then
    printf '%s\n' "$actual" >"$golden"
  fi
  if [[ ! -f "$golden" ]]; then
    fail "$label" "no golden at $golden; actual report follows:"$'\n'"$actual"
    return 0
  fi
  if d=$(diff -u "$golden" <(printf '%s\n' "$actual")); then
    pass "$label"
  else
    fail "$label" "report differs from $golden:"$'\n'"$d"
  fi
}
golden_fixture() {
  local case_dir="$1" catalog_version="$2" installed_version="$3" auto_update="$4"
  catalog_plugin "$case_dir" market1 alpha "$catalog_version"
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {\"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"$installed_version\"}]}
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": $auto_update, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
}

needs_policy=none
needs_digest() {
  jq -n --arg mode "$1" --arg policy "$needs_policy" --argjson patch "$2" \
    --slurpfile contract "$SCRIPT_DIR/digest-contract.json" '
    $contract[0].run * {
      mode: $mode, cwd: "/w", run_dir: "/r", install_new: $policy, source_pull: "ask",
      timings: {total: 1, resolution: "seconds"},
      marketplaces: [$contract[0].marketplace * {
        name: "m", auto_update: true, refresh: {rc: 0}, normalize: {output: ""},
        divergences: {post: 0}, timings: {total: 1, resolution: "seconds"}
      } * $patch]
    }'
}

fixture_git() { git -C "$1" -c user.email=fixture@example.invalid -c user.name=fixture -c commit.gpgsign=false -c core.autocrlf=false "${@:2}"; }

case_core_sync_audit() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=()
  out=$(run_sync "$case_dir" --marketplace market1 --audit --install-new sometimes)
  assert_eq "invalid policy: a real word other than all, none or ask falls back to ask and is named" \
    "ask sometimes" "$(jq -r '"\(.install_new) \(.install_new_invalid)"' <<<"$out")"
  # shellcheck disable=SC2016  # the unrendered placeholder token is the literal input under test
  out=$(run_sync "$case_dir" --marketplace market1 --audit --install-new '${user_config.install_new}' \
    --source-pull '${user_config.directory_source_pull}' \
    --quiet-auto-update '${user_config.quiet_auto_update_marketplaces}')
  rc=$?
  assert_exit "audit: exit 0" 0 "$rc"
  assert_eq "unset placeholders: install_new and source_pull run as ask, neither named invalid, no quiet names" \
    'ask null ask null []' \
    "$(jq -c -r '"\(.install_new) \(.install_new_invalid) \(.source_pull) \(.source_pull_invalid) \(.quiet_auto_update)"' <<<"$out")"
  out_def=$(run_sync "$case_dir" --marketplace market1 --audit --install-new 'ask' \
    --source-pull 'ask' \
    --quiet-auto-update '')
  assert_exit "substituted defaults: exit 0" 0 "$?"
  assert_eq "substituted defaults: install_new and source_pull run as ask, empty quiet_auto_update is empty list" \
    'ask null ask null []' \
    "$(jq -c -r '"\(.install_new) \(.install_new_invalid) \(.source_pull) \(.source_pull_invalid) \(.quiet_auto_update)"' <<<"$out_def")"
  # shellcheck disable=SC2016  # another key's placeholder token is not this option's unset state
  out2=$(run_sync "$case_dir" --marketplace market1 --audit --install-new '${user_config.directory_source_pull}')
  # shellcheck disable=SC2016  # the unrendered placeholder token is the literal expected value
  assert_eq "unset placeholders: another key's token is still an invalid policy, named back" \
    'ask ${user_config.directory_source_pull}' \
    "$(jq -r '"\(.install_new) \(.install_new_invalid)"' <<<"$out2")"
  assert_eq "audit: mode is audit" "audit" "$(jq -r '.mode' <<<"$out")"
  assert_eq "audit: zero claude invocations" "0" "$(wc -l <"$case_dir/claude.log" | tr -d ' ')"
  assert_eq "audit: refresh is a prediction" "true" "$(jq -r '.marketplaces[0].refresh.predicted' <<<"$out")"
  assert_eq "audit: the update candidate is predicted, not performed" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.would_update | length' <<<"$out")"
  assert_eq "audit: nothing recorded as updated" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "audit: the scratch run directory is removed on exit" "absent" \
    "$([[ -d "$(jq -r '.run_dir' <<<"$out")" ]] && echo present || echo absent)"
  out3=$(
    unset TMPDIR TEMP TMP
    run_sync "$case_dir" --marketplace market1 --audit
  )
  run_dir3=$(jq -r '.run_dir // empty' <<<"$out3" 2>/dev/null)
  want3=absolute
  command -v cygpath >/dev/null 2>&1 && want3=native
  assert_eq "audit: with TMPDIR, TEMP and TMP unset, the scratch run directory is absolute (native on Windows)" "$want3" \
    "$(if [[ $run_dir3 == [A-Za-z]:/* ]]; then echo native; elif [[ $run_dir3 == /* ]]; then echo absolute; else echo "${run_dir3:-missing}"; fi)"
  assert_eq "audit: with TMPDIR, TEMP and TMP unset, the scratch run directory is removed on exit" "absent" \
    "$([[ -n $run_dir3 && -d $run_dir3 ]] && echo present || echo absent)"
  assert_eq "audit: a run with no project context reports zero in-repo records" "0" \
    "$(jq -r '.marketplaces[0].in_repo_records' <<<"$out")"
  assert_eq "audit: the predicted marketplace update has no timing" "null" \
    "$(jq -c '.marketplaces[0].timings.marketplace_update' <<<"$out")"
  assert_eq "audit: the pre-refresh read it did take is timed" "number" \
    "$(jq -r '.marketplaces[0].timings.pre_refresh_read | type' <<<"$out")"
  assert_steps_ran "audit" "$out" audit "marketplace_update install_enable"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.3.0)
  out=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal")
  rc=$?
  assert_exit "sync: exit 0" 0 "$rc"
  assert_eq "sync: checker called exactly once" "1" "$(wc -l <"$case_dir/cc.log" | tr -d ' ')"
  assert_eq "sync: that one call was the JSON form, not --ids" "0" \
    "$(grep -c -- '--ids' "$case_dir/cc.log")"
  assert_eq "sync: stale ids came from the JSON" "alpha@market1" \
    "$(jq -r '.marketplaces[0].cache_content.stale_ids[0]' <<<"$out")"
  assert_eq "sync: cache source is the JSON" "json" \
    "$(jq -r '.marketplaces[0].cache_content.source' <<<"$out")"
  assert_eq "sync: only the stale install gets a per-id row" "1" \
    "$(jq -r '.marketplaces[0].cache_content.stale | length' <<<"$out")"
  assert_eq "sync: that row carries the id, its version, and the file count" "alpha@market1 0.1.0 4" \
    "$(jq -r '.marketplaces[0].cache_content.stale[0] | "\(.id) \(.version) \(.files_differ)"' <<<"$out")"
  assert_eq "sync: the not-checked count is carried apart from unverifiable" "1 0" \
    "$(jq -r '.marketplaces[0].cache_content | "\(.not_checked) \(.unverifiable)"' <<<"$out")"
  assert_eq "sync: the update is reported as a forward move" "forward" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].direction' <<<"$out")"
  assert_eq "sync: old version came from the pre-mutation snapshot" "0.1.0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].old' <<<"$out")"
  assert_eq "sync: new version came from the CLI's own line" "0.3.0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].new' <<<"$out")"
  assert_eq "sync: the journal recorded the mutating call" "1" \
    "$(grep -c 'claude plugin update alpha@market1' "$(jq -r '.run_dir' <<<"$out")/journal.log")"
  assert_eq "sync: the digest is also written to the run directory" "market1" \
    "$(jq -r '.marketplaces[0].name' "$(jq -r '.run_dir' <<<"$out")/digest.json")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_UPDATE_FAIL_ID=alpha@market1)
  out=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal")
  assert_eq "failed update: recorded as failed" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed | length' <<<"$out")"
  assert_eq "failed update: NOT recorded as updated" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "failed update: the CLI's own status is kept" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[0].rc' <<<"$out")"
  rendered=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal" --render)
  bullet=$(printf '%s\n' "$rendered" | tail -n +3 | grep 'update failed' || true)
  assert_contains "failed update: the bullet carries the failure reason" "$bullet" \
    "update failed (exit 1): alpha@market1 -s user: ✘ Failed to update plugin"
  assert_eq "failed update: the progress line is not the reported reason" "0" \
    "$(printf '%s\n' "$bullet" | grep -c 'Checking for updates' || true)"
}

case_parallel_sweep() {
  EXTRA_ENV=()
  needs_policy=none
  CAPTURED_CLI_VERSION=$(tr -d '\r' <"$SCRIPT_DIR/fixtures/claude-version.txt")
  sweep_case() {
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    local n installed="" catalog="" enabled=""
    for n in alpha beta delta epsilon gamma zeta; do
      [[ "$n" == delta ]] || catalog_plugin "$case_dir" market1 "$n" 0.3.0
      installed+=",\"$n@market1\": [{\"scope\": \"user\", \"installPath\": \"y\", \"version\": \"0.1.0\"}]"
      catalog+=",{\"name\": \"$n\", \"source\": \"$n\"}"
      enabled+=",\"$n@market1\": true"
    done
    write "$case_dir/installed_plugins.json" "{\"version\": 1, \"plugins\": {${installed#,}}}"
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" "{\"plugins\": [${catalog#,}]}"
    write "$case_dir/user_settings.json" "{\"enabledPlugins\": {${enabled#,}}}"
    setup_case "$case_dir"
    EXTRA_ENV=(CLAUDE_STUB_VERSION="${CAPTURED_CLI_VERSION/2.1.334/$1}" CLAUDE_STUB_NEW_VERSION=0.3.0 CLAUDE_STUB_LOSE_ID=gamma@market1
      CLAUDE_STUB_UPDATE_FAIL_ID=beta@market1 CLAUDE_STUB_PEAK="${2:-}")
    [[ -z "${3:-}" ]] || EXTRA_ENV+=(SYNC_RUN_FLEET_STATE="$3")
    [[ -z "${4:-}" ]] || { : >"$case_dir/fail-reads" && mkdir "$case_dir/sweep-read"; }
    out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
    journal="$(jq -r '.run_dir' <<<"$out")/journal.log"
    journal_calls=$(grep -o '^\$ claude plugin update [a-z]*' "$journal" | sed 's/.* //' | tr '\n' ' ')
  }
  sweep_case 2.1.330 4
  assert_eq "parallel sweep: four updates run at once, never more" "4" \
    "$(sort -n "$case_dir/claude.log.flights" | tail -n 1)"
  assert_contains "parallel sweep: the journal records the choice" "$(cat "$journal")" "# user sweep: parallel, 4 at a time"
  assert_eq "parallel sweep: an id with an unreadable catalog version is updated by one call" "1" \
    "$(grep -c '^plugin update delta@market1' "$case_dir/claude.log")"
  assert_eq "parallel sweep: no update is reported as moved by something else" "0" \
    "$(jq -r '.marketplaces[0].moved_during_run | length' <<<"$out")"
  assert_eq "parallel sweep: cli.calls counts every journaled call" "$(grep -c '^\$ claude ' "$journal")" \
    "$(jq -r '.marketplaces[0].cli.calls' <<<"$out")"
  assert_eq "parallel sweep: cli.seconds counts overlapping calls once" "true" \
    "$(sed -n 's/^# elapsed \([0-9.]*\)s, .*/\1/p' "$journal" | jq -s --argjson wall "$(jq '.marketplaces[0].cli.seconds' <<<"$out")" 'add > $wall' | tr -d '\r')"
  assert_eq "parallel sweep: the good and the lost updates all land" \
    "alpha@market1 delta@market1 epsilon@market1 gamma@market1 zeta@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | map(.id) | sort | join(" ")' <<<"$out")"
  assert_eq "parallel sweep: a failed call is recorded with its own exit" "beta@market1 1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed | map("\(.id) \(.rc)") | join(" ")' <<<"$out")"
  assert_eq "parallel sweep: the journal lists every call in id order" \
    "alpha beta delta epsilon gamma gamma zeta " "$journal_calls"
  assert_eq "parallel sweep: a lost registry write is rerun alone" "2" \
    "$(grep -c '^plugin update gamma@market1' "$case_dir/claude.log")"
  assert_eq "parallel sweep: the registry holds the rerun's version" "0.3.0" \
    "$(jq -r '.plugins["gamma@market1"][0].version' "$case_dir/installed_plugins.json" | tr -d '\r')"
  assert_eq "parallel sweep: a failed call is not rerun" "1" \
    "$(grep -c '^plugin update beta@market1' "$case_dir/claude.log")"
  cat >"$TEST_TMPDIR/sweep-read-fails.sh" <<STUB
#!/usr/bin/env bash
case_dir="\${CLAUDE_STUB_LOG%/*}"
if [[ " \$* " == *" --marketplace "* && " \$* " != *" --ids "* && " \$* " != *" --fingerprint "* ]] &&
  grep -rq '^# user sweep: parallel' "\$case_dir/journal" &&
  { [[ -f "\$case_dir/fail-reads" ]] || mkdir "\$case_dir/sweep-read" 2>/dev/null; }; then
  echo "ERROR: stub read failure" >&2
  exit 3
fi
exec bash "$SCRIPT_DIR/fleet-state.sh" "\$@"
STUB
  chmod +x "$TEST_TMPDIR/sweep-read-fails.sh"
  sweep_case 2.1.330 "" "$TEST_TMPDIR/sweep-read-fails.sh"
  assert_contains "failed sweep re-read: reported as not checked" \
    "$(jq -r '.marketplaces[0].errors | join(" | ")' <<<"$out")" "lost updates not checked"
  assert_eq "failed sweep re-read: a lost update is not reported as updated" \
    "alpha@market1 delta@market1 epsilon@market1 zeta@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | map(.id) | sort | join(" ")' <<<"$out")"
  assert_contains "failed sweep re-read: the lost update is a failed row" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "gamma@market1") | .reason' <<<"$out")" \
    "the user record is still at 0.1.0"
  jq '.plugins["gamma@market1"][0].version = "0.3.0"' "$case_dir/installed_plugins.json" >"$case_dir/moved.json"
  mv "$case_dir/moved.json" "$case_dir/installed_plugins.json"
  out=$(run_sync "$case_dir" --only-install '' --run-dir "$(jq -r '.run_dir' <<<"$out")")
  assert_eq "failed sweep re-read, re-entry: the failed row is kept after the record moved" "gamma@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "gamma@market1") | .id' <<<"$out")"
  assert_eq "failed sweep re-read, re-entry: the id is not also updated" "0" \
    "$(jq -r '[.marketplaces[0].user_sweep.updated[] | select(.id == "gamma@market1")] | length' <<<"$out")"
  sweep_case 2.1.330 "" "$TEST_TMPDIR/sweep-read-fails.sh" all
  rm -f "$case_dir/fail-reads"
  out=$(run_sync "$case_dir" --only-install '' --run-dir "$(jq -r '.run_dir' <<<"$out")")
  assert_contains "failed sweep and post reads: the re-entry reports the lost update as failed" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "gamma@market1") | .reason' <<<"$out")" \
    "the user record is still at 0.1.0"
  assert_eq "failed sweep and post reads: the re-entry does not report it as updated" "0" \
    "$(jq -r '[.marketplaces[0].user_sweep.updated[] | select(.id == "gamma@market1")] | length' <<<"$out")"
  sweep_case 2.1.329
  assert_contains "older CLI: a lost update is a failed row" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "gamma@market1") | .reason' <<<"$out")" \
    "the user record is still at 0.1.0"
  assert_eq "older CLI: each update runs once" "6" \
    "$(grep -c '^plugin update' "$case_dir/claude.log")"
  assert_contains "older CLI: the sweep is serial" "$(cat "$journal")" '# user sweep: serial, CLI version "2.1.329 (Claude Code)"'
  sweep_case unknown
  assert_eq "unreadable CLI version: each update runs once" "6" \
    "$(grep -c '^plugin update' "$case_dir/claude.log")"
  assert_contains "unreadable CLI version: the sweep is serial" "$(cat "$journal")" "# user sweep: serial, "
}

case_downgrade_and_ask_fail() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  catalog_plugin "$case_dir" market1 beta 0.2.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_UPDATE_FAIL_ID=alpha@market1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_eq "ask+fail: the update failure is recorded" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed | length' <<<"$out")"
  assert_eq "ask+fail: stops before Step 4" "true" \
    "$(jq -r '.marketplaces[0].stopped_before_install' <<<"$out")"
  run_dir=$(jq -r '.run_dir' <<<"$out")
  out2=$(run_sync "$case_dir" --only-install beta@market1 --run-dir "$run_dir")
  assert_exit "ask+fail re-entry: exit 0" 0 $?
  assert_eq "ask+fail re-entry: the first-pass failure is still in the digest" "alpha@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[0].id' <<<"$out2")"
  assert_eq "ask+fail re-entry: its CLI status is kept" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[0].rc' <<<"$out2")"
  assert_eq "ask+fail re-entry: the chosen id is still installed" "1" \
    "$(grep -c 'plugin install beta@market1' "$case_dir/claude.log")"
  assert_eq "ask+fail re-entry: refresh output from the first pass is kept" \
    "$(jq -r '.marketplaces[0].refresh.output' <<<"$out")" \
    "$(jq -r '.marketplaces[0].refresh.output' <<<"$out2")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.5.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=()
  out=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal")
  assert_eq "downgrade: withheld by default" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.withheld_downgrades | length' <<<"$out")"
  assert_eq "downgrade: no update issued for it" "0" \
    "$(grep -c 'plugin update' "$case_dir/claude.log")"
  assert_eq "downgrade: both versions carried for the report" "0.5.0 0.1.0" \
    "$(jq -r '.marketplaces[0].user_sweep.withheld_downgrades[0] | "\(.installed) \(.catalog)"' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir2"/
  : >"$case_dir2/claude.log"
  : >"$case_dir2/cc.log"
  write "$case_dir2/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.5.0"}]}
  }'
  write "$case_dir2/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir2/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.1.0)
  out=$(run_sync "$case_dir2" --marketplace market1 --allow-downgrade --journal-root "$case_dir2/journal")
  assert_eq "--allow-downgrade: the rollback is issued" "1" \
    "$(grep -c 'plugin update alpha@market1' "$case_dir2/claude.log")"
  assert_eq "--allow-downgrade: it renders as downgraded" "1" \
    "$(jq -r '.marketplaces[0].downgraded | length' <<<"$out")"
  assert_eq "--allow-downgrade: never as updated" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "--allow-downgrade: recorded in the digest" "true" \
    "$(jq -r '.allow_downgrade' <<<"$out")"

  run_dir2=$(jq -r '.run_dir' <<<"$out")
  out2=$(run_sync "$case_dir2" --only-install '' --run-dir "$run_dir2")
  assert_exit "--only-install after --allow-downgrade: exit 0" 0 $?
  assert_eq "--only-install: the applied downgrade is not re-reported as withheld" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.withheld_downgrades | length' <<<"$out2")"
  assert_eq "--only-install: it still renders as downgraded" "1" \
    "$(jq -r '.marketplaces[0].downgraded | length' <<<"$out2")"
  assert_eq "--only-install: and the run's flag is carried into the second digest" "true" \
    "$(jq -r '.allow_downgrade' <<<"$out2")"
  write "$case_dir2/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.5.0"}]}
  }'
  EXTRA_ENV=(CLAUDE_STUB_NOOP_ID=alpha@market1)
  out=$(run_sync "$case_dir2" --marketplace market1 --allow-downgrade --journal-root "$case_dir2/journal")
  assert_contains "--allow-downgrade: a rollback that did not take is a failed row" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[0].reason' <<<"$out")" "the user record is still at 0.5.0"
  assert_eq "--allow-downgrade: and not a downgraded one" "0" \
    "$(jq -r '.marketplaces[0].downgraded | length' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  write "$case_dir/installed_plugins.json" "{\"version\": 1, \"plugins\": {\"alpha@market1\": [
    {\"scope\": \"user\", \"installPath\": \"y\", \"version\": \"0.1.0\"},
    {\"scope\": \"project\", \"projectPath\": \"$(norm_path "$case_dir")\", \"installPath\": \"a\", \"version\": \"0.5.0\"}]}}"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0
    CLAUDE_STUB_UPDATE_FAIL_ID=alpha@market1 CLAUDE_STUB_UPDATE_FAIL_SCOPE=project)
  out=$(run_sync "$case_dir" --marketplace market1 --allow-downgrade --install-new none --journal-root "$case_dir/journal")
  assert_eq "failed project rollback: it is the failed row" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "alpha@market1") | .rc' <<<"$out")"
  assert_eq "failed project rollback: the row carries the failed call's scope" "project" \
    "$(jq -r '.marketplaces[0].user_sweep.failed[] | select(.id == "alpha@market1") | .scope' <<<"$out")"
  assert_eq "failed project rollback: the verdict reports it at that scope" "update failed (exit 1): alpha@market1 -s project" \
    "$(jq -r '.marketplaces[0].verdict.actions[] | select(.kind == "update_failed") | .lines[0] | split(": ✘")[0]' <<<"$out")"
  assert_eq "failed project rollback: the id's user update is still updated" "alpha@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | map(.id) | join(" ")' <<<"$out")"
}

case_install_policies() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  catalog_plugin "$case_dir" market1 beta 0.2.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  mkdir -p "$case_dir/.claude"
  write "$case_dir/.claude/settings.json" '{"enabledPlugins": {}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_eq "ask: the sweep still ran before the stop" "1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "ask: stops before Step 4" "true" \
    "$(jq -r '.marketplaces[0].stopped_before_install' <<<"$out")"
  assert_eq "ask: the gap is reported" "beta@market1" \
    "$(jq -r '.marketplaces[0].install_gap[0]' <<<"$out")"
  assert_eq "ask: the gap is offered as one call of one question" '[[["beta@market1"]]]' \
    "$(jq -c '.marketplaces[0].install_offer' <<<"$out")"
  assert_eq "ask: nothing installed" "0" "$(grep -c 'plugin install' "$case_dir/claude.log")"
  assert_eq "ask: the checker does not run before the installs" "0" "$(wc -l <"$case_dir/cc.log" | tr -d ' ')"
  assert_eq "ask: stopping before Step 4 leaves the cache check null" "null" \
    "$(jq -c '.marketplaces[0].timings.cache_content_check' <<<"$out")"
  assert_steps_ran "ask stop" "$out" sync "install_enable cache_content_check"

  run_dir=$(jq -r '.run_dir' <<<"$out")
  out2=$(run_sync "$case_dir" --only-install beta@market1 --run-dir "$run_dir")
  assert_exit "--only-install: exit 0" 0 $?
  assert_eq "--only-install: it covers the run's marketplace without being told" "market1" \
    "$(jq -r '.marketplaces[0].name' <<<"$out2")"
  assert_eq "--only-install: the chosen id is installed" "1" \
    "$(grep -c 'plugin install beta@market1' "$case_dir/claude.log")"
  assert_eq "--only-install: reuses the same run directory" "$run_dir" "$(jq -r '.run_dir' <<<"$out2")"
  assert_eq "--only-install: a re-entry offers nothing more" "[]" "$(jq -c '.marketplaces[0].install_offer' <<<"$out2")"
  assert_eq "--only-install: the first pass's sweep row survives into the second digest" "alpha@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].id' <<<"$out2")"
  assert_eq "--only-install: and its project_root does too" "$(jq -r '.marketplaces[0].project_root' <<<"$out")" \
    "$(jq -r '.marketplaces[0].project_root' <<<"$out2")"
  assert_eq "--only-install: the checker runs once, after the installs" "1" \
    "$(wc -l <"$case_dir/cc.log" | tr -d ' ')"
  assert_eq "--only-install: the cache finding is from that check" "alpha@market1" \
    "$(jq -r '.marketplaces[0].cache_content.stale_ids[0]' <<<"$out2")"
  assert_eq "ask: stopping before Step 4 leaves install_enable null, not 0" "null" \
    "$(jq -c '.marketplaces[0].timings.install_enable' <<<"$out")"
  assert_eq "--only-install: the steps the first pass ran read null" "null null null" \
    "$(jq -r '.marketplaces[0].timings | [.marketplace_update, .in_repo_update, .user_sweep] | map(tostring) | join(" ")' <<<"$out2")"
  assert_eq "--only-install: the cache check it ran is timed" "number" \
    "$(jq -r '.marketplaces[0].timings.cache_content_check | type' <<<"$out2")"
  assert_eq "--only-install: the steps it ran are timed" "number number number" \
    "$(jq -r '.marketplaces[0].timings | [.install_enable, .post_read, .total] | map(type) | join(" ")' <<<"$out2")"
  assert_steps_ran "--only-install" "$out2" reentry
  run_sync "$case_dir" --only-install beta@market2 --run-dir "$run_dir" --marketplace market2 >/dev/null
  assert_exit "--only-install: a marketplace the run never swept is exit 2" 2 $?
  assert_contains "--only-install: and says why" "$(cat "$case_dir/stderr.txt")" "no snapshot for marketplace"
  assert_eq "--only-install: the refusal installed nothing" "1" \
    "$(grep -c 'plugin install' "$case_dir/claude.log")"

  assert_eq "--only-install: the normalizer wrote user scope once after the install" "1" \
    "$(grep -cv -- '--report-project' "$case_dir/normalize.log")"
  assert_eq "--only-install: and only INSPECTED the project-scope map" "1" \
    "$(grep -c -- '--report-project' "$case_dir/normalize.log")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market1 beta 0.2.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=()
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "none: nothing installed" "0" "$(grep -c 'plugin install' "$case_dir/claude.log")"
  assert_eq "none: the gap is still reported" "beta@market1" \
    "$(jq -r '.marketplaces[0].install_gap[0]' <<<"$out")"
  assert_eq "none: the run did not stop before Step 4" "false" \
    "$(jq -r '.marketplaces[0].stopped_before_install' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir2"/
  : >"$case_dir2/claude.log"
  : >"$case_dir2/cc.log"
  : >"$case_dir2/normalize.log"
  write "$case_dir2/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir2/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  out=$(run_sync "$case_dir2" --marketplace market1 --install-new all --journal-root "$case_dir2/journal")
  assert_eq "all: the gap is installed" "1" "$(grep -c 'plugin install beta@market1' "$case_dir2/claude.log")"
  assert_eq "all: the normalizer heals the key order the install disturbed" "1" \
    "$(grep -cv -- '--report-project' "$case_dir2/normalize.log")"
  assert_eq "all: Steps 4 and 5 ran, so install_enable is timed" "number" \
    "$(jq -r '.marketplaces[0].timings.install_enable | type' <<<"$out")"
  assert_eq "all: a single-marketplace target holds nothing" "false null" \
    "$(jq -r '.marketplaces[0] | "\(.stopped_before_install) \(.install_held)"' <<<"$out")"
}

case_projection_and_all() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  cat >"$case_dir/stubs/fleet-state.sh" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == "--ids" ]]; then
    echo "ERROR: --from report is not the marketplace it claims" >&2
    exit 2
  fi
done
exec bash "$SCRIPT_DIR/fleet-state.sh" "\$@"
STUB
  chmod +x "$case_dir/stubs/fleet-state.sh"
  EXTRA_ENV=(SYNC_RUN_FLEET_STATE="$case_dir/stubs/fleet-state.sh")
  out=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal")
  assert_contains "exit-2 projection: reported as an error" \
    "$(jq -r '.marketplaces[0].errors | join(" | ")' <<<"$out")" "projection failed"
  assert_eq "exit-2 projection: the sweep is not reported as done" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "exit-2 projection: no update was issued off an empty list" "0" \
    "$(grep -c 'plugin update' "$case_dir/claude.log")"

  cat >"$case_dir/stubs/fleet-state.sh" <<STUB
#!/usr/bin/env bash
if [[ " \$* " == *" --marketplace "* ]]; then
  n=\$(( \$(cat "$case_dir/reads" 2>/dev/null || echo 0) + 1 ))
  echo "\$n" >"$case_dir/reads"
  if (( n == 3 )); then
    echo "ERROR: stub read failure" >&2
    exit 3
  fi
fi
exec bash "$SCRIPT_DIR/fleet-state.sh" "\$@"
STUB
  : >"$case_dir/claude.log"
  EXTRA_ENV=(SYNC_RUN_FLEET_STATE="$case_dir/stubs/fleet-state.sh" SYNC_FLEET_STATE_STORE_MARGIN_S=999999)
  out=$(run_sync "$case_dir" --marketplace market1 --journal-root "$case_dir/journal")
  assert_contains "failed mid read: reported as an error" \
    "$(jq -r '.marketplaces[0].errors | join(" | ")' <<<"$out")" "mid fleet-state read failed (exit 3)"
  assert_steps_ran "failed mid read" "$out" sync "user_sweep pre_install_read install_enable cache_content_check post_read"
  assert_eq "failed mid read: no user-scope update ran after the stop" "0" "$(grep -c 'plugin update' "$case_dir/claude.log")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market2 gamma 0.1.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {
      "alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}],
      "gamma@market2": [{"scope": "user", "installPath": "z", "version": "0.1.0"}]
    }
  }'
  write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m1\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m2\"}, \"installLocation\": \"$case_dir/mkt2\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}
  }"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "gamma@market2": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_REFRESH_FAIL_MP=market1)
  out=$(run_sync "$case_dir" --all --journal-root "$case_dir/journal")
  rc=$?
  assert_exit "--all: exit 0 despite a per-marketplace failure" 0 "$rc"
  assert_eq "--all: both marketplaces are in the digest" "2" "$(jq -r '.marketplaces | length' <<<"$out")"
  assert_contains "--all: the failing marketplace names its failure inline" \
    "$(jq -r '.marketplaces[] | select(.name == "market1") | .errors | join(" | ")' <<<"$out")" \
    "marketplace refresh failed"
  assert_eq "--all: its install/enable maintenance is deferred, not silently skipped" "true" \
    "$(jq -r '.marketplaces[] | select(.name == "market1") | .install_enable_deferred' <<<"$out")"
  assert_eq "--all: the other marketplace still refreshed" "0" \
    "$(jq -r '.marketplaces[] | select(.name == "market2") | .refresh.rc' <<<"$out")"
  assert_eq "--all: the checker ran once per marketplace" "2" "$(wc -l <"$case_dir/cc.log" | tr -d ' ')"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market2 gamma 0.1.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {
      "alpha@market1": [{"scope": "user", "installPath": "a", "version": "0.1.0"}],
      "gamma@market2": [{"scope": "user", "installPath": "g", "version": "0.1.0"}]
    }
  }'
  write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m1\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": false, \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m2\"}, \"installLocation\": \"$case_dir/mkt2\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}
  }"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "gamma@market2": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_NOOP_ID=alpha@market1)
  out=$(run_sync "$case_dir" --all --journal-root "$case_dir/journal")
  assert_exit "autoUpdate: exit 0" 0 $?
  assert_eq "autoUpdate: a literal false in the marketplace record is false in the digest, not null" "false" \
    "$(jq -c '.marketplaces[] | select(.name == "market1") | .auto_update' <<<"$out")"
  assert_eq "autoUpdate: a literal true is true" "true" \
    "$(jq -c '.marketplaces[] | select(.name == "market2") | .auto_update' <<<"$out")"
  assert_eq "autoUpdate: neither marketplace is reported as unreadable" "0" \
    "$(jq -r '[.marketplaces[] | select(.auto_update == null)] | length' <<<"$out")"
}

case_noop_and_self_update() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market1 delta 0.1.0
  ppath=$(norm_path "$case_dir")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"y\", \"version\": \"0.1.0\"}],
      \"delta@market1\": [{\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"d\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "delta", "source": "delta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {}}'
  setup_case "$case_dir"
  for n in 01 02 03 04 05 06 07 08 09 10 11 12 13 14 15 16 17 18 19 20 21; do
    mkdir -p "$case_dir/journal/20200101T0000${n}Z.abc${n}x"
  done
  mkdir -p "$case_dir/journal/notes"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=delta@market1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "journal retention: the newest 20 run directories are kept" "20" \
    "$(find "$case_dir/journal" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*T*Z.*' | wc -l | tr -d ' ')"
  assert_eq "journal retention: the two oldest are removed" "absent absent" \
    "$([[ -e "$case_dir/journal/20200101T000001Z.abc01x" ]] && echo present || echo absent) $([[ -e "$case_dir/journal/20200101T000002Z.abc02x" ]] && echo present || echo absent)"
  assert_eq "journal retention: this run's directory and the next oldest stay" "present present" \
    "$([[ -d "$(jq -r '.run_dir' <<<"$out")" ]] && echo present || echo absent) $([[ -d "$case_dir/journal/20200101T000003Z.abc03x" ]] && echo present || echo absent)"
  assert_eq "journal retention: a directory of another shape stays" "present" \
    "$([[ -d "$case_dir/journal/notes" ]] && echo present || echo absent)"
  assert_eq "no-op update: the in-repo sweep called the CLI for the record" "1" \
    "$(grep -c 'plugin update delta@market1' "$case_dir/claude.log")"
  assert_eq "no-op update: an already-current id is NOT an updated row" "0" \
    "$(jq -r '.marketplaces[0].in_repo.updated | length' <<<"$out")"
  assert_eq "no-op update: and is not a downgrade either" "0" \
    "$(jq -r '.marketplaces[0].downgraded | length' <<<"$out")"
  assert_eq "report inputs: the marketplace's autoUpdate rides the digest as a boolean" "false" \
    "$(jq -c '.marketplaces[0].auto_update' <<<"$out")"
  assert_eq "report inputs: the stale-project-record count rides the digest" "0" \
    "$(jq -r '.marketplaces[0].stale_project_records.total' <<<"$out")"
  zero_list=absent
  [[ -e "$(jq -r '.run_dir' <<<"$out")/stale-project-records.market1.json" ]] && zero_list=present
  assert_eq "report inputs: no stale records means no list file is written" "null absent" \
    "$(jq -r '.marketplaces[0].stale_project_records.list_file' <<<"$out") $zero_list"
  assert_eq "report inputs: the in-repo record count rides the digest" "1" \
    "$(jq -r '.marketplaces[0].in_repo_records' <<<"$out")"
  assert_eq "report inputs: and names the id" "delta@market1" \
    "$(jq -r '.marketplaces[0].in_repo_ids[0]' <<<"$out")"
  assert_eq "report inputs: with nothing updated in it" "0" \
    "$(jq -r '.marketplaces[0].in_repo.updated | length' <<<"$out")"
  assert_eq "enable gap: the user-scope id is enabled" "1" \
    "$(grep -c 'plugin enable alpha@market1 -s user' "$case_dir/claude.log")"
  assert_eq "enable gap: no project-scope enable is ever issued" "0" \
    "$(grep -c 'plugin enable .* -s project' "$case_dir/claude.log")"
  assert_eq "enable gap: the project-scope row is reported with its path" "$ppath" \
    "$(jq -r '.marketplaces[0].project_enable_rows[0].project_path' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  ppath=$(norm_path "$case_dir")
  sibling=$(norm_path "$case_dir/sibling-worktree")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"project\", \"projectPath\": \"$sibling\", \"installPath\": \"s\", \"version\": \"0.1.5\"},
        {\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"a\", \"version\": \"0.1.0\"}
      ]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "sibling worktree: the old version is the run's own record, not the first in file order" "0.1.0" \
    "$(jq -r '.marketplaces[0].in_repo.updated[0].old' <<<"$out")"

  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"project\", \"projectPath\": \"$sibling\", \"installPath\": \"s\", \"version\": \"0.1.5\"},
        {\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"a\", \"version\": \"0.1.0\"}
      ]
    }
  }"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0 CLAUDE_STUB_MISFIRE_PATH="$sibling")
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal2")
  assert_eq "misfire: a move of another project's record is not an updated row" "0" \
    "$(jq -r '.marketplaces[0].in_repo.updated | length' <<<"$out")"
  assert_eq "misfire: it is reported as its own failed row" "alpha@market1" \
    "$(jq -r '.marketplaces[0].in_repo.failed[0].id' <<<"$out")"
  assert_contains "misfire: the reason names the sibling worktree's path" \
    "$(jq -r '.marketplaces[0].in_repo.failed[0].reason' <<<"$out")" "updated \"$sibling\" instead"
  out2=$(run_sync "$case_dir" --only-install '' --run-dir "$(jq -r '.run_dir' <<<"$out")")
  assert_eq "misfire, re-entry: the restored failed row is kept" "alpha@market1" \
    "$(jq -r '.marketplaces[0].in_repo.failed | map(.id) | join(" ")' <<<"$out2")"
  assert_eq "misfire, re-entry: the id is not also updated" "0" \
    "$(jq -r '[.marketplaces[0].in_repo.updated[] | select(.id == "alpha@market1")] | length' <<<"$out2")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  catalog_plugin "$case_dir" market1 beta 0.2.0
  ppath=$(norm_path "$case_dir")
  printf 'gitdir: %s/main/.git/worktrees/wt\n' "$case_dir" >"$case_dir/.git"
  mkdir -p "$case_dir/main/.git/worktrees/wt"
  printf '../..\n' >"$case_dir/main/.git/worktrees/wt/commondir"
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"a\", \"version\": \"0.1.0\"}
      ],
      \"beta@market1\": [
        {\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"b\", \"version\": \"0.2.0\"}
      ]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID="alpha@market1")
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "no-op update: a lagging record is a failed row" "alpha@market1" \
    "$(jq -r '.marketplaces[0].in_repo.failed[0].id' <<<"$out")"
  assert_eq "no-op update: it is not an updated row" "0" \
    "$(jq -r '[.marketplaces[0].in_repo.updated[] | select(.id == "alpha@market1")] | length' <<<"$out")"
  assert_contains "no-op update: the reason names the record's version and the catalog's" \
    "$(jq -r '.marketplaces[0].in_repo.failed[0].reason' <<<"$out")" "still at 0.1.0 and the catalog reads 0.2.0"
  assert_contains "no-op update: a linked worktree carries the uninstall label" \
    "$(jq -r '.marketplaces[0].in_repo.failed[0].reason' <<<"$out")" "update ineffective, uninstall clears it"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID="beta@market1")
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal2")
  assert_eq "no-op update: a record already at the catalog is not a failure" "0" \
    "$(jq -r '[.marketplaces[0].in_repo.failed[] | select(.id == "beta@market1")] | length' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 delta 0.2.0
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market1 beta 0.1.0
  ppath=$(norm_path "$case_dir")
  gone_a=$(norm_path "$case_dir/gone-a")
  gone_b=$(norm_path "$case_dir/gone-b")
  mkdir -p "$case_dir/self/.claude-plugin"
  write "$case_dir/self/.claude-plugin/plugin.json" '{"name":"delta","version":"0.1.0"}'
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"delta@market1\": [{\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"d\", \"version\": \"0.1.0\"}],
      \"alpha@market1\": [
        {\"scope\": \"project\", \"projectPath\": \"$gone_a\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$gone_a\", \"installPath\": \"a\", \"version\": \"0.1.0\"}
      ],
      \"beta@market1\": [{\"scope\": \"project\", \"projectPath\": \"$gone_b\", \"installPath\": \"b\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "delta", "source": "delta"}, {"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"delta@market1": true, "alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_PLUGIN_ROOT="$case_dir/self" CLAUDE_STUB_NEW_VERSION=0.2.0)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "self-update: the in-repo record moved" "delta@market1" \
    "$(jq -r '.marketplaces[0].in_repo.updated[0].id' <<<"$out")"
  assert_eq "self-update: an in-repo move of this plugin is a self-update" "true" \
    "$(jq -r '.marketplaces[0].self_updated' <<<"$out")"
  assert_eq "stale project records: the total counts records, not paths" "3" \
    "$(jq -r '.marketplaces[0].stale_project_records.total' <<<"$out")"
  assert_eq "stale project records: the digest counts distinct paths" "2" \
    "$(jq -r '.marketplaces[0].stale_project_records.paths' <<<"$out")"
  stale_list=$(jq -r '.marketplaces[0].stale_project_records.list_file' <<<"$out")
  assert_eq "stale project records: one list row per distinct path" "2" "$(jq -r 'length' "$stale_list" 2>/dev/null)"
  assert_eq "stale project records: each row carries its own count" "2" \
    "$(jq -r --arg p "$gone_a" 'first(.[] | select(.path == $p) | .count)' "$stale_list" 2>/dev/null)"
  assert_eq "stale project records: and the single-record path reads 1" "1" \
    "$(jq -r --arg p "$gone_b" 'first(.[] | select(.path == $p) | .count)' "$stale_list" 2>/dev/null)"
  assert_eq "stale project records: they are not counted as in-repo records" "1" \
    "$(jq -r '.marketplaces[0].in_repo_records' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {
      "alpha@market1": [
        {"scope": "user", "installPath": "a", "version": "0.1.0"},
        {"scope": "project", "projectPath": "/mnt/c/Users/someone", "installPath": "a", "version": "0.1.0"}
      ]
    }
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "user-home record: the sweep moved the user-scope record" "alpha@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].id // empty' <<<"$out")"
  assert_eq "user-home record: the skew it leaves is not an actionable divergence" "0" \
    "$(jq -r '.marketplaces[0].divergences.post' <<<"$out")"
  assert_eq "user-home record: the digest counts the record" "1" \
    "$(jq -r '.marketplaces[0].user_home_records.total' <<<"$out")"
  assert_eq "user-home record: and names its path" "/mnt/c/Users/someone" \
    "$(jq -r '.marketplaces[0].user_home_records.paths[0]' <<<"$out")"
}

case_timings() {
  EXTRA_ENV=()
  needs_policy=none
  REAL_DATE=$(command -v date)
  write_date_stub() {
    local case_dir="$1" n_output="$2"
    write "$case_dir/stubs/date" "#!/usr/bin/env bash
  case \"\$*\" in
  *%N*) echo \"$n_output\" ;;
  *) exec \"$REAL_DATE\" \"\$@\" ;;
  esac
  "
    chmod +x "$case_dir/stubs/date"
  }
  assert_timings_shape() {
    local label="$1" digest="$2" t
    t=$(jq -c '.marketplaces[0].timings' <<<"$digest")
    assert_eq "$label: the timings object carries a key per step-table row, in its order, then the remainder and resolution" \
      "$(step_names) unattributed total resolution" "$(jq -r 'keys_unsorted | join(" ")' <<<"$t")"
    assert_eq "$label: every non-null timing is a non-negative number" "true" \
      "$(jq -r 'del(.resolution) | [.[] | select(. != null)] | all(type == "number" and . >= 0)' <<<"$t")"
    assert_eq "$label: the total is at least the sum of the steps" "true" \
      "$(jq -r --slurpfile s "$STEPS_TABLE" '. as $t | [$s[0][].name | $t[.]]
          | map(select(. != null)) | (add // 0) <= $t.total' <<<"$t")"
    assert_eq "$label: the steps plus unattributed sum to the marketplace total" "true" \
      "$(jq -r --slurpfile s "$STEPS_TABLE" '. as $t | [($s[0][].name | $t[.]), .unattributed]
          | map(select(. != null)) | (add // 0) - $t.total | . < 0.0015 and . > -0.0015' <<<"$t")"
    assert_eq "$label: the post-read work is a named step" "number" "$(jq -r '.finalize | type' <<<"$t")"
    assert_eq "$label: the pre-install read is a named step" "number" "$(jq -r '.pre_install_read | type' <<<"$t")"
    assert_eq "$label: the run is timed at top level with the same clock" "true" \
      "$(jq -r '(.timings.total | type == "number") and .timings.total >= .marketplaces[0].timings.total
          and .timings.resolution == .marketplaces[0].timings.resolution' <<<"$digest")"
    assert_eq "$label: the marketplace totals plus outside_marketplaces sum to the run total" "true" \
      "$(jq -r '(0.0015 * ((.marketplaces | length) + 1)) as $tol
          | ([.marketplaces[].timings.total] | add) + .timings.outside_marketplaces - .timings.total
          | . < $tol and . > -$tol' <<<"$digest")"
  }
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.2.0)
  wall_s=${EPOCHREALTIME:-0}
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "timings: exit 0" 0 $?
  wall_e=${EPOCHREALTIME:-0}
  assert_timings_shape "timings" "$out"
  assert_contains "timings: the resolution names a rung of the ladder" \
    " microseconds nanoseconds seconds " " $(jq -r '.marketplaces[0].timings.resolution' <<<"$out") "
  assert_eq "timings: the sync steps that ran are all timed" "number number number number number number" \
    "$(jq -r '.marketplaces[0].timings | [.pre_refresh_read, .marketplace_update, .in_repo_update, .user_sweep, .cache_content_check, .post_read] | map(type) | join(" ")' <<<"$out")"
  assert_eq "timings: an already-current install and enable set leaves install_enable null" "null" \
    "$(jq -c '.marketplaces[0].timings.install_enable' <<<"$out")"
  assert_steps_ran "timings" "$out" sync install_enable
  assert_eq "timings: cli counts the refresh and the one update, timed within the block" "2 true" \
    "$(jq -r '.marketplaces[0] | "\(.cli.calls) \(.cli.seconds >= 0 and .cli.seconds <= .timings.total)"' <<<"$out")"
  assert_eq "timings: the journal times each call on the line after its output" "2" \
    "$(grep -cE '^# elapsed [0-9]+\.[0-9]{3}s, exit 0$' "$(jq -r '.run_dir' <<<"$out")/journal.log")"
  if [[ -n "${EPOCHREALTIME:-}" ]]; then
    assert_eq "timings: the run total stops short of the whole invocation (it excludes the digest assembly)" "true" \
      "$(jq -rn --arg ws "$wall_s" --arg we "$wall_e" --argjson total "$(jq '.timings.total' <<<"$out")" \
        '$total < (($we | tonumber) - ($ws | tonumber))')"
    assert_eq "timings: a bash with EPOCHREALTIME reports microseconds" "microseconds" \
      "$(jq -r '.marketplaces[0].timings.resolution' <<<"$out")"
  fi

  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir2"/
  : >"$case_dir2/claude.log"
  : >"$case_dir2/cc.log"
  : >"$case_dir2/normalize.log"
  write "$case_dir2/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir2/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write_date_stub "$case_dir2" "1700000000.N"
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.2.0 SYNC_RUN_NO_EPOCHREALTIME=1)
  out=$(run_sync "$case_dir2" --marketplace market1 --install-new none --journal-root "$case_dir2/journal")
  assert_exit "literal-N date: exit 0" 0 $?
  assert_eq "literal-N date: the run falls back to whole seconds and says so" "seconds" \
    "$(jq -r '.marketplaces[0].timings.resolution' <<<"$out")"
  assert_timings_shape "literal-N date" "$out"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir3=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir3"/
  : >"$case_dir3/claude.log"
  : >"$case_dir3/cc.log"
  : >"$case_dir3/normalize.log"
  write "$case_dir3/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir3/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  if [[ "$("$REAL_DATE" +%s.%N 2>/dev/null)" =~ ^[0-9]+\.[0-9]+$ ]]; then
    expected_rung="nanoseconds"
  else
    expected_rung="seconds"
  fi
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.2.0 SYNC_RUN_NO_EPOCHREALTIME=1)
  out=$(run_sync "$case_dir3" --marketplace market1 --install-new none --journal-root "$case_dir3/journal")
  assert_exit "date rung: exit 0" 0 $?
  assert_eq "date rung: without EPOCHREALTIME the run reports the date rung the host has" "$expected_rung" \
    "$(jq -r '.marketplaces[0].timings.resolution' <<<"$out")"
  assert_timings_shape "date rung" "$out"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  mkdir -p "$case_dir/self/.claude-plugin"
  write "$case_dir/self/.claude-plugin/plugin.json" '{"name":"alpha","version":"0.1.0"}'
  self_root=$(norm_path "$case_dir/self")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {\"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$self_root\", \"version\": \"0.1.0\"}]}
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  write "$case_dir/stubs/slow-fleet-state.sh" "#!/usr/bin/env bash
  if [[ \$# -eq 0 ]]; then sleep 1; fi
  exec bash \"$SCRIPT_DIR/fleet-state.sh\" \"\$@\"
  "
  chmod +x "$case_dir/stubs/slow-fleet-state.sh"
  EXTRA_ENV=(CLAUDE_PLUGIN_ROOT="$case_dir/self" SYNC_RUN_FLEET_STATE="$case_dir/stubs/slow-fleet-state.sh"
    CLAUDE_STUB_NEW_VERSION=0.2.0)
  out=$(run_sync "$case_dir" --install-new none --journal-root "$case_dir/journal")
  assert_exit "default path: exit 0" 0 $?
  assert_eq "default path: the default marketplace resolved" "market1" "$(jq -r '.marketplaces[0].name' <<<"$out")"
  assert_eq "default path: the resolving read is timed as pre_refresh_read" "true" \
    "$(jq -r '.marketplaces[0].timings.pre_refresh_read >= 1' <<<"$out")"
  assert_timings_shape "default path" "$out"
}

case_render_core() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "render clean: exit 0" 0 "$REPORT_RC"
  assert_eq "render clean: stdout still opens with the digest line" "market1" \
    "$(jq -r '.marketplaces[0].name' <<<"$REPORT_DIGEST")"
  assert_golden "render clean: the report matches the golden" clean-current.txt "$REPORT_TEXT"
  assert_eq "render clean: the digest's verdict is the clean result, its block current with nothing pending" \
    "clean 0 current 0" \
    "$(jq -r '"\(.verdict.result) \(.verdict.action_count) \(.marketplaces[0].verdict | "\(.status) \(.pending)")"' <<<"$REPORT_DIGEST")"
  contract_keys() {
    jq -r --slurpfile c "$SCRIPT_DIR/digest-contract.json" -n --argjson d "$1" '
      def diff($a; $b): ($a | keys) - ($b | keys);
      "run extra: \(diff($d; $c[0].run)) missing: \(diff($c[0].run; $d))",
      "run verdict extra: \(diff($d.verdict; $c[0].run.verdict)) missing: \(diff($c[0].run.verdict; $d.verdict))",
      ($d.marketplaces[] | "block extra: \(diff(.; $c[0].marketplace)) missing: \(diff($c[0].marketplace; .))",
        "block verdict extra: \(diff(.verdict; $c[0].marketplace.verdict)) missing: \(diff($c[0].marketplace.verdict; .verdict))")' |
      tr -d '\r'
  }
  contract_clean=$'run extra: [] missing: []\nrun verdict extra: [] missing: []\nblock extra: [] missing: []\nblock verdict extra: [] missing: []'
  assert_eq "digest contract: a sync run's run, block and verdict keys are the contract's, both ways" \
    "$contract_clean" "$(contract_keys "$REPORT_DIGEST")"
  assert_eq "digest version: a sync run's digest is version 1" "1" "$(jq -r '.digest_version' <<<"$REPORT_DIGEST")"
  assert_eq "digest contract: an audit run's run, block and verdict keys are the contract's, both ways" \
    "$contract_clean" \
    "$(contract_keys "$(run_sync "$case_dir" --marketplace market1 --audit --install-new none | head -n 1)")"
  assert_eq "render: report.txt is written into the run directory on every run" "true" \
    "$([[ -s "$(jq -r '.run_dir' <<<"$REPORT_DIGEST")/report.txt" ]] && echo true || echo false)"
  assert_eq "render: report.txt is the same render the flag printed" "$REPORT_TEXT" \
    "$(normalize_report "$(jq -r '.run_dir' <<<"$REPORT_DIGEST")" "$case_dir" <"$(jq -r '.run_dir' <<<"$REPORT_DIGEST")/report.txt")"
  assert_eq "render: a run without --render prints only the digest line" "1" \
    "$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" | wc -l | tr -d ' ')"
  # shellcheck disable=SC2016  # the literal placeholder token is the thing searched for
  assert_eq "render: the renderer carries no user_config placeholder token" "0" \
    "$(grep -c -F '${user_config' "$SCRIPT_DIR/render-report.jq")"
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --render)
  run_footer=$(printf '%s\n' "$out" | sed -n '/^Run$/,/^$/p')
  assert_eq "render: the Run footer times the block, its slowest step and the rest of it" "3" \
    "$(grep -c -E '^  (marketplace block: +[0-9.]+s|slowest step: +[a-z_]+ [0-9.]+s|outside the steps: +[0-9.]+s)$' <<<"$run_footer")"
  assert_eq "render: the Run footer times the run, the part outside the blocks, and names the clock" "3" \
    "$(grep -c -E '^  (total: +[0-9.]+s|outside the blocks: +[0-9.]+s|clock resolution: +(microseconds|nanoseconds|seconds))$' <<<"$run_footer")"
  assert_eq "render: a block on the run's clock names no clock of its own" "1" "$(grep -c 'clock resolution' <<<"$run_footer")"
  assert_eq "render: a clean run opens with its verdict" "Result: clean, nothing changed and nothing under Action needed" \
    "$(printf '%s\n' "$out" | sed -n 3p)"
  assert_eq "reload: a clean run's verdict needs no reload and its report prints no reload line" "false 0" \
    "$(jq -r '.verdict.reload' <<<"$(head -n 1 <<<"$out")") $(grep -c '/reload-plugins' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.5.0 false
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "render withheld: exit 0" 0 "$REPORT_RC"
  assert_golden "render withheld: the report matches the golden" withheld-downgrade.txt "$REPORT_TEXT"
  assert_eq "reload: a withheld downgrade loads nothing new, so no reload line" "false 0" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 false
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
    --quiet-auto-update other,market1
  assert_exit "quiet autoUpdate: exit 0" 0 "$REPORT_RC"
  assert_golden "quiet autoUpdate: the report matches the golden" auto-update-off-quiet.txt "$REPORT_TEXT"
  assert_eq "quiet autoUpdate: the digest carries the names" '["other","market1"]' \
    "$(jq -c '.quiet_auto_update' <<<"$REPORT_DIGEST")"
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
    --quiet-auto-update other
  assert_contains "quiet autoUpdate: another marketplace's name leaves the suggestion" "$REPORT_TEXT" \
    $'  autoUpdate:   off\n    remedy: enable autoUpdate so the catalog refreshes automatically'
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_contains "quiet autoUpdate: unset, the suggestion shows" "$REPORT_TEXT" \
    $'  autoUpdate:   off\n    remedy: enable autoUpdate so the catalog refreshes automatically'
  assert_eq "quiet autoUpdate: unset, the digest carries an empty list" "[]" \
    "$(jq -c '.quiet_auto_update' <<<"$REPORT_DIGEST")"
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
    --quiet-auto-update market1)
  out=$(run_sync "$case_dir" --only-install "" --run-dir "$(head -n 1 <<<"$out" | jq -r '.run_dir')" --render)
  assert_eq "quiet autoUpdate: the re-entry keeps the silenced slot" "off|0" \
    "$(row_value "$out" autoUpdate)|$(grep -c 'remedy: enable autoUpdate' <<<"$out")"
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
    --source-pull sometimes
  assert_eq "source pull policy: an invalid value runs as ask and is named" '["ask","sometimes"]' \
    "$(jq -c '[.source_pull, .source_pull_invalid]' <<<"$REPORT_DIGEST")"
  assert_contains "source pull policy: the invalid value renders under Action needed" "$REPORT_TEXT" \
    $'directory_source_pull value "sometimes" is not ask or never\n    this run used ask'

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  catalog_plugin "$case_dir" market1 zeta 0.2.0
  mkdir -p "$case_dir/self/.claude-plugin"
  write "$case_dir/self/.claude-plugin/plugin.json" '{"name":"zeta","version":"0.1.0"}'
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}],
      \"zeta@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/zeta\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "zeta", "source": "zeta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "zeta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_PLUGIN_ROOT="$case_dir/self" CLAUDE_STUB_NEW_VERSION=0.2.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "render self-update: exit 0" 0 "$REPORT_RC"
  assert_eq "render self-update: this plugin's row is not the first update" "alpha@market1" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0].id' <<<"$REPORT_DIGEST")"
  assert_eq "render self-update: the digest names this plugin's own row" \
    '{"id":"zeta@market1","scope":"user","old":"0.1.0","new":"0.2.0"}' \
    "$(jq -c '.marketplaces[0].self_update' <<<"$REPORT_DIGEST")"
  assert_golden "render self-update: the note names this plugin" self-update-not-first.txt "$REPORT_TEXT"
  assert_eq "reload: a run that updated plugins needs a reload" "true true" \
    "$(jq -r '"\(.verdict.reload) \(.marketplaces[0].verdict.reload)"' <<<"$REPORT_DIGEST")"
  assert_eq "reload: a changed run's report ends with the bare reload, then --force only on a warning" \
    $'Reload: run /reload-plugins to load these changes into this session\n  if it warns, rerun it as /reload-plugins --force' \
    "$(tail -n 2 <<<"$REPORT_TEXT")"
}

case_json_text_and_moved() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0 CC_STUB_CLEAN=1 CLAUDE_STUB_REWORD=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "json result: exit 0" 0 $?
  assert_eq "json result: the update is the CLI's call, as --json" "plugin update alpha@market1 -s user --json" \
    "$(grep 'plugin update' "$case_dir/claude.log")"
  assert_eq "json result: updateOutcome updated is an updated row at newVersion" "alpha@market1 0.1.0 0.2.0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0] | "\(.id) \(.old) \(.new)"' <<<"$out")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_CONCURRENT_IDS=alpha@market1 CLAUDE_STUB_CONCURRENT_VERSION=0.2.0 CC_STUB_CLEAN=1 CLAUDE_STUB_REWORD=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "json result: up_to_date for an id that moved is a moved-during-run row" \
    '[{"id":"alpha@market1","scope":"user","kind":"user_sweep","old":"0.1.0","new":"0.2.0","direction":"forward"}]' \
    "$(jq -c '.marketplaces[0].moved_during_run' <<<"$out")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0 CC_STUB_CLEAN=1 CLAUDE_STUB_TEXT=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "text result: the update line still yields an updated row" "alpha@market1 0.1.0 0.2.0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated[0] | "\(.id) \(.old) \(.new)"' <<<"$out")"

  stub_line() {
    local -a vars=()
    while [[ "$1" != -- ]]; do
      vars+=("$1")
      shift
    done
    shift
    env CLAUDE_STUB_LOG="$case_dir/claude.log" CLAUDE_STUB_INSTALLED_JSON="$case_dir/installed_plugins.json" \
      "${vars[@]}" bash "$case_dir/stubs/claude" "$@" </dev/null 2>/dev/null | tail -n 1
  }
  recorded_shape() {
    jq -c --arg p "$1" 'select(.probe == $p) | .result | [(keys | sort), .updateOutcome]' "$SCRIPT_DIR/fixtures/cli-json-results.jsonl"
  }
  stub_shape() { jq -c '[(keys | sort), .updateOutcome]' <<<"$1"; }
  assert_eq "recorded shape: an applied update" "$(recorded_shape update-bump)" \
    "$(stub_shape "$(stub_line CLAUDE_STUB_NEW_VERSION=0.3.0 -- plugin update alpha@market1 -s user --json)")"
  assert_eq "recorded shape: an up-to-date update" "$(recorded_shape update-noop)" \
    "$(stub_shape "$(stub_line CLAUDE_STUB_NOOP_ID=alpha@market1 -- plugin update alpha@market1 -s user --json)")"
  assert_eq "recorded shape: a failed update" "$(recorded_shape update-missing)" \
    "$(stub_shape "$(stub_line CLAUDE_STUB_UPDATE_FAIL_ID=alpha@market1 -- plugin update alpha@market1 -s user --json)")"
  assert_eq "recorded shape: an install" "$(recorded_shape install)" \
    "$(stub_shape "$(stub_line -- plugin install beta@market1 -s user --json)")"
  assert_eq "recorded shape: an install that left options unset" "$(recorded_shape install-unset-count)" \
    "$(stub_shape "$(stub_line CLAUDE_STUB_INSTALL_UNSET_COUNT=2 -- plugin install beta@market1 -s user --json)")"
  assert_eq "recorded shape: a failed install" "$(recorded_shape install-missing)" \
    "$(stub_shape "$(stub_line CLAUDE_STUB_INSTALL_FAIL_ID=beta@market1 -- plugin install beta@market1 -s user --json)")"
  assert_contains "recorded shape: the disabled-by-default sentence the stub copies" \
    "$(jq -r 'select(.probe == "install-defaultdisabled") | .result.message' "$SCRIPT_DIR/fixtures/cli-json-results.jsonl")" \
    "This plugin is disabled by default"
  assert_contains "recorded shape: the unset-options sentence the stub copies" \
    "$(jq -r 'select(.probe == "install") | .result.message' "$SCRIPT_DIR/fixtures/cli-json-results.jsonl")" \
    "2 userConfig options not yet set (1 required)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_CONCURRENT_IDS=alpha@market1 CLAUDE_STUB_CONCURRENT_VERSION=0.2.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "moved during run: exit 0" 0 $?
  assert_eq "moved during run: the id is a moved row with old to new" \
    '[{"id":"alpha@market1","scope":"user","kind":"user_sweep","old":"0.1.0","new":"0.2.0","direction":"forward"}]' \
    "$(jq -c '.marketplaces[0].moved_during_run' <<<"$out")"
  assert_eq "moved during run: it is not an updated row" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"
  assert_eq "moved during run: it is not counted as unverified" "0" \
    "$(jq -r '.marketplaces[0].noop_unverified' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "true noop: exit 0" 0 $?
  assert_eq "true noop: a printed version equal to the old one makes no row" "0" \
    "$(jq -r '.marketplaces[0].moved_during_run | length' <<<"$out")"
  assert_eq "true noop: and nothing is unverified" "0" \
    "$(jq -r '.marketplaces[0].noop_unverified' <<<"$out")"
  assert_eq "true noop: and nothing is updated" "0" \
    "$(jq -r '.marketplaces[0].user_sweep.updated | length' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.2.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_CONCURRENT_IDS=alpha@market1 CLAUDE_STUB_CONCURRENT_VERSION=0.1.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "moved backward: exit 0" 0 "$REPORT_RC"
  assert_eq "moved backward: the downgraded row carries the concurrent flag" \
    '[{"id":"alpha@market1","scope":"user","old":"0.2.0","new":"0.1.0","concurrent":true}]' \
    "$(jq -c '.marketplaces[0].downgraded' <<<"$REPORT_DIGEST")"
  assert_contains "moved backward: the report qualifies the downgrade" "$REPORT_TEXT" \
    "  - alpha@market1 (user): 0.2.0 -> 0.1.0 (moved during this run)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.2.0 0.1.0 true
  # shellcheck disable=SC2016  # the stub body is literal script text, expanded when the stub runs
  write "$case_dir/stubs/claude-unreadable" '#!/usr/bin/env bash
  if [[ "${1:-} ${2:-}" == "plugin update" ]]; then
    echo "alpha is already at the latest version (0.2.0)."
    # The id leaves the install records after the call, so the post read has no version.
    printf %s "{\"version\":1,\"plugins\":{}}" >"$CLAUDE_STUB_INSTALLED_JSON"
    exit 0
  fi
  exec "$(dirname "$0")/claude" "$@"
  '
  chmod +x "$case_dir/stubs/claude-unreadable"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" SYNC_RUN_CLAUDE_BIN="$case_dir/stubs/claude-unreadable" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "unverified noop: exit 0" 0 $?
  assert_eq "unverified noop: no moved row is invented" "0" \
    "$(jq -r '.marketplaces[0].moved_during_run | length' <<<"$out")"
  assert_eq "unverified noop: the id is counted as unverified" "1" \
    "$(jq -r '.marketplaces[0].noop_unverified' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 zeta 0.2.0
  mkdir -p "$case_dir/self/.claude-plugin" "$case_dir/other"
  write "$case_dir/self/.claude-plugin/plugin.json" '{"name":"zeta","version":"0.1.0"}'
  other=$(norm_path "$case_dir/other")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$other\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}],
      \"beta@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/beta\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$other\", \"installPath\": \"$case_dir/cache/beta\", \"version\": \"0.1.0\"}],
      \"zeta@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/zeta\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}, {"name": "zeta", "source": "zeta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true, "zeta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_PLUGIN_ROOT="$case_dir/self" CLAUDE_STUB_NEW_VERSION=0.2.0
    CLAUDE_STUB_CONCURRENT_IDS="alpha@market1 zeta@market1" CLAUDE_STUB_CONCURRENT_VERSION=0.2.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "moved self: exit 0" 0 "$REPORT_RC"
  assert_eq "moved self: the flag is set" "true" "$(jq -r '.marketplaces[0].self_updated' <<<"$REPORT_DIGEST")"
  assert_eq "moved self: the digest names this plugin's own row" \
    '{"id":"zeta@market1","scope":"user","old":"0.1.0","new":"0.2.0"}' \
    "$(jq -c '.marketplaces[0].self_update' <<<"$REPORT_DIGEST")"
  assert_eq "moved self: the divergence split credits concurrent and sweep separately" \
    '{"in_repo":0,"user_sweep":1,"concurrent":1}' \
    "$(jq -c '.marketplaces[0].divergences.new_by_interval' <<<"$REPORT_DIGEST")"
  div_file=$(jq -r '.marketplaces[0].divergences.records_file' <<<"$REPORT_DIGEST")
  assert_eq "moved self: the digest counts the diverging records and does not carry them" "false 2" \
    "$(jq -r '.marketplaces[0].divergences | "\(has("records")) \(.record_count)"' <<<"$REPORT_DIGEST")"
  assert_eq "moved self: the records file sits in the run directory" \
    "$(jq -r '.run_dir' <<<"$REPORT_DIGEST")/divergences.market1.json" "$div_file"
  assert_eq "moved self: the records file names every diverging id" '["alpha@market1","beta@market1"]' \
    "$(jq -c '[.records[].id] | unique' "$div_file" 2>/dev/null)"
  assert_golden "render moved during run: moved rows, self-update note and the split's own cause" moved-during-run.txt "$REPORT_TEXT"
}

case_render_stale_and_reentry() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 delta 0.2.0
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  catalog_plugin "$case_dir" market1 beta 0.1.0
  ppath=$(norm_path "$case_dir")
  gone_a=$(norm_path "$case_dir/gone-a")
  gone_b=$(norm_path "$case_dir/gone-b")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"delta@market1\": [{\"scope\": \"project\", \"projectPath\": \"$ppath\", \"installPath\": \"d\", \"version\": \"0.1.0\"}],
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$gone_a\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$gone_a\", \"installPath\": \"a\", \"version\": \"0.1.0\"}
      ],
      \"beta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$gone_b\", \"installPath\": \"b\", \"version\": \"0.1.0\"}
      ]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "delta", "source": "delta"}, {"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"delta@market1": true, "alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.2.0 CLAUDE_STUB_NOOP_ID=alpha@market1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "render stale+cache: exit 0" 0 "$REPORT_RC"
  assert_golden "render stale+cache: the report matches the golden" stale-records-cache-content.txt "$REPORT_TEXT"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  stale_rows=""
  stale_row() { stale_rows+=",{\"scope\": \"$1\", \"projectPath\": \"$(norm_path "$case_dir/$2")\", \"installPath\": \"a\", \"version\": \"0.1.0\"}"; }
  for leaf in x y z; do stale_row project "g01/$leaf" && stale_row local "g01/$leaf"; done
  for n in 1 2 3 4; do stale_row project "a/b$n/x"; done
  stale_row project c/x && stale_row project d/x
  write "$case_dir/installed_plugins.json" "{\"version\": 1, \"plugins\": {\"alpha@market1\": [
    {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"}$stale_rows]}}"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  stale_run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  stale_section=$(printf '%s\n' "$REPORT_TEXT" | sed -n '/^  stale project records: /,/^  [^ ]/p')
  stale_parent=$(norm_path "$case_dir")
  assert_exit "stale many: exit 0" 0 "$REPORT_RC"
  assert_eq "stale many: the row counts every record and path" \
    "12 record(s) across 9 path(s) not present on this machine" "$(row_value "$REPORT_TEXT" "stale project records")"
  assert_eq "stale many: four sibling parents past the cap fold into theirs with summed counts, the rest stay" \
    "[{\"parent\":\"$stale_parent/g01/\",\"count\":6,\"paths\":3},{\"parent\":\"$stale_parent/a/\",\"count\":4,\"paths\":4},{\"parent\":\"$stale_parent/c/\",\"count\":1,\"paths\":1}] 1" \
    "$(jq -c '.marketplaces[0].stale_project_records | "\(.by_parent) \(.more_parents)"' -r <<<"$REPORT_DIGEST")"
  assert_contains "stale many: three rows print as aligned columns, largest first, then the rest as one line naming the list" \
    "$stale_section" \
    $'    <case>/g01/  6 record(s) across 3 path(s)\n    <case>/a/    4 record(s) across 4 path(s)\n    <case>/c/    1 record(s) across 1 path(s)\n    +1 more parent director(ies): <run_dir>/stale-project-records.market1.json'
  assert_eq "stale many: no leaf path is printed" "0" "$(grep -c '/x' <<<"$stale_section")"
  assert_eq "stale many: a folded sibling is not printed" "0" "$(grep -c '/b[0-9]/' <<<"$stale_section")"
  assert_eq "stale many: the full list holds every path" "9" \
    "$(jq 'length' "$stale_run_dir/stale-project-records.market1.json" 2>/dev/null)"
  assert_eq "stale many: the full list holds every record" "12" \
    "$(jq '[.[].count] | add' "$stale_run_dir/stale-project-records.market1.json" 2>/dev/null)"
  assert_eq "stale many: the full list keeps a path past the cap with its count" "1" \
    "$(jq --arg p "$(norm_path "$case_dir/d/x")" '.[] | select(.path == $p) | .count' \
      "$stale_run_dir/stale-project-records.market1.json" 2>/dev/null)"
  assert_eq "stale many: the printed digest carries no per-path array" "false" \
    "$(jq '[.marketplaces[].stale_project_records | .. | objects | has("by_path")] | any' <<<"$REPORT_DIGEST")"
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_eq "stale many audit: the row still counts every record" \
    "12 record(s) across 9 path(s) not present on this machine" "$(row_value "$REPORT_TEXT" "stale project records")"
  assert_contains "stale many audit: the render says the full list is not kept" "$REPORT_TEXT" \
    "    +1 more parent director(ies): not kept, the audit scratch directory is removed on exit"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  assert_exit "render ask-stop: exit 0" 0 "$REPORT_RC"
  assert_eq "render ask-stop: the digest still says it stopped" "true" \
    "$(jq -r '.marketplaces[0].stopped_before_install' <<<"$REPORT_DIGEST")"
  assert_golden "render ask-stop: the report matches the golden" ask-stopped-before-install.txt "$REPORT_TEXT"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --only-install beta@market1 --run-dir "$run_dir"
  assert_exit "render re-entry: exit 0" 0 "$REPORT_RC"
  assert_golden "render re-entry: the superseding report matches the golden" ask-reentry-installed.txt "$REPORT_TEXT"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new bogus --journal-root "$case_dir/journal")
  assert_exit "invalid policy re-entry: the first pass exits 0" 0 $?
  assert_eq "invalid policy re-entry: the first pass falls back to ask and stops" "ask true" \
    "$(jq -r '"\(.install_new) \(.marketplaces[0].stopped_before_install)"' <<<"$out")"
  assert_eq "invalid policy re-entry: a first pass times itself alone" "null" \
    "$(jq -c '.timings.passes' <<<"$out")"
  run_dir=$(jq -r '.run_dir' <<<"$out")
  first_total=$(jq -r '.timings.total' <<<"$out")
  out2=$(run_sync "$case_dir" --only-install beta@market1 --run-dir "$run_dir" --render)
  assert_exit "invalid policy re-entry: exit 0" 0 $?
  digest2=$(printf '%s\n' "$out2" | head -n 1)
  assert_eq "invalid policy re-entry: the superseding digest keeps the invalid value" "bogus" \
    "$(jq -r '.install_new_invalid' <<<"$digest2")"
  assert_eq "invalid policy re-entry: and the policy the run used" "ask" "$(jq -r '.install_new' <<<"$digest2")"
  assert_contains "invalid policy re-entry: the superseding report still carries the warning" "$out2" \
    $'install_new value "bogus" is not all, none, or ask\n    this run used ask'
  assert_eq "invalid policy re-entry: the run timings name both passes" "first only_install" \
    "$(jq -r '.timings.passes | map(.pass) | join(" ")' <<<"$digest2")"
  assert_eq "invalid policy re-entry: the first pass row is the first digest's total" "$first_total" \
    "$(jq -r '.timings.passes[0].total' <<<"$digest2")"
  assert_eq "invalid policy re-entry: the run total is at least the first pass's total" "true" \
    "$(jq -r --argjson first "$first_total" '.timings.total >= $first' <<<"$digest2")"
  assert_eq "invalid policy re-entry: the run total is the two passes summed" "true" \
    "$(jq -r '.timings | .total - (.passes[0].total + .passes[1].total) | . < 0.0015 and . > -0.0015' <<<"$digest2")"
  assert_eq "invalid policy re-entry: the Run footer times both passes and says the wait is not counted" "5" \
    "$(printf '%s\n' "$out2" | sed -n '/^Run$/,/^$/p' |
      grep -c -E '^  (total: +[0-9.]+s over both passes \(the wait between them is not counted\)|first pass: +[0-9.]+s|re-entry: +[0-9.]+s|outside the blocks: +[0-9.]+s|clock resolution: +(microseconds|nanoseconds|seconds))$')"
}

case_render_ask_and_hold() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install '' --run-dir "$run_dir"
  assert_exit "render ask none picked: exit 0" 0 "$REPORT_RC"
  assert_eq "render ask none picked: nothing was installed" "0" "$(grep -c 'plugin install' "$case_dir/claude.log")"
  assert_golden "render ask none picked: the report names the declined gap" ask-reentry-none-picked.txt "$REPORT_TEXT"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market1 gamma 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install beta@market1 --run-dir "$run_dir"
  assert_exit "render ask partial pick: exit 0" 0 "$REPORT_RC"
  assert_eq "render ask partial pick: the declined install is a pending action" "current|1 action(s)" \
    "$(row_value "$REPORT_TEXT" status)|$(row_value "$REPORT_TEXT" pending)"
  assert_contains "render ask partial pick: the declined plugin is named" "$REPORT_TEXT" \
    $'1 catalog plugin(s) offered and not installed (policy ask): gamma@market1\n    remedy: '
  assert_eq "render ask partial pick: the installed plugin is not in the gap bullet" "0" \
    "$(grep -c 'offered and not installed.*beta@market1' <<<"$REPORT_TEXT")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install beta@market1,typo@nowhere --run-dir "$run_dir"
  assert_exit "render unclaimed id: exit 0" 0 "$REPORT_RC"
  assert_contains "render unclaimed id: the id is named as an error row" "$REPORT_TEXT" \
    "error: --only-install id matches no marketplace in this run: typo@nowhere"
  assert_eq "render unclaimed id: the claimed id raises no error" "0" \
    "$(grep -c 'matches no marketplace.*beta@market1' <<<"$REPORT_TEXT" || true)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market2 gamma 0.1.0
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m1\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m2\"}, \"installLocation\": \"$case_dir/mkt2\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}
  }"
  write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --all --install-new none --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install gamma@market2 --run-dir "$run_dir"
  assert_exit "render second-marketplace id: exit 0" 0 "$REPORT_RC"
  assert_eq "render second-marketplace id: no error row" "0" \
    "$(grep -c 'matches no marketplace' <<<"$REPORT_TEXT" || true)"
  assert_eq "render second-marketplace id: it was installed" "1" \
    "$(grep -c 'plugin install gamma@market2' "$case_dir/claude.log")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market2 gamma 0.1.0
  write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m1\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m2\"}, \"installLocation\": \"$case_dir/mkt2\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}
  }"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --all --install-new all --journal-root "$case_dir/journal"
  assert_exit "all-target hold: exit 0" 0 "$REPORT_RC"
  assert_eq "all-target hold: no claude plugin install is issued" "0" "$(grep -c 'plugin install' "$case_dir/claude.log")"
  assert_eq "all-target hold: every marketplace with a gap stops before Step 4" "true true" \
    "$(jq -r '[.marketplaces[].stopped_before_install] | map(tostring) | join(" ")' <<<"$REPORT_DIGEST")"
  assert_eq "all-target hold: the digest names why" "all-target all-target" \
    "$(jq -r '[.marketplaces[].install_held] | join(" ")' <<<"$REPORT_DIGEST")"
  assert_eq "all-target hold: the gaps are reported" "beta@market1 gamma@market2" \
    "$(jq -r '[.marketplaces[].install_gap[]] | join(" ")' <<<"$REPORT_DIGEST")"
  assert_golden "all-target hold: the report matches the golden" all-target-install-held.txt "$REPORT_TEXT"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install beta@market1 --run-dir "$run_dir"
  assert_exit "all-target hold re-entry: exit 0" 0 "$REPORT_RC"
  assert_eq "all-target hold re-entry: only the pick is installed" "plugin install beta@market1 -s user --json" \
    "$(grep 'plugin install' "$case_dir/claude.log")"
  assert_eq "all-target hold re-entry: the blocks keep the reason" "all-target all-target" \
    "$(jq -r '[.marketplaces[].install_held] | join(" ")' <<<"$REPORT_DIGEST")"
  assert_contains "all-target hold re-entry: the declined gap is a pending action" "$REPORT_TEXT" \
    "1 catalog plugin(s) offered and not installed (install held for the all-marketplaces target): gamma@market2"
  : >"$case_dir/claude.log"
  report_of "$case_dir" --all --audit --install-new all
  assert_eq "all-target hold audit: zero claude invocations" "0" "$(wc -l <"$case_dir/claude.log" | tr -d ' ')"
  assert_eq "all-target hold audit: predicts the same stop" "true true all-target all-target" \
    "$(jq -r '[(.marketplaces[] | .stopped_before_install | tostring), (.marketplaces[].install_held)] | join(" ")' <<<"$REPORT_DIGEST")"
  assert_not_contains "all-target hold audit: no install is predicted" "$REPORT_TEXT" "would run: claude plugin install"
  assert_contains "all-target hold audit: the held gap is under Action needed" "$REPORT_TEXT" \
    "sync would stop before Step 4 and offer them through the ask prompt"
}

case_render_needs_and_layout() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  needs_check() {
    local label="$1" mode="$2" patch="$3" want="$4" kind="${5:-bullet}" status="${6:-needs update}" text digest facts
    local pending=0
    digest=$(needs_digest "$mode" "$patch")
    text=$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$digest" | tr -d '\r')
    [[ "$status" =~ ([0-9]+)\ action ]] && pending="${BASH_REMATCH[1]}"
    local pending_row=""
    ((pending > 0)) && pending_row="$pending action(s)"
    assert_eq "needs: $label marks the marketplace" "${status%%,*}|$pending_row|on" \
      "$(row_value "$text" status)|$(row_value "$text" pending)|$(row_value "$text" autoUpdate)"
    if [[ "$kind" == bullet ]]; then
      assert_eq "needs: $label has an Action needed bullet" "  - " \
        "$(grep -A1 '^Action needed ([0-9]*)$' <<<"$text" | sed -n 2p | cut -c1-4)"
    fi
    assert_contains "needs: $label names it" "$text" "$want"
    facts=$(jq -c -L "$SCRIPT_DIR" 'include "verdict"; classify.blocks[0]' <<<"$digest")
    assert_eq "needs: $label is classified ${status%%,*} with $pending pending item(s)" "${status%%,*} $pending $pending" \
      "$(jq -r '"\(.status | sub("_"; " ")) \(.pending) \(.pending_kinds | length)"' <<<"$facts")"
    if [[ "$kind" == bullet ]]; then
      assert_eq "needs: $label is a classified Action needed item" "true" \
        "$(jq -r --arg w "${want%%$'\n'*}" 'any(.actions[]; .lines | join("\n") | contains($w))' <<<"$facts")"
    fi
  }
  pending_check() { needs_check "$1" "$2" "$3" "$4" "${5:-bullet}" "current, 1 action(s) pending"; }
  failed_row='{"id":"a@m","scope":"user","rc":1,"output":"$ x\nboom"}'
  needs_check "failed update" sync "{\"user_sweep\":{\"failed\":[$failed_row]}}" "update failed (exit 1): a@m"
  blank_row='{"id":"a@m","scope":"user","rc":1,"output":"$ x\n\r\nboom"}'
  needs_check "failed update with a blank first line" sync "{\"user_sweep\":{\"failed\":[$blank_row]}}" \
    "update failed (exit 1): a@m -s user: boom"
  pending_check "withheld downgrade" sync \
    '{"user_sweep":{"withheld_downgrades":[{"id":"a@m","scope":"user","installed":"2","catalog":"1"}]}}' "downgrade withheld: 1"
  needs_check "deferred install gap" sync '{"install_enable_deferred":true,"install_gap":["b@m"]}' "install gap deferred"
  needs_check "deferred enable gap" sync '{"install_enable_deferred":true,"enable_gap":["b@m"]}' "enable gap deferred"
  pending_check "stopped before install" sync '{"stopped_before_install":true,"install_gap":["b@m"]}' "stopped before Step 4"
  needs_check "failed install" sync "{\"installed\":[$failed_row]}" "install failed (exit 1): a@m"
  needs_check "failed enable" sync "{\"enabled\":[$failed_row]}" "enable failed (exit 1): a@m"
  needs_check "marketplace error" sync '{"errors":["boom"]}' "error: boom"
  pending_check "unfilled enable gap" sync '{"enable_gap":["b@m"]}' "missing_from_enabled, not enabled this run: b@m"
  pending_check "project-scope enable gap" sync '{"project_enable_rows":[{"id":"b@m","project_path":"/w"}]}' \
    $'project-scope enable gap: b@m in /w\n    remedy: (cd "/w" && claude plugin enable b@m -s project)'
  pending_check "installed but not enabled" sync \
    '{"installed":[{"id":"b@m","label":"claude plugin install b@m -s user","rc":0,"output":"","predicted":false,"disabled_by_default":true}]}' \
    "b@m: installed but not enabled"
  assert_eq "needs: an install enabled at user scope this run is not installed but not enabled" "[]" \
    "$(needs_digest sync '{"installed":[{"id":"b@m","rc":0,"predicted":false,"disabled_by_default":true}],
        "enabled":[{"id":"b@m","scope":"user","rc":0,"predicted":false}]}' |
      jq -c -L "$SCRIPT_DIR" 'include "verdict"; classify.blocks[0].installed_disabled')"
  pending_check "delisted" sync '{"delisted":["b@m"]}' "delisted, absent from the catalog: b@m"
  pending_check "install gap under none" sync '{"install_gap":["b@m"]}' "not installed at user scope (policy none): b@m"
  needs_check "install gap under none beside a failed update" sync \
    "{\"install_gap\":[\"b@m\"],\"user_sweep\":{\"failed\":[$failed_row]}}" "not installed at user scope (policy none): b@m" \
    bullet "needs update, 1 action(s) pending"
  needs_policy=ask
  pending_check "declined install gap under ask" sync '{"install_gap":["b@m","c@m"],"installed":[{"id":"b@m","rc":0}]}' \
    $'1 catalog plugin(s) offered and not installed (policy ask): c@m\n    remedy: '
  needs_policy=none
  needs_check "audit would update" audit '{"in_repo":{"would_update":[{"id":"a@m","scope":"project","installed":"1","label":"claude plugin update a@m -s project","predicted":true}]}}' \
    "would run: claude plugin update a@m" row
  pending_check "audit withheld downgrade" audit \
    '{"user_sweep":{"withheld_downgrades":[{"id":"a@m","scope":"user","installed":"2","catalog":"1"}]}}' \
    $'Would change (1)\n  would withhold:  1 downgrade(s)\n    - a@m (user): 2 -> 1 (catalog moved backward)' row
  assert_eq "needs: an audit whose only finding is a withheld downgrade does not read as clean" \
    "Result: see the predictions below, nothing under Action needed" \
    "$(needs_digest audit '{"user_sweep":{"withheld_downgrades":[{"id":"a@m","scope":"user","installed":"2","catalog":"1"}]}}' |
      jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r' | head -n 1)"
  assert_eq "needs: an audit predicting nothing names the lower bound" \
    "Result: no change predicted, a lower bound against the unrefreshed catalog" \
    "$(needs_digest audit '{}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r' | head -n 1)"
  pending_check "audit install gap" audit '{"install_gap":["b@m"]}' "not installed at user scope (policy none): b@m"
  needs_policy=ask
  big_gap='{"install_gap":["b1@m","b2@m","b3@m","b4@m","b5@m"],"delisted":["z@m"]}'
  big_gap_text=$(needs_digest audit "$big_gap" | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_eq "big gap audit: a real finding leads Action needed, the catalog candidates follow it" \
    "  - delisted, absent from the unrefreshed catalog (audit prediction): z@m" \
    "$(grep -A1 '^Action needed ([0-9]*)$' <<<"$big_gap_text" | sed -n 2p)"
  assert_contains "big gap audit: the candidates collapse to one count line and a pointer to the ids" "$big_gap_text" \
    $'  - 5 catalog plugin(s) not installed at user scope (policy ask)\n    ids: install_gap of marketplace m in the digest printed above this report'
  assert_eq "big gap audit: no candidate id is listed" "0" "$(grep -c 'b[0-9]@m' <<<"$big_gap_text" || true)"
  needs_policy=none
  big_gap_sync=$(needs_digest sync '{"install_gap":["b1@m","b2@m","b3@m","b4@m"]}' |
    jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_contains "big gap sync: the pointer is a command over the run's digest file" "$big_gap_sync" \
    $'  - 4 catalog plugin(s) not installed at user scope (policy none)\n    ids: jq -r \'.marketplaces[] | select(.name == "m") | .install_gap[]\' \'/r/digest.json\''
  needs_policy=ask
  assert_contains "big gap sync: declined offers point at the ids left, not the whole gap" \
    "$(needs_digest sync '{"install_gap":["b1@m","b2@m","b3@m","b4@m","b5@m"],"installed":[{"id":"b1@m","rc":0}]}' |
      jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')" \
    $'  - 4 catalog plugin(s) offered and not installed (policy ask)\n    ids: jq -r \'.marketplaces[] | select(.name == "m") | .verdict.installed.left[]\' \'/r/digest.json\''
  needs_policy=all
  needs_check "audit would install" audit '{"install_gap":["b@m"],"installed":[{"id":"b@m","label":"claude plugin install b@m -s user","rc":null,"predicted":true}]}' "would run: claude plugin install b@m -s user" row
  needs_check "audit would enable" audit '{"enable_gap":["b@m"],"enabled":[{"id":"b@m","scope":"user","label":"claude plugin enable b@m -s user","rc":null,"predicted":true}]}' \
    "would run: claude plugin enable b@m -s user" row
  needs_policy=none
  field_render() { needs_digest "$1" "{\"normalize\":$2}" | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r'; }
  norm_missing='{"output":"","status":"missing-file","moved":null,"keys":0}'
  assert_eq "normalize render: a missing file is no user settings file" "skipped, no user settings file" \
    "$(row_value "$(field_render sync "$norm_missing")" normalize)"
  assert_eq "normalize render: audit names a missing file the same way" "skipped, no user settings file" \
    "$(row_value "$(field_render audit "$norm_missing")" normalize)"
  assert_eq "normalize render: a missing file never reads as a reorder" "0" \
    "$(field_render sync "$norm_missing" | grep -c 'key order' || true)"
  assert_eq "normalize render: a reorder with no moved count names the keys reordered" \
    "user enabledPlugins key order, 3 keys reordered" \
    "$(row_value "$(field_render sync '{"output":"","status":"normalized","moved":null,"keys":3}')" normalized)"
  assert_eq "normalize fields: the row reads status, moved and keys, not the output text" \
    "user enabledPlugins key order, 3 of 7 keys moved" \
    "$(row_value "$(field_render sync '{"output":"","status":"normalized","moved":3,"keys":7}')" normalized)"
  assert_contains "normalize fields: audit reads them the same way" \
    "$(field_render audit '{"output":"","status":"would-normalize","moved":2,"keys":9}')" \
    $'  would normalize:  user enabledPlugins key order, 2 of 9 keys would move\n    would run: normalize-enabled-plugins.sh'
  assert_contains "normalize fields: a refusal names its reason once under Action needed" \
    "$(field_render sync '{"output":"","status":"refused","reason":"write-denied (x)"}')" \
    "  - user-scope enabledPlugins reorder refused: write-denied (x)"
  assert_contains "normalize fields: an unsorted project map reads its status" \
    "$(field_render sync '{"output":"","status":"already-sorted","project_report":{"output":"","status":"project-unsorted","keys":2}}')" \
    "project-scope enabledPlugins map is unsorted"
  stale_unwritten='{"stale_project_records":{"total":1,"paths":1,"by_parent":[{"parent":"/g/","count":1,"paths":1}],"more_parents":0,"list_file":null}}'
  assert_contains "stale render: a sync run with no list file says it was not written" \
    "$(needs_digest sync "$stale_unwritten" | jq -r -f "$SCRIPT_DIR/render-report.jq")" "    full per-path list: not written this run"
  stale_local_only='{"stale_project_records":{"total":2,"paths":1,"project":0,"local":2,"by_parent":[{"parent":"/g/","count":2,"paths":1}],"more_parents":0,"list_file":null}}'
  assert_contains "stale render: local-scope records only still get the gated reap" \
    "$(needs_digest sync "$stale_local_only" | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')" \
    $'    2 local-scope record(s)\n      remedy: /source-control:worktree audit (if enabled) offers a gated reap for each path whose folder is gone'
  assert_contains "user-home render: the records get a row of their own" \
    "$(needs_digest sync '{"user_home_records":{"total":1,"paths":["/mnt/c/Users/someone"]}}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')" \
    $'  user-home project records:  1 record(s) keyed to a user home directory\n    - /mnt/c/Users/someone'
  assert_not_contains "user-home render: no records, no row" \
    "$(needs_digest sync '{"user_home_records":{"total":0,"paths":[]}}' | jq -r -f "$SCRIPT_DIR/render-report.jq")" "user-home project records"
  pending_check "audit enable gap" audit '{"enable_gap":["b@m"]}' "missing_from_enabled, not enabled this run: b@m"
  digest_notice='This digest predates this renderer (digest_version none, renderer 1): read report.txt in the same run directory, or re-run /harness-ops:plugins sync'
  assert_eq "digest version: a digest without digest_version renders the one-line notice alone" "$digest_notice" \
    "$(needs_digest sync '{}' | jq -c 'del(.digest_version)' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')"
  assert_eq "digest version: a digest of another version renders the notice with that version" \
    "${digest_notice/version none/version 2}" \
    "$(needs_digest sync '{}' | jq -c '.digest_version = 2' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')"
  assert_eq "digest version: a current digest renders the report, not the notice" \
    "Result: clean, nothing changed and nothing under Action needed" \
    "$(needs_digest sync '{}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r' | head -n 1)"

  div_row_of() {
    needs_digest sync "$1" | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r' |
      awk '/^  divergences: / { on = 1; sub(/^  divergences: +/, "divergences: "); print; next }
        on && /^    / { print substr($0, 5); next } { on = 0 }'
  }
  div_attr='"pre_existing":4,"new_total":1,"new_by_interval":{"in_repo":1,"user_sweep":0}'
  div_origin_lines=$'by origin:\n  4 pre-existing\n  1 newly created by this run\n    1 by the in-repo update\n    0 by the user-scope sweep'
  div_row=$(div_row_of "{\"project_root\":\"/w\",\"divergences\":{\"post\":5,$div_attr,\"actionable_here\":2,\"actionable_elsewhere\":3,\"in_worktrees\":0,\"blocked\":0}}")
  assert_eq "divergences split: all actionable points at converge only" \
    $'divergences: 5 in all\n5 actionable\n  2 here\n  3 elsewhere on this machine\n  remedy: run `/harness-ops:plugins converge`\n'"$div_origin_lines" \
    "$div_row"
  assert_not_contains "divergences split: all actionable has no worktree pointer" "$div_row" "/source-control:worktree"
  assert_not_contains "divergences split: all actionable has no blocked part" "$div_row" "blocked"
  div_row=$(div_row_of "{\"divergences\":{\"post\":10,$div_attr,\"actionable_here\":0,\"actionable_elsewhere\":2,\"in_worktrees\":3,\"blocked\":5}}")
  assert_eq "divergences split: mixed names each non-zero part" \
    $'divergences: 10 in all\n2 actionable\n  2 elsewhere on this machine\n  remedy: run `/harness-ops:plugins converge`\n3 in linked worktrees\n  remedy: remove the worktree\n  remedy: /source-control:worktree audit (if enabled) classifies them\n5 blocked, path not present\n  remedy: see stale project records below\n'"$div_origin_lines" \
    "$div_row"
  assert_eq "divergences split: mixed points at converge exactly once" "1" "$(grep -o 'plugins converge' <<<"$div_row" | wc -l | tr -d ' ')"
  assert_eq "divergences split: no line joins two parts with a semicolon" "0" "$(grep -c ';' <<<"$div_row" || true)"
  div_row=$(div_row_of "{\"divergences\":{\"post\":7,$div_attr,\"actionable_here\":0,\"actionable_elsewhere\":0,\"in_worktrees\":0,\"blocked\":7}}")
  assert_eq "divergences split: only blocked names the stale-records note" \
    $'divergences: 7 in all\n7 blocked, path not present\n  remedy: see stale project records below\n'"$div_origin_lines" \
    "$div_row"
  assert_not_contains "divergences split: only blocked has no converge pointer" "$div_row" "converge"
  assert_eq "divergences split: zero stays zero" 'divergences: 0 actionable' \
    "$(div_row_of '{"divergences":{"post":0,"actionable_here":0,"actionable_elsewhere":0,"in_worktrees":0,"blocked":0}}')"
  div_row=$(div_row_of '{"project_root":"/w/repo","divergences":{"post":67,"pre_existing":24,"new_total":43,
    "new_by_interval":{"in_repo":5,"user_sweep":38},"actionable_here":3,"actionable_elsewhere":64,"in_worktrees":0,"blocked":0}}')
  assert_eq "divergences split: the origin lines sum to the count they follow" "67 24 43 5 38 true" \
    "$(awk '
      /^divergences: [0-9]+ in all$/ { t = $2 }
      /^  [0-9]+ pre-existing$/ { p = $1 }
      /^  [0-9]+ newly created by this run$/ { n = $1 }
      /^    [0-9]+ by the in-repo update$/ { r = $1 }
      /^    [0-9]+ by the user-scope sweep$/ { s = $1 }
      END { print t, p, n, r, s, (t != "" && t == p + n && n == r + s) ? "true" : "false" }' <<<"$div_row")"

  div_by_path='{"post":19,"pre_existing":19,"new_total":0,"new_by_interval":{"in_repo":0,"user_sweep":0},
    "actionable_here":0,"actionable_elsewhere":18,"in_worktrees":1,"blocked":0,
    "by_path":[{"path":"/w/a","class":"actionable","count":5,"ids":["a@m","b@m","c@m"],"more":2},
               {"path":"/w/bb","class":"actionable","count":12,"ids":["a@m","f@m","g@m"],"more":9},
               {"path":"/w/longer-path","class":"worktree","count":1,"ids":["a@m"],"more":0},
               {"path":"/w/d","class":"actionable","count":1,"ids":["a@m"],"more":0}],
    "blocked_paths":{"paths":2,"records":4}}'
  div_text=$(needs_digest sync "{\"divergences\": $div_by_path}" | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_golden "divergence by path, no project root: the report matches the golden" divergence-by-path-no-root.txt "$div_text"
  assert_eq "divergence by path: three paths print as columns of path, right-aligned count and the first ids" \
    "$(printf '      %-32s  %2s  %s\n' /w/a 5 'a@m, b@m, c@m, +2 more' /w/bb 12 'a@m, f@m, g@m, +9 more' \
      '/w/longer-path (linked worktree)' 1 'a@m')" \
    "$(grep -A3 'by project path' <<<"$div_text" | tail -n 3)"
  assert_contains "divergence by path: the paths past three are counted, with where the rest are" "$div_text" \
    $'\n      +1 more path(s): in the digest\'s divergences.by_path\n      2 path(s) not present: 4 diverging record(s), counted under stale project records'
  assert_not_contains "divergence by path: the fourth path prints no row" "$div_text" "/w/d"
  assert_eq "divergence by path: a sync run names the records file for the rest" "      +1 more path(s): /r/divergences.m.json" \
    "$(needs_digest sync "{\"divergences\": $(jq -c '.records_file = "/r/divergences.m.json"' <<<"$div_by_path")}" |
      jq -r -f "$SCRIPT_DIR/render-report.jq" | grep -F '+1 more path(s)')"

  section_order() { grep -E '^[^ ]' <<<"$1" | sed -E 's/ \([0-9]+\)$/ (N)/'; }
  order_digest=$(needs_digest sync '{"user_sweep":{"updated":[{"id":"a@m","scope":"user","old":"1","new":"2"}]},
    "install_gap":["b@m"],"other_paths":{"skipped":{"records":2,"paths":1}}}')
  assert_eq "section order: verdict, Action needed, changes, the marketplace, what is left, the run, then reload" \
    $'Result: 1 item(s) under Action needed\nAction needed (N)\nChanged by this run (N)\nMarketplace: m\nLeft as they are (N)\nRun\nReload: run /reload-plugins to load these changes into this session' \
    "$(section_order "$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$order_digest")")"
  assert_eq "section order: one blank line sits between sections, never two" "6 0" \
    "$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$order_digest" |
      awk '/^$/ { b++; if (prev == "") d++ } { prev = $0 } END { print b, d + 0 }')"
  assert_eq "section order: audit heads its changes Would change" "Would change (N)" \
    "$(section_order "$(needs_digest audit '{"user_sweep":{"would_update":[{"id":"a@m","installed":"1","label":"claude plugin update a@m -s user","predicted":true}]}}' |
      jq -r -f "$SCRIPT_DIR/render-report.jq")" | grep '^Would')"
  value_columns() {
    awk '/^$/ { s++ } /^  [^ -][^:]*: +[^ ]/ { match($0, /^  [^:]*: +/); print s, RLENGTH }' <<<"$1" | sort -u |
      awk '{ c[$1]++ } END { n = 0; for (k in c) if (c[k] > 1) n++; print n }'
  }
  align_text=$(needs_digest sync '{"auto_update":false,"project_root":"/w/repo","in_repo_records":0,
    "divergences":{"post":0},"refresh":{"rc":0,"skipped":{"head":"abcdef1234567890","ref":"HEAD"}}}' |
    jq -r -f "$SCRIPT_DIR/render-report.jq")
  assert_eq "alignment: the marketplace block's values share one column" \
    $'  status:       current\n  autoUpdate:   off\n  refresh:      skipped, the clone is at abcdef123456, where origin HEAD points\n  in-repo:      0, /w/repo has no project/local installs\n  divergences:  0 actionable' \
    "$(grep -E '^  [a-zA-Z-]+: ' <<<"$align_text" | head -n 5)"
  assert_eq "alignment: no section of a full report has two value columns" "0" "$(value_columns "$align_text")"
  assert_eq "alignment: nor does one with every section" "0" \
    "$(value_columns "$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$order_digest")")"

  home_patch='{"source_checkout":{"path":"/h/u/src","state":"tracking","branch":"main","upstream":"origin/main","ahead":0,"behind":1,"dirty":false},
    "stale_project_records":{"total":2,"paths":2,"project":0,"local":0,"by_parent":[{"parent":"/h/u/x/","count":1,"paths":1},{"parent":"/h/ux/","count":1,"paths":1}],"more_parents":0,"list_file":"/h/u/r/s.json"}}'
  abbrev=$(needs_digest sync "$home_patch" | jq -c '.home = "/h/u" | .run_dir = "/h/u/r" | .cwd = "/h/u"' |
    jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  # shellcheck disable=SC2088  # the literal ~ is the rendered text under test
  assert_eq "home: a path under the digest's home prints from ~, the home itself as ~" \
    "~/r|skipped, no project context resolved from ~|directory ~/src" \
    "$(row_value "$abbrev" journal)|$(row_value "$abbrev" in-repo)|$(row_value "$abbrev" source)"
  assert_contains "home: a parent under the home is abbreviated, one sharing only the prefix text is not" "$abbrev" \
    $'    ~/x/    1 record(s) across 1 path(s)\n    /h/ux/  1 record(s) across 1 path(s)\n    full per-path list: ~/r/s.json'
  assert_contains "home: a command keeps the full path, since a quoted ~ does not expand" "$abbrev" \
    "remedy: run \`git -C '/h/u/src' pull --ff-only\`"
  plain=$(needs_digest sync "$home_patch" | jq -c '.run_dir = "/h/u/r" | .cwd = "/h/u"' | jq -r -f "$SCRIPT_DIR/render-report.jq")
  assert_eq "home: a digest with no home abbreviates nothing" "/h/u/r|skipped, no project context resolved from /h/u|directory /h/u/src" \
    "$(row_value "$plain" journal)|$(row_value "$plain" in-repo)|$(row_value "$plain" source)"
}

case_divergences_and_unset_config() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  mkdir -p "$case_dir/plain/.git" "$case_dir/wt" "$case_dir/sub" "$case_dir/sep" "$case_dir/current"
  printf 'gitdir: %s/main/.git/worktrees/wt\n' "$case_dir" >"$case_dir/wt/.git"
  mkdir -p "$case_dir/main/.git/worktrees/wt"
  printf '../..\n' >"$case_dir/main/.git/worktrees/wt/commondir"
  printf 'gitdir: ../.git/modules/sub\n' >"$case_dir/sub/.git"
  printf 'gitdir: %s/worktrees/sep.git\n' "$case_dir" >"$case_dir/sep/.git"
  p_plain=$(norm_path "$case_dir/plain")
  p_wt=$(norm_path "$case_dir/wt")
  p_sub=$(norm_path "$case_dir/sub")
  p_gone=$(norm_path "$case_dir/gone")
  p_sep=$(norm_path "$case_dir/sep")
  p_current=$(norm_path "$case_dir/current")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_plain\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_wt\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_gone\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"beta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_wt\", \"installPath\": \"b\", \"version\": \"0.1.0\"}],
      \"gamma@market1\": [
        {\"scope\": \"user\", \"installPath\": \"g\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_gone\", \"installPath\": \"g\", \"version\": \"0.1.0\"}],
      \"delta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"d\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_sub\", \"installPath\": \"d\", \"version\": \"0.1.0\"}],
      \"epsilon@market1\": [
        {\"scope\": \"user\", \"installPath\": \"e\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_sep\", \"installPath\": \"e\", \"version\": \"0.1.0\"}],
      \"zeta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"z\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_current\", \"installPath\": \"z\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_gone\", \"installPath\": \"z\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}, {"name": "delta", "source": "delta"}, {"name": "epsilon", "source": "epsilon"}, {"name": "zeta", "source": "zeta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true, "gamma@market1": true, "delta@market1": true, "epsilon@market1": true, "zeta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir/plain" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_exit "divergences real: exit 0" 0 "$REPORT_RC"
  assert_eq "divergences real: the digest splits the four rows by class" \
    '{"post":6,"actionable_here":1,"actionable_elsewhere":2,"in_worktrees":1,"blocked":2}' \
    "$(jq -c '.marketplaces[0].divergences | {post, actionable_here, actionable_elsewhere, in_worktrees, blocked}' <<<"$REPORT_DIGEST")"
  assert_contains "divergences real: the section names the worktree part" "$REPORT_TEXT" \
    $'    1 in linked worktrees\n      remedy: remove the worktree\n      remedy: /source-control:worktree audit (if enabled) classifies them'
  assert_contains "divergences real: the section names the blocked part" "$REPORT_TEXT" \
    $'    2 blocked, path not present\n      remedy: see stale project records below'
  assert_eq "divergences real: every diverging record carries id, scope, version and projectPath" "true" \
    "$(jq '.marketplaces[0].divergences.records | length > 0
      and all(.[]; has("id") and has("scope") and has("version") and has("projectPath"))' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: the records name every diverging id" \
    '["alpha@market1","beta@market1","delta@market1","epsilon@market1","gamma@market1","zeta@market1"]' \
    "$(jq -c '[.marketplaces[0].divergences.records[].id] | unique' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: a record carries its scope, version and projectPath" "project 0.1.0 true" \
    "$(jq -r --arg p "$p_gone" '.marketplaces[0].divergences.records[] | select(.id == "gamma@market1")
      | "\(.scope) \(.version) \(.projectPath == $p)"' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: a pin already at the highest version is not a diverging record" "true" \
    "$(jq --arg p "$p_gone" '[.marketplaces[0].divergences.records[] | select(.id == "zeta@market1") | .projectPath] == [$p]' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: audit keeps the records inline and names no records file" "null 8" \
    "$(jq -r '.marketplaces[0].divergences | "\(.records_file) \(.record_count)"' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: by_path puts converge-actionable paths first, then worktrees" \
    '["actionable","actionable","actionable","worktree"]' \
    "$(jq -c '[.marketplaces[0].divergences.by_path[].class]' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: the absent path is counted, not listed" '{"paths":1,"records":3}' \
    "$(jq -c '.marketplaces[0].divergences.blocked_paths' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: a by_path entry counts its records and names its ids" "true" \
    "$(jq --arg p "$p_wt" '.marketplaces[0].divergences.by_path[] | select(.path == $p)
      | .class == "worktree" and .count == 2 and .ids == ["alpha@market1","beta@market1"] and .more == 0' <<<"$REPORT_DIGEST")"
  assert_eq "divergences real: records[] does not carry the by_path class" "false" \
    "$(jq '[.marketplaces[0].divergences.records[] | has("class")] | any' <<<"$REPORT_DIGEST")"
  assert_contains "divergences real: the absent paths get one count line" "$REPORT_TEXT" \
    "      1 path(s) not present: 3 diverging record(s), counted under stale project records"
  assert_not_contains "divergences real: the absent path has no sub-line of its own" "$REPORT_TEXT" \
    "<case>/gone"
  assert_contains "divergences real: the worktree path, fourth by class, is counted past the three rows" "$REPORT_TEXT" \
    "      +1 more path(s): in the digest's divergences.by_path"
  assert_eq "divergences real: one by_path entry per present project path" "4" \
    "$(jq '.marketplaces[0].divergences.by_path | length' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  for name in alpha beta; do catalog_plugin "$case_dir" market1 "$name" 0.2.0; done
  mkdir -p "$case_dir/wt" "$case_dir/wt2"
  for name in wt wt2; do
    printf 'gitdir: %s/main/.git/worktrees/%s\n' "$case_dir" "$name" >"$case_dir/$name/.git"
    mkdir -p "$case_dir/main/.git/worktrees/$name"
    printf '../..\n' >"$case_dir/main/.git/worktrees/$name/commondir"
  done
  p_wt=$(norm_path "$case_dir/wt")
  p_wt2=$(norm_path "$case_dir/wt2")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_wt\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"beta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_wt2\", \"installPath\": \"b\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir/wt" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_exit "divergences current worktree: exit 0" 0 "$REPORT_RC"
  assert_eq "divergences current worktree: its own pin is actionable here, the sibling's stays a worktree" \
    '{"post":2,"actionable_here":1,"actionable_elsewhere":0,"in_worktrees":1,"blocked":0}' \
    "$(jq -c '.marketplaces[0].divergences | {post, actionable_here, actionable_elsewhere, in_worktrees, blocked}' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.2.0
  mkdir -p "$case_dir/bwt" "$case_dir/repo/.bare/worktrees/bwt" "$case_dir/elsewhere"
  printf 'gitdir: %s/repo/.bare/worktrees/bwt\n' "$case_dir" >"$case_dir/bwt/.git"
  printf '../..\n' >"$case_dir/repo/.bare/worktrees/bwt/commondir"
  p_bwt=$(norm_path "$case_dir/bwt")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_bwt\", \"installPath\": \"a\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir/elsewhere" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_exit "divergences bare worktree: exit 0" 0 "$REPORT_RC"
  assert_eq "divergences bare worktree: a .bare/worktrees pin counts under in_worktrees, not actionable" \
    '{"post":1,"actionable_here":0,"actionable_elsewhere":0,"in_worktrees":1,"blocked":0}' \
    "$(jq -c '.marketplaces[0].divergences | {post, actionable_here, actionable_elsewhere, in_worktrees, blocked}' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  for name in alpha beta; do catalog_plugin "$case_dir" market1 "$name" 0.2.0; done
  mkdir -p "$case_dir/home"
  p_home=$(norm_path "$case_dir/home")
  p_gone=$(norm_path "$case_dir/gone")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_home\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_gone\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"beta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"0.2.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$p_home\", \"installPath\": \"b\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(HOME="$p_home" CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_exit "divergences user home: exit 0" 0 "$REPORT_RC"
  assert_eq "divergences user home: a home pin neither counts a row nor makes one actionable" \
    '{"post":1,"actionable_here":0,"actionable_elsewhere":0,"in_worktrees":0,"blocked":1}' \
    "$(jq -c '.marketplaces[0].divergences | {post, actionable_here, actionable_elsewhere, in_worktrees, blocked}' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  local captured_cli_version
  captured_cli_version=$(tr -d '\r' <"$SCRIPT_DIR/fixtures/claude-version.txt")
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_VERSION="${captured_cli_version/2.1.334/2.1.337}"
    CLAUDE_STUB_INSTALL_UNSET="2 userConfig options not yet set (1 required)")
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_exit "render unset config: exit 0" 0 "$REPORT_RC"
  assert_eq "render unset config: the digest carries the field" '[{"id":"beta@market1","options_unset":2,"required":1}]' \
    "$(jq -c '.marketplaces[0].installed_with_unset_user_config' <<<"$REPORT_DIGEST")"
  assert_golden "render unset config: the report matches the golden" installed-unset-user-config.txt "$REPORT_TEXT"
  assert_eq "reload: an install-only run needs no reload line on Claude Code >= 2.1.337" "false 0" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  assert_eq "reload: install-only run records cli_version in the digest" "${captured_cli_version/2.1.334/2.1.337}" \
    "$(jq -r '.cli_version' <<<"$REPORT_DIGEST")"

  install_reload_case() {
    local mode="$1" ver="$2" dir
    CASE_NUM=$((CASE_NUM + 1))
    dir=$(new_case_dir)
    golden_fixture "$dir" 0.1.0 0.1.0 true
    catalog_plugin "$dir" market1 beta 0.1.0
    write "$dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
    EXTRA_ENV=(CLAUDE_PROJECT_DIR="$dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
    [[ -z "$ver" ]] || EXTRA_ENV+=(CLAUDE_STUB_VERSION="$ver")
    if [[ "$mode" == audit ]]; then
      report_of "$dir" --marketplace market1 --audit --install-new all
    else
      report_of "$dir" --marketplace market1 --install-new all --journal-root "$dir/journal"
    fi
  }
  install_reload_case sync "${captured_cli_version/2.1.334/2.1.336}"
  assert_eq "reload: install-only sync on CLI < 2.1.337 keeps the reload line" "true 2" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  assert_contains "reload: install-only sync on CLI < 2.1.337 ends with sync reload guidance" "$REPORT_TEXT" \
    "Reload: run /reload-plugins to load these changes into this session"
  install_reload_case sync ""
  assert_eq "reload: install-only sync on unknown CLI conservatively keeps the reload line" "true 2" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  install_reload_case audit "${captured_cli_version/2.1.334/2.1.337}"
  assert_eq "reload: install-only audit on CLI >= 2.1.337 omits the reload line" "false 0" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  install_reload_case audit "${captured_cli_version/2.1.334/2.1.336}"
  assert_eq "reload: install-only audit on CLI < 2.1.337 keeps the audit reload line" "true 2" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  assert_contains "reload: install-only audit on CLI < 2.1.337 prints audit reload wording" "$REPORT_TEXT" \
    "Reload: after sync applies these, run /reload-plugins"
  install_reload_case audit ""
  assert_eq "reload: install-only audit on unknown CLI conservatively keeps the audit reload line" "true 2" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir2"/
  : >"$case_dir2/claude.log"
  : >"$case_dir2/cc.log"
  : >"$case_dir2/normalize.log"
  write "$case_dir2/installed_plugins.json" "{\"version\": 1, \"plugins\": {\"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir2/cache/alpha\", \"version\": \"0.1.0\"}]}}"
  write "$case_dir2/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir2/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir2" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_UNSET="1 userConfig option not yet set")
  out=$(run_sync "$case_dir2" --marketplace market1 --install-new all --journal-root "$case_dir2/journal")
  assert_eq "render unset config: a single option with no required clause" '[{"id":"beta@market1","options_unset":1,"required":null}]' \
    "$(jq -c '.marketplaces[0].installed_with_unset_user_config' <<<"$out")"
  unset_field_case() {
    local dir
    dir=$(new_case_dir)
    cp -r "$case_dir"/. "$dir"/
    : >"$dir/claude.log"
    : >"$dir/cc.log"
    : >"$dir/normalize.log"
    write "$dir/installed_plugins.json" "{\"version\": 1, \"plugins\": {\"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$dir/cache/alpha\", \"version\": \"0.1.0\"}]}}"
    write "$dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    EXTRA_ENV=(CLAUDE_PROJECT_DIR="$dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
      CLAUDE_STUB_INSTALL_UNSET_COUNT="$1" CLAUDE_STUB_INSTALL_UNSET="${2:-}")
    run_sync "$dir" --marketplace market1 --install-new all --journal-root "$dir/journal" |
      jq -c '.marketplaces[0].installed_with_unset_user_config'
  }
  CASE_NUM=$((CASE_NUM + 1))
  assert_eq "render unset config: the field alone gives the count" '[{"id":"beta@market1","options_unset":2,"required":null}]' \
    "$(unset_field_case 2)"
  CASE_NUM=$((CASE_NUM + 1))
  assert_eq "render unset config: the field with the sentence keeps the required count" '[{"id":"beta@market1","options_unset":2,"required":1}]' \
    "$(unset_field_case 2 "2 userConfig options not yet set (1 required)")"
}

case_render_audit_and_errors() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market1 gamma 0.1.0
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"gamma@market1\": [{\"scope\": \"user\", \"installPath\": \"g\", \"version\": \"0.5.0\"}]
    }
  }"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new all --allow-downgrade
  assert_exit "render audit: exit 0" 0 "$REPORT_RC"
  assert_eq "render audit: zero claude invocations behind the render" "0" "$(wc -l <"$case_dir/claude.log" | tr -d ' ')"
  assert_golden "render audit: the report matches the golden" audit-would-run.txt "$REPORT_TEXT"
  assert_eq "render audit: every claude plugin line in the report carries the would run: prefix" "0" \
    "$(printf '%s\n' "$REPORT_TEXT" | grep -c 'claude plugin' | {
      read -r all
      printf '%s\n' "$REPORT_TEXT" | grep -c 'would run: claude plugin' | {
        read -r pred
        echo $((all - pred))
      }
    })"
  assert_eq "render audit: would withhold sits beside would update" "would update|would withhold" \
    "$(grep -E '^  would (update|withhold):' <<<"$REPORT_TEXT" | sed -E 's/^  ([^:]*):.*/\1/' | paste -sd '|' -)"
  assert_eq "render audit: every predicted row carries the contract's call shape" "[]" \
    "$(jq -c --slurpfile c "$SCRIPT_DIR/digest-contract.json" '[.marketplaces[0]
      | .refresh, .in_repo.would_update[], .user_sweep.would_update[], .installed[], .enabled[]
      | select(.predicted == true) | ($c[0].shapes.call | keys) - keys] | map(select(length > 0))' <<<"$REPORT_DIGEST")"
  audit_labels=$(printf '%s\n' "$REPORT_TEXT" | sed -n 's/^.*would run: \(claude plugin .*\)$/\1/p' |
    sed 's/ (installed [^)]*)$//' | sort)
  run_sync "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal" >/dev/null
  assert_eq "render audit: the would run: labels are the calls a sync run on the same fleet makes" \
    "$audit_labels" "$(sed -e 's/ --json$//' -e 's/^/claude /' "$case_dir/claude.log" | sort)"
  assert_eq "render audit: and that sync run made calls, so the comparison is not vacuous" "4" \
    "$(wc -l <"$case_dir/claude.log" | tr -d ' ')"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.3.0 0.1.0 true
  mkdir -p "$case_dir/cache/alpha/.claude-plugin"
  write "$case_dir/cache/alpha/.claude-plugin/plugin.json" \
    '{"name": "alpha", "version": "0.3.0", "experimental": {"monitors": [{"name": "watch", "command": "tail -F x", "description": "x"}]}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_eq "monitors: a nested experimental.monitors array on the updated build is counted" \
    '[{"id":"alpha@market1","scope":"user","monitors":1}]' \
    "$(jq -c '.marketplaces[0].updated_with_monitors' <<<"$REPORT_DIGEST")"
  assert_contains "monitors: the report calls the restart out under Action needed" "$REPORT_TEXT" \
    $'  - monitor(s) declared by updated plugin(s): alpha@market1 (1)\n    remedy: restart the session to run the updated monitors, /reload-plugins does not switch them'
  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  golden_fixture "$case_dir2" 0.3.0 0.1.0 true
  mkdir -p "$case_dir2/cache/alpha/.claude-plugin" "$case_dir2/cache/alpha/monitors"
  write "$case_dir2/cache/alpha/.claude-plugin/plugin.json" '{"name": "alpha", "version": "0.3.0"}'
  write "$case_dir2/cache/alpha/monitors/monitors.json" '[{"name": "a", "command": "x", "description": "x"}, {"name": "b", "command": "y", "description": "y"}]'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir2" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir2" --marketplace market1 --install-new none --journal-root "$case_dir2/journal")
  assert_eq "monitors: monitors/monitors.json at the plugin root is counted" "2" \
    "$(jq -r '.marketplaces[0].updated_with_monitors[0].monitors' <<<"$out")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir3=$(new_case_dir)
  golden_fixture "$case_dir3" 0.3.0 0.1.0 true
  mkdir -p "$case_dir3/cache/alpha/.claude-plugin"
  write "$case_dir3/cache/alpha/.claude-plugin/plugin.json" '{"name": "alpha", "version": "0.3.0", "experimental": {"monitors": "./mon.json"}}'
  write "$case_dir3/cache/alpha/mon.json" '[{"name": "a", "command": "x", "description": "x"}]'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir3" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir3" --marketplace market1 --install-new none --journal-root "$case_dir3/journal")
  assert_eq "monitors: a manifest path string under nested experimental.monitors is followed" "1" \
    "$(jq -r '.marketplaces[0].updated_with_monitors[0].monitors' <<<"$out")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir4=$(new_case_dir)
  golden_fixture "$case_dir4" 0.3.0 0.1.0 true
  mkdir -p "$case_dir4/cache/alpha/.claude-plugin"
  write "$case_dir4/cache/alpha/.claude-plugin/plugin.json" '{"name": "alpha", "version": "0.3.0"}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir4" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  report_of "$case_dir4" --marketplace market1 --install-new none --journal-root "$case_dir4/journal"
  assert_eq "monitors: a build with no monitor is not listed" "[]" \
    "$(jq -c '.marketplaces[0].updated_with_monitors' <<<"$REPORT_DIGEST")"
  assert_eq "monitors: and the report has no Action needed section for it" "0" \
    "$(printf '%s\n' "$REPORT_TEXT" | grep -c 'monitor' || true)"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir5=$(new_case_dir)
  golden_fixture "$case_dir5" 0.3.0 0.1.0 true
  mkdir -p "$case_dir5/cache/alpha/.claude-plugin" "$case_dir5/cache/alpha/monitors"
  write "$case_dir5/cache/alpha/.claude-plugin/plugin.json" \
    '{"name": "alpha", "version": "0.3.0", "monitors": [{"name": "a", "command": "x", "description": "x"}, {"name": "b", "command": "y", "description": "y"}, {"name": "c", "command": "z", "description": "z"}]}'
  write "$case_dir5/cache/alpha/monitors/monitors.json" '[{"name": "ignored", "command": "x", "description": "x"}]'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir5" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir5" --marketplace market1 --install-new none --journal-root "$case_dir5/journal")
  assert_eq "monitors: a top-level monitors array is counted" "3" \
    "$(jq -r '.marketplaces[0].updated_with_monitors[0].monitors' <<<"$out")"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir6=$(new_case_dir)
  golden_fixture "$case_dir6" 0.3.0 0.1.0 true
  mkdir -p "$case_dir6/cache/alpha/.claude-plugin" "$case_dir6/cache/alpha/monitors"
  write "$case_dir6/cache/alpha/.claude-plugin/plugin.json" \
    '{"name": "alpha", "version": "0.3.0", "experimental": {"monitors": []}}'
  write "$case_dir6/cache/alpha/monitors/monitors.json" '[{"name": "a", "command": "x", "description": "x"}, {"name": "b", "command": "y", "description": "y"}]'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir6" CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir6" --marketplace market1 --install-new none --journal-root "$case_dir6/journal")
  assert_eq "monitors: a nested empty array replaces the default file" "[]" \
    "$(jq -c '.marketplaces[0].updated_with_monitors' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market2 gamma 0.1.0
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"gamma@market2\": [{\"scope\": \"user\", \"installPath\": \"g\", \"version\": \"0.1.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m1\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m2\"}, \"installLocation\": \"$case_dir/mkt2\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}
  }"
  write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "gamma@market2": true}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_REFRESH_FAIL_MP=market2 CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --all --install-new none --journal-root "$case_dir/journal"
  assert_exit "render errors: exit 0 despite the per-marketplace failure" 0 "$REPORT_RC"
  assert_golden "render errors: the failing marketplace's errors render under its Action needed" all-with-refresh-failure.txt "$REPORT_TEXT"
  assert_eq "render errors: a github source carries no source_checkout" "null" \
    "$(jq -c '.marketplaces[0].source_checkout' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  big_n=1000
  big_dirs=()
  for ((i = 0; i < big_n; i++)); do
    big_dirs+=("$case_dir/catalog/market1/large-fleet-synthetic-plugin-$i/.claude-plugin")
  done
  mkdir -p "${big_dirs[@]}"
  for ((i = 0; i < big_n; i++)); do
    printf '{"name":"large-fleet-synthetic-plugin-%s","version":"0.2.0"}' "$i" >"${big_dirs[i]}/plugin.json"
  done
  jq -cn --argjson n "$big_n" \
    '{plugins: [range(0; $n) | {name: "large-fleet-synthetic-plugin-\(.)", source: "large-fleet-synthetic-plugin-\(.)"}]}' \
    >"$case_dir/catalog/market1.json"
  jq -cn --argjson n "$big_n" --arg p "$(norm_path "$case_dir/projects")" \
    '{version: 1, plugins: (reduce range(0; $n) as $i ({};
      . + {("large-fleet-synthetic-plugin-\($i)@market1"): [
        {scope: "user", installPath: "u\($i)", version: "0.2.0"},
        {scope: "project", projectPath: "\($p)/large-fleet-synthetic-project-\($i)", installPath: "p\($i)", version: "0.1.0"}]}))}' \
    >"$case_dir/installed_plugins.json"
  jq -cn --argjson n "$big_n" \
    '{enabledPlugins: (reduce range(0; $n) as $i ({}; . + {("large-fleet-synthetic-plugin-\($i)@market1"): true}))}' \
    >"$case_dir/user_settings.json"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_exit "large fleet: exit 0" 0 "$REPORT_RC"
  assert_not_contains "large fleet: no argument-length failure on stderr" "$(<"$case_dir/stderr.txt")" "Argument list too long"
  div_bytes=$(jq -c '.marketplaces[0].divergences' <<<"$REPORT_DIGEST" | wc -c | tr -d ' ')
  assert_eq "large fleet: the block's divergences are past one argument's limit" "true" \
    "$( ((div_bytes > 131072)) && echo true || echo false)"
  assert_eq "large fleet: the digest carries the marketplace block" "market1" \
    "$(jq -r '.marketplaces[0].name' <<<"$REPORT_DIGEST")"
  assert_eq "large fleet: every diverging row and record reaches the block" "$big_n $big_n" \
    "$(jq -r '.marketplaces[0].divergences | "\(.post) \(.records | length)"' <<<"$REPORT_DIGEST")"
  assert_eq "large fleet: the run records no error" "[]" "$(jq -c '.errors' <<<"$REPORT_DIGEST")"
  assert_not_contains "large fleet: the report does not read as if no marketplace resolved" "$REPORT_TEXT" \
    "Marketplace: none resolved for this run"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  cat >"$case_dir/stubs/jq" <<'STUB'
#!/usr/bin/env bash
case " $* " in
*" t_mp_s "*)
  echo "jq: error: forced block failure" >&2
  exit 5
  ;;
*) ;;
esac
exec "$REAL_JQ" "$@"
STUB
  chmod +x "$case_dir/stubs/jq"
  EXTRA_ENV=(REAL_JQ="$(command -v jq)" CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  block_error="marketplace market1: its report block could not be assembled (jq exit 5: jq: error: forced block failure)"
  assert_exit "block failure: exit 0" 0 "$REPORT_RC"
  assert_eq "block failure: no empty block is appended" "0" "$(jq '.marketplaces | length' <<<"$REPORT_DIGEST")"
  assert_eq "block failure: errors[] names the marketplace and the jq failure" "$block_error" \
    "$(jq -r '.errors[]' <<<"$REPORT_DIGEST")"
  assert_contains "block failure: the report lists it under Action needed" "$REPORT_TEXT" \
    "Action needed (1)"$'\n'"  - error: $block_error"
  assert_not_contains "block failure: the report does not read as if no marketplace resolved" "$REPORT_TEXT" \
    "Marketplace: none resolved for this run"
}

case_source_checkout_and_ff() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  git init -q -b main "$case_dir/origin"
  printf 'one\n' >"$case_dir/origin/f"
  fixture_git "$case_dir/origin" add f
  fixture_git "$case_dir/origin" commit -q -m one
  git clone -q "$case_dir/origin" "$case_dir/mkt"
  fixture_git "$case_dir/origin" commit -q --allow-empty -m two
  fixture_git "$case_dir/origin" commit -q --allow-empty -m three
  git -C "$case_dir/mkt" fetch -q
  printf 'edited\n' >"$case_dir/mkt/f"
  src_path="$case_dir/mkt"
  command -v cygpath >/dev/null 2>&1 && src_path=$(cygpath -w "$src_path")
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"directory\", \"path\": \"${src_path//\\/\\\\}\"}, \"installLocation\": \"${src_path//\\/\\\\}\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  before="$(git -C "$case_dir/mkt" rev-parse HEAD origin/main) $(cksum <"$case_dir/mkt/.git/index")"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "render behind: exit 0" 0 "$REPORT_RC"
  assert_golden "render behind: the report matches the golden" directory-source-behind.txt "$REPORT_TEXT"
  assert_eq "render behind: the digest carries the checkout state" \
    '{"state":"tracking","branch":"main","upstream":"origin/main","ahead":0,"behind":2,"dirty":true}' \
    "$(jq -c '.marketplaces[0].source_checkout | del(.path)' <<<"$REPORT_DIGEST")"
  assert_eq "render behind: HEAD, the remote-tracking ref and the index are untouched" "$before" \
    "$(git -C "$case_dir/mkt" rev-parse HEAD origin/main) $(cksum <"$case_dir/mkt/.git/index")"
  assert_eq "render behind: a dirty checkout is not offered a fast-forward" \
    '{"status":"skipped","reason":"tracked files modified"}' \
    "$(jq -c '.marketplaces[0].source_pull' <<<"$REPORT_DIGEST")"
  checkout_case() {
    local label="$1" state="$2" row="$3" out
    out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --render)
    assert_eq "checkout $label: state" "$state" "$(printf '%s\n' "$out" | head -n 1 | jq -r '.marketplaces[0].source_checkout.state')"
    assert_contains "checkout $label: row" "$out" "$row"
    assert_eq "checkout $label: status stays current" "current" "$(row_value "$out" status)"
  }
  git -C "$case_dir/mkt" checkout -q -b local-only
  checkout_case "no upstream" no_upstream \
    $'    a git checkout on local-only with no upstream, freshness not checked\n    tracked files modified\n    this run does not fetch or pull it'
  git -C "$case_dir/mkt" checkout -q --detach
  checkout_case "detached" detached $'    a git checkout at a detached HEAD, freshness not checked\n    tracked files modified'
  rm -rf "$case_dir/mkt/.git"
  checkout_case "not a repo" not_a_repo "    not a git work tree, freshness not checked"

  ff_fixture() {
    local case_dir="$1" src_path
    golden_fixture "$case_dir" 0.1.0 0.1.0 true
    git init -q -b main "$case_dir/origin"
    printf 'one\n' >"$case_dir/origin/f"
    fixture_git "$case_dir/origin" add f
    fixture_git "$case_dir/origin" commit -q -m one
    git clone -q "$case_dir/origin" "$case_dir/mkt"
    fixture_git "$case_dir/origin" commit -q --allow-empty -m two
    fixture_git "$case_dir/origin" commit -q --allow-empty -m three
    git -C "$case_dir/mkt" fetch -q
    src_path="$case_dir/mkt"
    command -v cygpath >/dev/null 2>&1 && src_path=$(cygpath -w "$src_path")
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"directory\", \"path\": \"${src_path//\\/\\\\}\"}, \"installLocation\": \"${src_path//\\/\\\\}\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  }
  ff_state() { printf '%s %s %s' "$(git -C "$case_dir/mkt" rev-parse HEAD)" "$(cksum <"$case_dir/mkt/.git/index")" "$(cksum <"$case_dir/mkt/f")"; }

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  ff_fixture "$case_dir"
  ff_from=$(git -C "$case_dir/mkt" rev-parse HEAD)
  ff_to=$(git -C "$case_dir/origin" rev-parse HEAD)
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "fast-forward: unrequested, a clean behind-only checkout is offered" '{"status":"offered","reason":""}' \
    "$(head -n 1 <<<"$out" | jq -c '.marketplaces[0].source_pull')"
  assert_eq "fast-forward: an offer alone pulls nothing" "$ff_from" "$(git -C "$case_dir/mkt" rev-parse HEAD)"
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --pull-source market1
  assert_exit "fast-forward: exit 0" 0 "$REPORT_RC"
  REPORT_TEXT=${REPORT_TEXT//"${ff_from:0:12}"/<from>}
  REPORT_TEXT=${REPORT_TEXT//"${ff_to:0:12}"/<to>}
  assert_golden "fast-forward: the report matches the golden" directory-source-fast-forwarded.txt "$REPORT_TEXT"
  assert_eq "fast-forward: the checkout is at its upstream" "$ff_to" "$(git -C "$case_dir/mkt" rev-parse HEAD)"
  assert_eq "fast-forward: the digest records the pull and both commits" \
    "{\"status\":\"pulled\",\"reason\":\"\",\"from\":\"$ff_from\",\"to\":\"$ff_to\"}" \
    "$(jq -c '.marketplaces[0].source_pull' <<<"$REPORT_DIGEST")"
  assert_eq "fast-forward: the checkout reads as no longer behind" "0" \
    "$(jq -r '.marketplaces[0].source_checkout.behind' <<<"$REPORT_DIGEST")"
  ff_journal="$(jq -r '.run_dir' <<<"$REPORT_DIGEST")/journal.log"
  ff_pull_line=$(grep -n -F 'pull --ff-only' "$ff_journal" | head -n 1 | cut -d: -f1)
  ff_refresh_line=$(grep -n -F '$ claude plugin marketplace update market1' "$ff_journal" | head -n 1 | cut -d: -f1)
  assert_eq "fast-forward: the pull is journaled before the marketplace refresh" "true" \
    "$([[ -n "$ff_pull_line" && -n "$ff_refresh_line" ]] && ((ff_pull_line < ff_refresh_line)) && echo true || echo false)"

  ff_refused() {
    local label="$1" reason="$2" before out journal
    shift 2
    before=$(ff_state)
    out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
      --render --pull-source market1 "$@")
    assert_exit "refused $label: exit 0" 0 $?
    assert_eq "refused $label: the digest names the reason" "{\"status\":\"refused\",\"reason\":\"$reason\"}" \
      "$(head -n 1 <<<"$out" | jq -c '.marketplaces[0].source_pull')"
    assert_contains "refused $label: the report names the refusal" "$out" "refused, nothing changed: $reason"
    assert_eq "refused $label: HEAD, the index and the work tree are untouched" "$before" "$(ff_state)"
    journal="$(head -n 1 <<<"$out" | jq -r '.run_dir')/journal.log"
    assert_not_contains "refused $label: no pull ran" "$(cat "$journal")" "pull --ff-only"
    assert_contains "refused $label: the refresh still ran" "$(cat "$journal")" '$ claude plugin marketplace update market1'
  }
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  ff_fixture "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  printf 'edited\n' >"$case_dir/mkt/f"
  ff_refused "dirty" "tracked files modified"
  git -C "$case_dir/mkt" checkout -q -- f
  fixture_git "$case_dir/mkt" commit -q --allow-empty -m local
  ff_refused "diverged" "diverged from origin/main: 1 ahead, 2 behind"
  git -C "$case_dir/mkt" reset -q --hard origin/main
  fixture_git "$case_dir/mkt" commit -q --allow-empty -m local
  ff_refused "ahead" "1 local commit(s) ahead of origin/main"
  git -C "$case_dir/mkt" reset -q --hard origin/main
  ff_refused "not behind" "not behind origin/main"
  git -C "$case_dir/mkt" checkout -q -b local-only
  ff_refused "no upstream" "no upstream branch"
  git -C "$case_dir/mkt" checkout -q --detach
  ff_refused "detached" "detached HEAD"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  ff_fixture "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  ff_refused "policy never" "policy never" --source-pull never
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --source-pull never --render)
  assert_eq "policy never: no offer" '{"status":"skipped","reason":"policy never"}' \
    "$(head -n 1 <<<"$out" | jq -c '.marketplaces[0].source_pull')"
  assert_contains "policy never: the behind bullet is unchanged" "$out" \
    "pull --ff-only\`, then rerun \`/harness-ops:plugins sync market1\`"
  assert_not_contains "policy never: no refusal is reported for a pull nobody asked for" "$out" "requested fast-forward"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1 CLAUDE_CODE_REMOTE=true)
  ff_refused "autonomous" "autonomous session (CLAUDE_CODE_REMOTE set)"
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "autonomous: no offer, and the run's policy reads never" \
    '["never",{"status":"skipped","reason":"autonomous session (CLAUDE_CODE_REMOTE set)"}]' \
    "$(head -n 1 <<<"$out" | jq -c '[.source_pull, .marketplaces[0].source_pull]')"

  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  mv "$case_dir/origin" "$case_dir/origin-gone"
  before=$(ff_state)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" \
    --render --pull-source market1)
  assert_exit "failed pull: exit 0" 0 $?
  assert_eq "failed pull: the digest records the failure" "failed true" \
    "$(head -n 1 <<<"$out" | jq -r '.marketplaces[0].source_pull | "\(.status) \(.rc != 0)"')"
  assert_contains "failed pull: the report names it" "$out" "failed (exit "
  assert_contains "failed pull: the source row says a pull was tried" "$out" \
    "    a requested git pull --ff-only failed, see Action needed"
  assert_contains "failed pull: the behind bullet stays" "$out" "pull --ff-only\`, then rerun"
  assert_eq "failed pull: the checkout is untouched" "$before" "$(ff_state)"
  assert_contains "failed pull: the refresh still ran" \
    "$(cat "$(head -n 1 <<<"$out" | jq -r '.run_dir')/journal.log")" '$ claude plugin marketplace update market1'

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --pull-source market1)
  assert_eq "pull source: a github source is refused" '{"status":"refused","reason":"not a directory source"}' \
    "$(head -n 1 <<<"$out" | jq -c '.marketplaces[0].source_pull')"

  out=$(run_sync "$case_dir" --marketplace market1 --audit --pull-source market1)
  assert_exit "pull source: audit refuses the request" 2 $?
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --pull-source nope)
  assert_contains "pull source: a name outside the run is a run error" \
    "$(head -n 1 <<<"$out" | jq -r '.errors[]')" "--pull-source names no marketplace in this run: nope"
}

case_cli_edge_cases() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  setup_case "$case_dir"
  EXTRA_ENV=()
  out=$(run_sync "$case_dir" --marketplace market1)
  rc=$?
  assert_exit "no journal root: exit 2" 2 "$rc"
  assert_contains "no journal root: names the flag" "$(cat "$case_dir/stderr.txt")" "--journal-root"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=()
  out=$(printf 'yes\n' | run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  rc=$?
  assert_exit "stdin: exit 0" 0 "$rc"
  if [[ -s "$case_dir/claude.log" ]]; then
    pass "stdin: the run issued claude calls"
  else
    fail "stdin: the run issued claude calls" "claude.log is empty, so the probe below is vacuous"
  fi
  if [[ -e "$case_dir/claude.log.stdin" ]]; then
    fail "stdin: claude sees no caller stdin" "the stub read: $(cat "$case_dir/claude.log.stdin")"
  else
    pass "stdin: claude sees no caller stdin"
  fi

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  nojq_bin="$case_dir/nojq-bin"
  mkdir -p "$nojq_bin"
  for tool in bash cat dirname date; do
    ln -s "$(command -v "$tool")" "$nojq_bin/$tool" 2>/dev/null
  done
  if [[ -L "$nojq_bin/bash" ]] && [[ "$(env PATH="$nojq_bin" "$nojq_bin/bash" -c 'echo ok' 2>/dev/null)" == "ok" ]]; then
    out=$(env PATH="$nojq_bin" "$nojq_bin/bash" "$SCRIPT" --help 2>&1)
    rc=$?
    assert_exit "--help without jq: exit 0" 0 "$rc"
    assert_contains "--help lists the exit codes" "$out" "Exit: 0 the run completed"
    out=$(env PATH="$nojq_bin" "$nojq_bin/bash" "$SCRIPT" --nonsense 2>&1)
    rc=$?
    assert_exit "usage error without jq: exit 2" 2 "$rc"
    out=$(env PATH="$nojq_bin" "$nojq_bin/bash" "$SCRIPT" --marketplace market1 --journal-root "$case_dir/j" 2>&1)
    rc=$?
    assert_exit "run without jq: exit 2" 2 "$rc"
    assert_contains "run without jq: actionable notice" "$out" "jq required"
  else
    printf 'SKIP: no-jq cases — ln -s cannot make a runnable link on this host (Windows without the symlink privilege)\n' >&2
  fi

  CASE_NUM=$((CASE_NUM + 1))
  version_direction_of() {
    jq -r -n -L "$SCRIPT_DIR" --arg old "$1" --arg new "$2" 'include "version"; version_direction($old; $new)'
  }
  assert_eq "version_direction: 2026.09.30 -> 2026.10.01 is forward" "forward" \
    "$(version_direction_of 2026.09.30 2026.10.01)"
  assert_eq "version_direction: 1.010.0 -> 1.9.0 is backward" "backward" "$(version_direction_of 1.010.0 1.9.0)"
  assert_eq "version_direction: 2026.10.08 -> 2026.10.08 is same" "same" \
    "$(version_direction_of 2026.10.08 2026.10.08)"
  assert_eq "version_direction: v1.2.3 -> 1.2.4 is forward" "forward" "$(version_direction_of v1.2.3 1.2.4)"
  assert_eq "version_direction: 1.2.3 -> 1.2.3-beta is unknown" "unknown" "$(version_direction_of 1.2.3 1.2.3-beta)"
  assert_eq "version_direction: 1.2.3-beta -> 1.2.4 is forward" "forward" "$(version_direction_of 1.2.3-beta 1.2.4)"
  assert_eq "version_direction: an unparsable old is unknown" "unknown" "$(version_direction_of main 1.2.3)"
  assert_eq "version_direction: an unparsable new is unknown" "unknown" "$(version_direction_of 1.2.3 1.2)"
  assert_eq "version_triple: 1.2.3-beta reads as 1.2.3" "[1,2,3]" \
    "$(jq -c -n -L "$SCRIPT_DIR" 'include "version"; "1.2.3-beta" | version_triple')"
  assert_eq "version_triple: a non-string is null" "null" \
    "$(jq -c -n -L "$SCRIPT_DIR" 'include "version"; 123 | version_triple')"
}

case_disabled_installs() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=1)
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_exit "disabled install: exit 0" 0 "$REPORT_RC"
  assert_eq "disabled install: the digest names the id" '["beta@market1"]' \
    "$(jq -c '.marketplaces[0].verdict.installed_disabled' <<<"$REPORT_DIGEST")"
  assert_eq "disabled install: the stored output was truncated before the notice" "false" \
    "$(jq -r '.marketplaces[0].installed[0].output | contains("disabled by default")' <<<"$REPORT_DIGEST")"
  assert_contains "disabled install: the row says it is installed but not enabled" "$REPORT_TEXT" \
    "installed but not enabled: beta@market1"
  assert_contains "disabled install: the enable command is in the report" "$REPORT_TEXT" \
    $'beta@market1: installed but not enabled\n    remedy: claude plugin enable beta@market1 -s user'
  assert_eq "disabled install: policy all enables nothing the publisher left off" "0" \
    "$(grep -c 'plugin enable' "$case_dir/claude.log" || true)"
  assert_golden "disabled install: the report matches the golden" installed-all-disabled.txt "$REPORT_TEXT"
  assert_eq "disabled install: needs no reload even when CLI version is unknown" "false 0" \
    "$(jq -r '.verdict.reload' <<<"$REPORT_DIGEST") $(grep -c '/reload-plugins' <<<"$REPORT_TEXT")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "delta@other": true, "gamma@other": true, "beta@other": true}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=1 SYNC_RUN_NORMALIZE="$SCRIPT_DIR/normalize-enabled-plugins.sh")
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_exit "normalized one key: exit 0" 0 "$REPORT_RC"
  assert_eq "normalized one key: the digest carries the moved count and the total" "normalized moved=1 keys=4" \
    "$(jq -r '.marketplaces[0].normalize.output' <<<"$REPORT_DIGEST")"
  assert_eq "normalized one key: and the same line parsed once into fields" \
    '{"status":"normalized","moved":1,"keys":4,"reason":null}' \
    "$(jq -c '.marketplaces[0].normalize | {status, moved, keys, reason}' <<<"$REPORT_DIGEST")"
  assert_eq "normalized one key: the normalize object has the contract shape's keys" \
    "$(jq -c '.shapes.normalize | keys' "$SCRIPT_DIR/digest-contract.json")" \
    "$(jq -c '.marketplaces[0].normalize | keys' <<<"$REPORT_DIGEST")"
  assert_eq "normalized one key: the user map is sorted" '["alpha@market1","beta@other","delta@other","gamma@other"]' \
    "$(jq -c '.enabledPlugins | keys_unsorted' "$case_dir/user_settings.json")"
  assert_golden "normalized one key: the report matches the golden" normalized-one-key-moved.txt "$REPORT_TEXT"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/stubs/refusing-normalize.sh" $'#!/usr/bin/env bash\necho "refused: write-denied (settings.json is not writable)" >&2\nexit 1\n'
  chmod +x "$case_dir/stubs/refusing-normalize.sh"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    SYNC_RUN_NORMALIZE="$case_dir/stubs/refusing-normalize.sh")
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_eq "normalize refused: the digest parses the refusal into its status and reason" \
    '{"rc":1,"status":"refused","moved":null,"keys":null,"reason":"write-denied (settings.json is not writable)"}' \
    "$(jq -c '.marketplaces[0].normalize | {rc, status, moved, keys, reason}' <<<"$REPORT_DIGEST")"
  assert_contains "normalize refused: the report names the reason under Action needed" "$REPORT_TEXT" \
    "  - user-scope enabledPlugins reorder refused: write-denied (settings.json is not writable)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market1 gamma 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"},
    {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=beta@market1)
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_eq "mixed disabled install: the row gives the disable remedy beside the disabled id" \
    $'2 new catalog plugin(s): beta@market1, gamma@market1\n    policy install_new: all, so the next sync reinstalls any of these you uninstall\n      remedy: to keep one out, disable it with claude plugin disable <id> -s user instead of uninstalling\n    installed but not enabled: beta@market1' \
    "$(row_value "$REPORT_TEXT" installed)"$'\n'"$(grep -A3 '^  installed: ' <<<"$REPORT_TEXT" | tail -n 3)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market1 gamma 0.1.0
  catalog_plugin "$case_dir" market1 delta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"},
    {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}, {"name": "delta", "source": "delta"}]}'
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {\"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}],
                  \"beta@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/beta\", \"version\": \"0.1.0\"}]}
  }"
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": false, "delta@market1": false}}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_exit "recurrence: exit 0" 0 "$REPORT_RC"
  assert_eq "recurrence: only the uninstalled plugin is installed again" "plugin install gamma@market1 -s user --json" \
    "$(grep 'plugin install' "$case_dir/claude.log")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  catalog_plugin "$case_dir" market1 gamma 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"},
    {"name": "beta", "source": "beta", "defaultEnabled": true},
    {"name": "gamma", "source": "gamma", "defaultEnabled": false}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=beta@market1 CLAUDE_STUB_SETTINGS_STATE=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  report_of "$case_dir" --only-install beta@market1,gamma@market1 --run-dir "$run_dir"
  assert_exit "ask disabled pick: exit 0" 0 "$REPORT_RC"
  assert_eq "ask disabled pick: no user-scope false is left for either pick" "true true" \
    "$(jq -r '[.enabledPlugins["beta@market1"], .enabledPlugins["gamma@market1"]] | map(tostring) | join(" ")' \
      "$case_dir/user_settings.json")"
  assert_eq "ask disabled pick: only the pick the CLI installed disabled is enabled" "plugin enable beta@market1 -s user" \
    "$(grep 'plugin enable' "$case_dir/claude.log")"
  assert_eq "ask disabled pick: it is not reported as installed but not enabled" '[]' \
    "$(jq -c '.marketplaces[0].verdict.installed_disabled' <<<"$REPORT_DIGEST")"
  assert_golden "ask disabled pick: the report matches the golden" ask-reentry-disabled-enabled.txt "$REPORT_TEXT"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=1)
  report_of "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal"
  run_dir=$(jq -r '.run_dir' <<<"$REPORT_DIGEST")
  EXTRA_ENV+=(CLAUDE_STUB_ENABLE_FAIL_ID=beta@market1)
  report_of "$case_dir" --only-install beta@market1 --run-dir "$run_dir"
  assert_contains "ask failed enable: the failure is reported" "$REPORT_TEXT" "enable failed (exit 1): beta@market1 -s user"
  assert_eq "ask failed enable: the pick stays installed but not enabled" '["beta@market1"]' \
    "$(jq -c '.marketplaces[0].verdict.installed_disabled' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1
    CLAUDE_STUB_INSTALL_DISABLED=1 CLAUDE_STUB_INSTALL_FAIL_ID=beta@market1)
  report_of "$case_dir" --marketplace market1 --install-new all --journal-root "$case_dir/journal"
  assert_eq "failed disabled install: not installed_disabled" '[]' \
    "$(jq -c '.marketplaces[0].verdict.installed_disabled' <<<"$REPORT_DIGEST")"
  assert_contains "failed disabled install: reported as a failed install" "$REPORT_TEXT" \
    "install failed (exit 1): beta@market1"
  assert_eq "failed disabled install: no enable remedy" "0" \
    "$(grep -c 'installed but not enabled' <<<"$REPORT_TEXT" || true)"
}

case_delisted_and_cache() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}],
      \"provenance@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/provenance\", \"version\": \"0.4.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "provenance@market1": true, "ghost@market1": true, "declined@market1": false}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "delisted sync: exit 0" 0 "$REPORT_RC"
  assert_eq "delisted sync: only the absent install takes the uninstall remedy" \
    '["provenance@market1"]' \
    "$(jq -c '.marketplaces[0].delisted' <<<"$REPORT_DIGEST")"
  assert_eq "delisted sync: a true key with no install is settings-only" \
    '["ghost@market1"]' \
    "$(jq -c '.marketplaces[0].delisted_settings_only' <<<"$REPORT_DIGEST")"
  assert_eq "delisted sync: the absent install is not swept" "0" \
    "$(grep -c 'plugin update provenance@market1' "$case_dir/claude.log" || true)"
  assert_contains "delisted sync: the report gives the uninstall remedy" "$REPORT_TEXT" \
    $'delisted, absent from the catalog: provenance@market1\n    remedy: uninstall each with `claude plugin uninstall <id> -s user`'
  assert_contains "delisted sync: the settings-only key gets the settings remedy" "$REPORT_TEXT" \
    $'enabled in settings, not installed, and absent from the catalog: ghost@market1\n    remedy: remove each key from enabledPlugins in the settings file that sets it'
  assert_eq "delisted sync: a false key with no install is not reported" "0" \
    "$(grep -c 'declined@market1' <<<"$REPORT_TEXT" || true)"
  CASE_NUM=$((CASE_NUM + 1))
  case_dir2=$(new_case_dir)
  cp -r "$case_dir"/. "$case_dir2"/
  : >"$case_dir2/claude.log"
  : >"$case_dir2/cc.log"
  write "$case_dir2/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir2/cache/alpha\", \"version\": \"0.1.0\"}],
      \"provenance@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir2/cache/provenance\", \"version\": \"0.4.0\"}]
    }
  }"
  write "$case_dir2/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir2/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir2" CC_STUB_CLEAN=1)
  report_of "$case_dir2" --marketplace market1 --audit --install-new none
  assert_exit "delisted audit: exit 0" 0 "$REPORT_RC"
  assert_eq "delisted audit: the absent install is not a would-update" "0" \
    "$(jq -r '[.marketplaces[0].user_sweep.would_update[]?.id] | map(select(. == "provenance@market1")) | length' <<<"$REPORT_DIGEST")"
  assert_contains "delisted audit: the report names it as a prediction" "$REPORT_TEXT" \
    $'delisted, absent from the unrefreshed catalog (audit prediction): provenance@market1\n    sync names any still absent after its refresh, with the remedy'
  assert_contains "delisted audit: the settings-only key is a prediction too" "$REPORT_TEXT" \
    "enabled in settings, not installed, and absent from the unrefreshed catalog (audit prediction): ghost@market1"
  assert_eq "delisted audit: no unqualified uninstall command" "0" \
    "$(grep -c 'claude plugin uninstall' <<<"$REPORT_TEXT" || true)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.1.0
  proj=$(norm_path "$case_dir")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}],
      \"stale@market1\": [{\"scope\": \"project\", \"projectPath\": \"$proj\", \"installPath\": \"$case_dir/cache/stale\", \"version\": \"0.2.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1)
  report_of "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  assert_exit "delisted in-repo sync: exit 0" 0 "$REPORT_RC"
  assert_eq "delisted in-repo sync: the digest carries it with its scope" \
    '[{"id":"stale@market1","scope":"project"}]' \
    "$(jq -c '.marketplaces[0].delisted_project' <<<"$REPORT_DIGEST")"
  assert_eq "delisted in-repo sync: not swept" "0" \
    "$(grep -c 'plugin update stale@market1' "$case_dir/claude.log" || true)"
  assert_eq "delisted in-repo sync: not enabled" "0" \
    "$(grep -c 'plugin enable stale@market1' "$case_dir/claude.log" || true)"
  assert_contains "delisted in-repo sync: the report gives the uninstall command" "$REPORT_TEXT" \
    $'delisted in this repo, absent from the catalog: stale@market1 (project)\n    remedy: (cd "<case>" && claude plugin uninstall stale@market1 -s project)'
  : >"$case_dir/claude.log"
  report_of "$case_dir" --marketplace market1 --audit --install-new none
  assert_contains "delisted in-repo audit: the report names it as a prediction" "$REPORT_TEXT" \
    "delisted in this repo, absent from the unrefreshed catalog (audit prediction): stale@market1 (project)"
  assert_eq "delisted in-repo audit: not a would-update" "0" \
    "$(jq -r '[.marketplaces[0].in_repo.would_update[]?.id] | map(select(. == "stale@market1")) | length' <<<"$REPORT_DIGEST")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  catalog_plugin "$case_dir" market1 beta 0.1.0
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  EXTRA_ENV=(CLAUDE_STUB_NOOP_ID=alpha@market1 CC_STUB_CLEAN=1 CLAUDE_STUB_REFRESH_STAMP=2026-02-02T00:00:00Z)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_exit "catalog stamp: exit 0" 0 $?
  assert_eq "catalog stamp: the digest carries the stamp the refresh wrote" "2026-02-02T00:00:00Z" \
    "$(jq -r '.marketplaces[0].catalog_last_updated' <<<"$out")"
  run_dir=$(jq -r '.run_dir' <<<"$out")
  assert_eq "catalog stamp: the pre-refresh snapshot still holds the older stamp" "2026-01-01T00:00:00Z" \
    "$(jq -r '.marketplace.lastUpdated' "$run_dir/pre-refresh.market1.json")"
  out=$(run_sync "$case_dir" --only-install beta@market1 --run-dir "$run_dir")
  assert_exit "catalog stamp re-entry: exit 0" 0 $?
  assert_eq "catalog stamp re-entry: the re-emitted digest keeps the post-refresh stamp" "2026-02-02T00:00:00Z" \
    "$(jq -r '.marketplaces[0].catalog_last_updated' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  golden_fixture "$case_dir" 0.1.0 0.1.0 true
  EXTRA_ENV=(CLAUDE_STUB_NOOP_ID=alpha@market1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_exit "cache scope: exit 0" 0 $?
  assert_eq "cache scope: the checker is asked for user scope explicitly" "1" \
    "$(grep -c -- '--scope user' "$case_dir/cc.log")"
  assert_eq "cache scope: the digest names the scope checked" "user" \
    "$(jq -r '.marketplaces[0].cache_content.scope' <<<"$out")"
  assert_eq "cache scope: the always-zero project-path counter is not carried" "false" \
    "$(jq -r '.marketplaces[0].cache_content | has("skipped_absent_project_paths")' <<<"$out")"
  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 10, "match": 7, "stale_content": 0,
    "unverifiable": 3, "stale": [], "stale_ids": []}}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_contains "cache scope: the unverifiable-only row names user scope" "$cache_text" \
    $'  cache content:  7 of 10 user-scope install(s) compared, no disagreement found\n                  3 unverifiable, which is not a pass'
  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 10, "match": 7, "stale_content": 1,
    "unverifiable": 2, "stale": [{"id": "a@m", "version": "1.0.0", "files_differ": 2}], "stale_ids": ["a@m"]}}' |
    jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_contains "cache scope: the stale row names user scope" "$cache_text" \
    "  cache content:  1 user-scope install(s) whose cache files disagree"
  assert_contains "cache scope: the tally lines name user scope" "$cache_text" \
    $'    10 user-scope install(s) checked\n      7 match\n      2 unverifiable, which is not a pass'
  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 86, "match": 2, "stale_content": 0,
    "unverifiable": 0, "not_checked": 84, "stale": [], "stale_ids": []}}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_contains "cache content: not-checked-only row" "$cache_text" \
    $'  cache content:  2 of 86 user-scope install(s) compared, no disagreement found\n                  84 not checked (recorded at an older commit)'
  assert_not_contains "cache content: a not-checked record is not called unverifiable" "$cache_text" "unverifiable"
  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 10, "match": 6, "stale_content": 1,
    "unverifiable": 1, "not_checked": 2, "stale": [{"id": "a@m", "version": "1.0.0", "files_differ": 2}], "stale_ids": ["a@m"]}}' |
    jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_contains "cache content: the tally lines under a finding name both counts" "$cache_text" \
    $'    10 user-scope install(s) checked\n      6 match\n      1 unverifiable, which is not a pass\n      2 not checked (recorded at an older commit)'
  assert_contains "cache content: a row without pending fragments keeps the repair" "$cache_text" \
    "    remedy: remove that version's directory"

  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 10, "match": 9, "stale_content": 1,
    "unverifiable": 0, "stale": [{"id": "a@m", "version": "1.0.0", "files_differ": 2, "unreleased_changes": true}],
    "stale_ids": ["a@m"]}}' | jq -r -f "$SCRIPT_DIR/render-report.jq")
  assert_contains "cache content: the pending row is labeled" "$cache_text" \
    "    - a@m 1.0.0: 2 file(s) differ (unreleased changes pending)"
  assert_contains "cache content: the pending note is shown" "$cache_text" "    unreleased changes pending:"
  assert_not_contains "cache content: no delete-cache repair for a pending release" "$cache_text" "remove that version's directory"
  cache_text=$(needs_digest sync '{"cache_content": {"scope": "user", "checked": 10, "match": 8, "stale_content": 2,
    "unverifiable": 0, "stale": [{"id": "a@m", "version": "1.0.0", "files_differ": 2, "unreleased_changes": true},
    {"id": "b@m", "version": "2.0.0", "files_differ": 1, "unreleased_changes": false}], "stale_ids": ["a@m", "b@m"]}}' |
    jq -r -f "$SCRIPT_DIR/render-report.jq")
  assert_contains "cache content: mixed, the repair names the rows it covers" "$cache_text" \
    "    remedy, for the rows not marked unreleased: remove"
  assert_not_contains "cache content: mixed, the other row is not labeled" "$cache_text" \
    "    - b@m 2.0.0: 1 file(s) differ (unreleased"

  CASE_NUM=$((CASE_NUM + 1))
  remedy_text=$(needs_digest audit '{"source_checkout": {"path": "/src", "state": "tracking", "branch": "main",
    "upstream": "origin/main", "ahead": 0, "behind": 2, "dirty": false},
    "project_enable_rows": [{"id": "p@m", "project_path": "/w/repo"}]}' | jq -r -f "$SCRIPT_DIR/render-report.jq" | tr -d '\r')
  assert_eq "audit remedies: the header after the verdict scopes the prefix to calls sync would make" \
    "Audit (read-only): every call sync would make is a prediction, prefixed would run:" \
    "$(sed -n 2p <<<"$remedy_text")"
  assert_contains "audit remedies: the git pull remedy is unprefixed" "$remedy_text" \
    $'and the catalog is read from it as it is\n    remedy: run `git -C \'/src\' pull --ff-only`'
  assert_contains "audit remedies: the project-scope enable remedy is unprefixed" "$remedy_text" \
    $'  - project-scope enable gap: p@m in /w/repo\n    remedy: (cd "/w/repo" && claude plugin enable p@m -s project)'
}

case_pending_enable_and_self_sourced() {
  EXTRA_ENV=()
  needs_policy=none
  pending_fixture() {
    local case_dir="$1"
    catalog_plugin "$case_dir" market1 alpha 0.1.0
    catalog_plugin "$case_dir" market1 beta 0.1.0
    write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
    setup_case "$case_dir"
  }

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  pending_fixture "$case_dir"
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}],
                "beta@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": false}}'
  printf 'beta@market1\n' >"$case_dir/pending-enable.txt"
  EXTRA_ENV=(CLAUDE_STUB_SETTINGS_STATE=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_exit "pending-enable: exit 0" 0 $?
  assert_eq "pending-enable: the leftover pick is enabled at user scope" "1" \
    "$(grep -c 'plugin enable beta@market1 -s user' "$case_dir/claude.log")"
  assert_eq "pending-enable: the digest names it" "beta@market1 enabled" \
    "$(jq -r '.marketplaces[0].pending_enable[] | "\(.id) \(.outcome)"' <<<"$out")"
  assert_eq "pending-enable: the settings entry is now true" "true" \
    "$(jq -r '.enabledPlugins["beta@market1"]' "$case_dir/user_settings.json")"
  assert_eq "pending-enable: the record is cleared" "0" "$(wc -c <"$case_dir/pending-enable.txt" | tr -d ' ')"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  pending_fixture "$case_dir"
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}],
                "beta@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": false}}'
  EXTRA_ENV=(CLAUDE_STUB_SETTINGS_STATE=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_exit "opt-out: exit 0" 0 $?
  assert_eq "opt-out: nothing is enabled" "0" "$(grep -c 'plugin enable' "$case_dir/claude.log")"
  assert_eq "opt-out: the digest reports no recovery" "0" "$(jq -r '.marketplaces[0].pending_enable | length' <<<"$out")"
  assert_eq "opt-out: the user's false stays" "false" \
    "$(jq -r '.enabledPlugins["beta@market1"]' "$case_dir/user_settings.json")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  pending_fixture "$case_dir"
  printf 'beta@market1\n' >"$case_dir/pending-enable.txt"
  EXTRA_ENV=(CLAUDE_STUB_SETTINGS_STATE=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "pending-enable: an uninstalled pick is not enabled" "0" "$(grep -c 'plugin enable' "$case_dir/claude.log")"
  assert_eq "pending-enable: and its record is cleared" "0" "$(wc -c <"$case_dir/pending-enable.txt" | tr -d ' ')"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  pending_fixture "$case_dir"
  EXTRA_ENV=(CLAUDE_STUB_SETTINGS_STATE=1 CLAUDE_STUB_INSTALL_DISABLED=beta@market1 CLAUDE_STUB_ENABLE_FAIL_ID=beta@market1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  run_dir=$(jq -r '.run_dir' <<<"$out")
  run_sync "$case_dir" --only-install beta@market1 --run-dir "$run_dir" >/dev/null
  assert_eq "interrupted: the pick stays recorded when its enable did not land" "beta@market1" \
    "$(tr -d '\n' <"$case_dir/pending-enable.txt")"
  assert_eq "interrupted: and the CLI left it off" "false" \
    "$(jq -r '.enabledPlugins["beta@market1"]' "$case_dir/user_settings.json")"
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}],
                "beta@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
  EXTRA_ENV=(CLAUDE_STUB_SETTINGS_STATE=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
  assert_eq "interrupted: the next sync enables the pick" "beta@market1 enabled" \
    "$(jq -r '.marketplaces[0].pending_enable[] | "\(.id) \(.outcome)"' <<<"$out")"
  assert_eq "interrupted: now true in settings" "true" \
    "$(jq -r '.enabledPlugins["beta@market1"]' "$case_dir/user_settings.json")"
  assert_eq "interrupted: the record is cleared" "0" "$(wc -c <"$case_dir/pending-enable.txt" | tr -d ' ')"

  for self_source in directory github; do
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    catalog_plugin "$case_dir" market1 alpha 0.2.0
    proj=$(norm_path "$case_dir")
    src_path="$case_dir"
    command -v cygpath >/dev/null 2>&1 && src_path=$(cygpath -w "$src_path")
    write "$case_dir/installed_plugins.json" "{
      \"version\": 1,
      \"plugins\": {\"alpha@market1\": [{\"scope\": \"project\", \"projectPath\": \"$proj\", \"installPath\": \"$case_dir/cache/alpha\", \"version\": \"0.1.0\"}]}
    }"
    if [[ "$self_source" == directory ]]; then
      write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"directory\", \"path\": \"${src_path//\\/\\\\}\"}, \"installLocation\": \"${src_path//\\/\\\\}\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    else
      write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"autoUpdate\": true, \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    fi
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
    setup_case "$case_dir"
    EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1)
    report_of "$case_dir" --marketplace market1 --audit --install-new none
    assert_exit "self-sourced audit ($self_source): exit 0" 0 "$REPORT_RC"
    assert_eq "self-sourced audit ($self_source): no update is issued" "0" \
      "$(grep -c 'plugin update' "$case_dir/claude.log" || true)"
    if [[ "$self_source" == directory ]]; then
      assert_eq "self-sourced audit (directory): nothing in would_update" "0" \
        "$(jq -r '.marketplaces[0].in_repo.would_update | length' <<<"$REPORT_DIGEST")"
      assert_eq "self-sourced audit (directory): the record is reported as read live" \
        '[{"id":"alpha@market1","scope":"project","installed":"0.1.0"}]' \
        "$(jq -c '[.marketplaces[0].in_repo.live_read[] | del(.path)]' <<<"$REPORT_DIGEST")"
      assert_contains "self-sourced audit (directory): the report names the live read and the pin" "$REPORT_TEXT" \
        "  read live:  alpha@market1 (project) from "
      assert_contains "self-sourced audit (directory): and the pinned version" "$REPORT_TEXT" \
        "project record pinned at 0.1.0, which the CLI will not update"
      assert_eq "self-sourced audit (directory): the report predicts no in-repo update" "0" \
        "$(grep -c 'would run: claude plugin update alpha@market1 -s project' <<<"$REPORT_TEXT" || true)"
    else
      assert_eq "self-sourced audit (github): the update is still predicted" "1" \
        "$(jq -r '.marketplaces[0].in_repo.would_update | length' <<<"$REPORT_DIGEST")"
      assert_contains "self-sourced audit (github): the report says would run" "$REPORT_TEXT" \
        "would run: claude plugin update alpha@market1 -s project (installed 0.1.0)"
      assert_eq "self-sourced audit (github): no live read" "0" \
        "$(jq -r '.marketplaces[0].in_repo.live_read | length' <<<"$REPORT_DIGEST")"
    fi
  done
}

case_other_paths_and_catalog_move() {
  EXTRA_ENV=()
  needs_policy=none
  paths_fixture() {
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    catalog_plugin "$case_dir" market1 alpha 2.0.0
    catalog_plugin "$case_dir" market1 beta 2.0.0
    catalog_plugin "$case_dir" market1 delta 1.0.0
    mkdir -p "$case_dir/repoA/.claude" "$case_dir/plain/.claude" "$case_dir/home/.claude"
    printf '{"enabledPlugins":{}}\n' >"$case_dir/repoA/.claude/settings.json"
    printf '{"enabledPlugins":{}}\n' >"$case_dir/plain/.claude/settings.json"
    fixture_git "$case_dir/repoA" init -q -b main
    fixture_git "$case_dir/repoA" add -A
    fixture_git "$case_dir/repoA" commit -q -m fixture
    fixture_git "$case_dir/repoA" worktree add -q "$case_dir/wt" -b wt
    local a b p h w g
    a=$(norm_path "$case_dir/repoA") b=$(norm_path "$case_dir/plain") h=$(norm_path "$case_dir/home")
    w=$(norm_path "$case_dir/wt") g=$(norm_path "$case_dir/gone")
    p=$(norm_path "$case_dir/plain")
    write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [
        {\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"2.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$a\", \"installPath\": \"a\", \"version\": \"1.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$h\", \"installPath\": \"a\", \"version\": \"1.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$w\", \"installPath\": \"a\", \"version\": \"1.0.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$p\", \"installPath\": \"a\", \"version\": \"1.0.0\"}
      ],
      \"beta@market1\": [
        {\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"2.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$a\", \"installPath\": \"b\", \"version\": \"1.0.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$b\", \"installPath\": \"b\", \"version\": \"1.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$g\", \"installPath\": \"b\", \"version\": \"1.0.0\"}
      ],
      \"gamma@market1\": [{\"scope\": \"project\", \"projectPath\": \"$a\", \"installPath\": \"c\", \"version\": \"1.0.0\"}],
      \"delta@market1\": [{\"scope\": \"project\", \"projectPath\": \"$a\", \"installPath\": \"d\", \"version\": \"1.0.0\"}]
    }
  }"
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}, {"name": "gamma", "source": "gamma"}, {"name": "delta", "source": "delta"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
    setup_case "$case_dir"
  }
  cwd_calls() { cut -f1 "$case_dir/claude.log.cwd" 2>/dev/null | sed "s#^$case_dir/##" | sort | tr '\n' ' '; }

  paths_fixture
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_STUB_NEW_VERSION=2.0.0 CLAUDE_STUB_KEY_CWD=1
    CLAUDE_STUB_INEFFECTIVE_PATHS="$case_dir/wt" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --update-other-paths)
  assert_contains "journal: each CLI call records its duration" "$(cat "$(jq -r '.run_dir' <<<"$out")/journal.log")" "# elapsed "
  assert_eq "timings: the step has its own figure" "number" \
    "$(jq -r '.marketplaces[0].timings.other_paths | type' <<<"$out")"
  assert_eq "other paths: one call per lagging present record, from its own path, home included" \
    "home plain plain repoA repoA wt " "$(cwd_calls)"
  assert_not_contains "other paths: no call for a record without a catalog version" "$(cat "$case_dir/claude.log")" "gamma@market1"
  assert_not_contains "other paths: no call for a record at the catalog version" "$(cat "$case_dir/claude.log")" "delta@market1"
  assert_eq "other paths: each moved record is read back as updated" "5" \
    "$(jq -r '.marketplaces[0].other_paths.updated | length' <<<"$out")"
  assert_eq "other paths: the worktree record that did not move is reported, with its label" \
    "alpha@market1 project update ineffective, uninstall clears it" \
    "$(jq -r '.marketplaces[0].other_paths.not_moved[] | "\(.id) \(.scope) \(.label)"' <<<"$out")"
  assert_eq "other paths: no failure" "0" "$(jq -r '.marketplaces[0].other_paths.failed | length' <<<"$out")"
  assert_eq "divergences: nothing left for converge" "0" \
    "$(jq -r '.marketplaces[0].divergences | .actionable_here + .actionable_elsewhere' <<<"$out")"
  assert_eq "divergences: the worktree keeps its class, the absent path stays blocked" "1 1" \
    "$(jq -r '.marketplaces[0].divergences | "\(.in_worktrees) \(.blocked)"' <<<"$out")"
  assert_eq "user-home records: the record update moved is no longer listed" "0" \
    "$(jq -r '.marketplaces[0].user_home_records.total' <<<"$out")"
  assert_eq "stale project records: the absent path stays in its own section" "1" \
    "$(jq -r '.marketplaces[0].stale_project_records.total' <<<"$out")"
  report=$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")
  assert_eq "other paths: the report names the moved records" "5 record(s)" "$(row_value "$report" "updated in other paths")"
  assert_contains "other paths: and the worktree record that did not move" "$report" "did not move"

  paths_fixture
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_STUB_NEW_VERSION=2.0.0 CLAUDE_STUB_KEY_CWD=1 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "other paths off: no update call from any other path" "" "$(cwd_calls)"
  assert_eq "other paths off: the records and paths are counted" "6 4" \
    "$(jq -r '.marketplaces[0].other_paths.skipped | "\(.records) \(.paths)"' <<<"$out")"
  assert_eq "other paths off: the digest carries no per-record rows" "0" \
    "$(jq -r '.marketplaces[0].other_paths.would_update | length' <<<"$out")"
  assert_eq "other paths off: a pin the flag would move is not counted for converge" "0" \
    "$(jq -r '.marketplaces[0].divergences | .actionable_here + .actionable_elsewhere' <<<"$out")"
  assert_eq "other paths off: a home record the flag would move is not listed" "0" \
    "$(jq -r '.marketplaces[0].user_home_records.total' <<<"$out")"
  report=$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")
  assert_eq "other paths off: the report gives the count" "6 record(s) in 4 path(s), not updated" \
    "$(row_value "$report" "behind in other paths")"
  assert_eq "other paths off: and the remedy under it" "    remedy: /harness-ops:plugins sync --update-other-paths" \
    "$(grep -A1 '^  behind in other paths: ' <<<"$report" | sed -n 2p)"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 fpin 1.5.0
  mkdir -p "$case_dir/repoA/.claude" "$case_dir/home/.claude"
  printf '{"enabledPlugins":{}}\n' >"$case_dir/repoA/.claude/settings.json"
  fixture_git "$case_dir/repoA" init -q -b main
  fixture_git "$case_dir/repoA" add -A
  fixture_git "$case_dir/repoA" commit -q -m fixture
  fixture_git "$case_dir/repoA" worktree add -q "$case_dir/wt" -b wt
  write "$case_dir/installed_plugins.json" "$(jq -n --arg a "$(norm_path "$case_dir/repoA")" \
    --arg w "$(norm_path "$case_dir/wt")" --arg g "$(norm_path "$case_dir/gone")" --arg h "$(norm_path "$case_dir/home")" '
    def u: {scope: "user", installPath: "u", version: "2.0.0"};
    def p($path; $v): {scope: "project", projectPath: $path, installPath: "p", version: $v};
    {version: 1, plugins: {
      "apin@market1": [u, p($a; "1.0.0")],
      "bpin@market1": [u, p($w; "1.0.0")],
      "cpin@market1": [u, p($g; "1.0.0")],
      "dpin@market1": [u, p($h; "1.0.0")],
      "epin@market1": [u, p($h; "3.0.0"), p($a; "1.0.0")],
      "fpin@market1": [u, p($a; "1.0.0")]}}')"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" "$(jq -cn '{plugins: ([("apin", "bpin", "cpin", "dpin", "epin") | {name: .}] + [{name: "fpin", source: "fpin"}])}')"
  setup_case "$case_dir"
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_NEW_VERSION=2.0.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  post_report="$(jq -r '.run_dir' <<<"$out")/post.market1.json"
  assert_eq "highest: a home pin above every other record does not set it" "2.0.0" \
    "$(jq -r '.divergences[] | select(.id == "epin@market1") | .highest' "$post_report")"
  assert_eq "divergence split: sync counts actionable, worktree and blocked rows" "3 1 1" \
    "$(jq -r '.marketplaces[0].divergences | "\(.actionable_here + .actionable_elsewhere) \(.in_worktrees) \(.blocked)"' <<<"$out")"
  cross_plan=$(bash "$SCRIPT_DIR/converge-plan.sh" --from "$post_report")
  assert_eq "divergence split: converge classes the same report's pins" "3 1 1 1 0 6" \
    "$(jq -r '.counts | "\(.actionable) \(.worktree) \(.["blocked-absent"]) \(.["blocked-home"]) \(.["blocked-catalog"]) \(.rows)"' <<<"$cross_plan")"
  assert_eq "divergence split: converge folded per id, home rows aside, matches sync's counts" "3 1 1" \
    "$(jq -r '[.groups[].rows[] | select(.class != "blocked-home")] | group_by(.id)
      | map([.[].class] as $c | if any($c[]; . == "actionable" or . == "blocked-catalog") then "a"
                                elif any($c[]; . == "worktree") then "w" else "b" end)
      | "\(map(select(. == "a")) | length) \(map(select(. == "w")) | length) \(map(select(. == "b")) | length)"' <<<"$cross_plan")"
  assert_eq "divergence split: a home pin above the rest leaves one converge row, not a row toward it" "1" \
    "$(jq -r '[.groups[].rows[] | select(.id == "epin@market1")] | length' <<<"$cross_plan")"

  catalog_move_fixture() {
    case_dir=$(new_case_dir)
    catalog_plugin "$case_dir" market1 alpha 0.3.0
    write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
    setup_case "$case_dir"
  }
  catalog_move_fixture
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "catalog moved: zero on an unchanged catalog" "0" \
    "$(jq -r '.marketplaces[0].other_paths.catalog_moved' <<<"$out")"
  assert_not_contains "catalog moved: no row on an unchanged catalog" \
    "$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")" "catalog moved during this run"
  catalog_move_fixture
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1
    CLAUDE_STUB_MOVE_CATALOG="$case_dir/catalog/market1/alpha/.claude-plugin/plugin.json")
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "catalog moved: counts the id whose catalog version changed during the run" "1" \
    "$(jq -r '.marketplaces[0].other_paths.catalog_moved' <<<"$out")"
  assert_contains "catalog moved: the report names it" \
    "$(row_value "$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")" "catalog moved during this run")" \
    "1 plugin(s), records updated before the move lag it"
  catalog_move_fixture
  EXTRA_ENV=(CLAUDE_STUB_NEW_VERSION=0.3.0 CC_STUB_CLEAN=1 CLAUDE_STUB_MOVE_CATALOG_VERSION=0.0.1
    CLAUDE_STUB_MOVE_CATALOG="$case_dir/catalog/market1/alpha/.claude-plugin/plugin.json")
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "catalog regression: a backward move during the user sweep names the reads either side of it" \
    '{"interval":"mid->pre-install","rows":["alpha@market1 0.3.0 0.0.1"]}' \
    "$(jq -c '.marketplaces[0].catalog_regression' <<<"$out")"
  unsaved=""
  for label in pre-refresh pre mid pre-install pre-enable post; do
    [[ -f "$(jq -r '.run_dir' <<<"$out")/$label.market1.json" ]] || unsaved+=" $label"
  done
  assert_eq "snapshot ledger: a sync pass with no enable gap saves every declared read but Step 5's" \
    " pre-enable" "$unsaved"

  ledger_dir="$TEST_TMPDIR/ledger"
  ledger_of() {
    (
      # shellcheck disable=SC2034
      RUN_DIR="$ledger_dir"
      rm -rf "${ledger_dir:?}"
      mkdir -p "$ledger_dir"
      local label
      for label in $1; do printf '{}' >"$ledger_dir/$label.m.json"; done
      # shellcheck source=snapshot-ledger.sh
      source "$SCRIPT_DIR/snapshot-ledger.sh"
      snapshot_ledger_load "$STEPS_TABLE" || exit 1
      local latest as_of pairs
      snapshot_latest latest m
      snapshot_as_of as_of m "$2"
      snapshot_intervals pairs m
      printf '%s|%s|%s' "${latest##*/}" "${as_of##*/}" "$(tr '\n' ',' <<<"$pairs" | sed 's/,*$//')"
    )
  }
  assert_eq "snapshot ledger: a full sync or audit pass resolves latest to post and chains every read" \
    "post.m.json|mid.m.json|pre-refresh pre,pre mid,mid pre-install,pre-install pre-enable,pre-enable post" \
    "$(ledger_of "pre-refresh pre mid pre-install pre-enable post" mid)"
  assert_eq "snapshot ledger: a pass whose post read failed resolves latest to its last read" \
    "pre-enable.m.json|pre-install.m.json|pre-refresh pre,pre mid,mid pre-install,pre-install pre-enable" \
    "$(ledger_of "pre-refresh pre mid pre-install pre-enable" pre-install)"
  assert_eq "snapshot ledger: a re-entry with no enable gap bridges the skipped read" \
    "post.m.json|pre-install.m.json|pre-refresh pre,pre mid,mid pre-install,pre-install post" \
    "$(ledger_of "pre-refresh pre mid pre-install post" pre-install)"
  assert_eq "snapshot ledger: as of a read never taken is the next read saved" \
    "post.m.json|post.m.json|pre-refresh pre,pre post" \
    "$(ledger_of "pre-refresh pre post" mid)"
  assert_eq "snapshot ledger: a pass stopped after its first read has no interval" \
    "pre-refresh.m.json||" \
    "$(ledger_of "pre-refresh" pre)"
  assert_eq "snapshot ledger: an empty run directory resolves nothing" "||" "$(ledger_of "" pre)"

  offer_shape() {
    jq -r -n -L "$SCRIPT_DIR" --argjson n "$1" 'include "question-groups";
      [range(1; $n + 1)] | install_offer | map(map(length) | join("+")) | join(" | ")'
  }
  assert_eq "install offer: a gap of 1 is one call of one single-id question" "1" "$(offer_shape 1)"
  assert_eq "install offer: a gap of 4 is one full question" "4" "$(offer_shape 4)"
  assert_eq "install offer: a gap of 5 leaves a single-id question in the same call" "4+1" "$(offer_shape 5)"
  assert_eq "install offer: a gap of 13 is four questions in one call" "4+4+4+1" "$(offer_shape 13)"
  assert_eq "install offer: a gap of 17 needs a further call for the 17th" "4+4+4+4 | 1" "$(offer_shape 17)"
  assert_eq "install offer: ids keep catalog order across questions and calls" '[[["a","b","c","d"],["e"]]]' \
    "$(jq -c -n -L "$SCRIPT_DIR" 'include "question-groups"; ["a","b","c","d","e"] | install_offer')"
  assert_eq "install offer: an empty gap offers nothing" "[]" \
    "$(jq -c -n -L "$SCRIPT_DIR" 'include "question-groups"; [] | install_offer')"

  paths_fixture
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_STUB_KEY_CWD=1 CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --audit --update-other-paths)
  assert_eq "audit: no update call from any path" "" "$(cwd_calls)"
  assert_eq "audit: the forward updates are predicted" "6" \
    "$(jq -r '.marketplaces[0].other_paths.would_update | length' <<<"$out")"
  assert_eq "audit: a pin sync could update is not counted for converge" "0" \
    "$(jq -r '.marketplaces[0].divergences | .actionable_here + .actionable_elsewhere' <<<"$out")"
  assert_eq "audit: the worktree and the absent path keep their own counts" "1 1" \
    "$(jq -r '.marketplaces[0].divergences | "\(.in_worktrees) \(.blocked)"' <<<"$out")"
  assert_eq "audit: a home record sync could update is not listed" "0" \
    "$(jq -r '.marketplaces[0].user_home_records.total' <<<"$out")"

  paths_fixture
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_STUB_NEW_VERSION=2.0.0 CLAUDE_STUB_KEY_CWD=1
    CLAUDE_STUB_DIRTY_PATHS="$case_dir/repoA $case_dir/plain" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --update-other-paths)
  assert_eq "guard: one call in each path whose settings changed" "home plain repoA wt " "$(cwd_calls)"
  assert_eq "guard: both stops are failures naming the change" "2" \
    "$(jq -r '[.marketplaces[0].other_paths.failed[] | select(.reason | test("changed after this call"))] | length' <<<"$out")"
  assert_eq "guard: the untried records are reported as not tried" "2" \
    "$(jq -r '[.marketplaces[0].other_paths.failed[] | select(.reason | test("not tried"))] | length' <<<"$out")"
  assert_eq "guard: an untried present pin stays counted for converge" "1" \
    "$(jq -r '.marketplaces[0].divergences.actionable_elsewhere' <<<"$out")"
  report=$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")
  assert_contains "guard: the failure is under Action needed" "$report" "update stopped in"

  paths_fixture
  EXTRA_ENV=(HOME="$case_dir/home" CLAUDE_STUB_NEW_VERSION=2.0.0 CLAUDE_STUB_KEY_CWD=1
    CLAUDE_STUB_INEFFECTIVE_PATHS="$case_dir/plain" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal" --update-other-paths)
  assert_eq "other paths: a called record that did not move, outside a worktree or home, is a failure" \
    "alpha@market1 local|beta@market1 local" \
    "$(jq -r '[.marketplaces[0].other_paths.failed[] | select(.stopped == false) | "\(.id) \(.scope)"] | sort | join("|")' <<<"$out")"
  assert_eq "other paths: and its reason names the version left behind" \
    "the record did not move: still at 1.0.0, the catalog reads 2.0.0" \
    "$(jq -r '.marketplaces[0].other_paths.failed[0].reason' <<<"$out")"
  assert_eq "other paths: the paths that did move are still read back as updated" "4" \
    "$(jq -r '.marketplaces[0].other_paths.updated | length' <<<"$out")"
}

case_in_repo_guard_and_refresh_skip() {
  EXTRA_ENV=()
  needs_policy=none
  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 2.0.0
  catalog_plugin "$case_dir" market1 beta 2.0.0
  mkdir -p "$case_dir/proj/.claude"
  printf '{"enabledPlugins":{}}\n' >"$case_dir/proj/.claude/settings.json"
  proj=$(norm_path "$case_dir/proj")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"2.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$proj\", \"installPath\": \"a\", \"version\": \"1.0.0\"}],
      \"beta@market1\": [{\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"2.0.0\"},
        {\"scope\": \"project\", \"projectPath\": \"$proj\", \"installPath\": \"b\", \"version\": \"1.0.0\"}]
    }
  }"
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir/proj" CLAUDE_STUB_NEW_VERSION=2.0.0
    CLAUDE_STUB_DIRTY_FILE="$case_dir/proj/.claude/settings.json" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "in-repo guard: one project update call, then the step stops" "1" \
    "$(grep -c -- '-s project' "$case_dir/claude.log")"
  assert_eq "in-repo guard: the stopping call and the untried record are failures" "changed after this call|not tried" \
    "$(jq -r '[.marketplaces[0].in_repo.failed[] | select(.stopped == true) | .reason
      | if test("changed after this call") then "changed after this call" else "not tried" end] | join("|")' <<<"$out")"
  report=$(jq -r -f "$SCRIPT_DIR/render-report.jq" <<<"$out")
  assert_contains "in-repo guard: the stop is under Action needed" "$report" "update stopped in $proj"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 2.0.0
  catalog_plugin "$case_dir" market1 beta 2.0.0
  write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "beta@market1": true}}'
  mkdir -p "$case_dir/proj/.claude"
  printf '{"enabledPlugins":{}}\n' >"$case_dir/proj/.claude/settings.json"
  printf '{"enabledPlugins":{}}\n' >"$case_dir/proj/.claude/settings.local.json"
  printf '.claude/settings.local.json\n' >"$case_dir/proj/.gitignore"
  fixture_git "$case_dir/proj" init -q -b main
  fixture_git "$case_dir/proj" add -A
  fixture_git "$case_dir/proj" commit -q -m fixture
  proj=$(norm_path "$case_dir/proj")
  write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"2.0.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$proj\", \"installPath\": \"a\", \"version\": \"1.0.0\"}],
      \"beta@market1\": [{\"scope\": \"user\", \"installPath\": \"b\", \"version\": \"2.0.0\"},
        {\"scope\": \"local\", \"projectPath\": \"$proj\", \"installPath\": \"b\", \"version\": \"1.0.0\"}]
    }
  }"
  setup_case "$case_dir"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir/proj" CLAUDE_STUB_NEW_VERSION=2.0.0
    CLAUDE_STUB_DIRTY_FILE="$case_dir/proj/.claude/settings.local.json" CC_STUB_CLEAN=1)
  out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
  assert_eq "ignored local settings: git status shows no change under .claude/" "" \
    "$(git -C "$case_dir/proj" status --porcelain -- .claude/)"
  assert_eq "ignored local settings: one local update call, then the path stops" "1" \
    "$(grep -c -- '-s local' "$case_dir/claude.log")"
  assert_eq "ignored local settings: the stop and the untried record are failures" "2" \
    "$(jq -r '[.marketplaces[0].in_repo.failed[] | select(.stopped == true)] | length' <<<"$out")"

  CASE_NUM=$((CASE_NUM + 1))
  case_dir=$(new_case_dir)
  catalog_plugin "$case_dir" market1 alpha 0.3.0
  write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.3.0"}]}
  }'
  write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
  git init -q -b main "$case_dir/origin"
  printf 'one\n' >"$case_dir/origin/f"
  fixture_git "$case_dir/origin" add f
  fixture_git "$case_dir/origin" commit -q -m one
  git clone -q "$case_dir/origin" "$case_dir/mkt"
  origin_url=$(git -C "$case_dir/mkt" remote get-url origin)
  clone_head=$(git -C "$case_dir/mkt" rev-parse HEAD)
  known_mkt() {
    jq -n --arg loc "$case_dir/mkt" --arg url "$origin_url" --arg ref "$1" \
      '{market1: {source: ({source: "git", url: $url} + (if $ref == "" then {} else {ref: $ref} end)),
                  installLocation: $loc, lastUpdated: "2026-01-01T00:00:00Z"}}' \
      >"$case_dir/known_marketplaces.json"
  }
  skip_run() {
    : >"$case_dir/claude.log"
    run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal"
  }
  known_mkt ""
  setup_case "$case_dir"
  EXTRA_ENV=(CC_STUB_CLEAN=1)
  out=$(skip_run)
  rc=$?
  assert_exit "refresh skip: exit 0" 0 "$rc"
  assert_eq "refresh skip: no marketplace update call at the remote's commit" "0" \
    "$(grep -c 'plugin marketplace' "$case_dir/claude.log")"
  assert_eq "refresh skip: the digest names the commit and the ref asked for" "$clone_head HEAD" \
    "$(jq -r '.marketplaces[0].refresh.skipped | "\(.head) \(.ref)"' <<<"$out")"
  assert_eq "refresh skip: no exit status for a call not made" "null" \
    "$(jq -c '.marketplaces[0].refresh.rc' <<<"$out")"
  assert_eq "refresh skip: the check is timed as the marketplace update" "number" \
    "$(jq -r '.marketplaces[0].timings.marketplace_update | type' <<<"$out")"
  run_dir=$(jq -r '.run_dir' <<<"$out")
  assert_eq "refresh skip: the journal records the skip" "1" \
    "$(grep -c 'marketplace refresh skipped for market1' "$run_dir/journal.log")"
  assert_eq "refresh skip: the report says the refresh was skipped" \
    "skipped, the clone is at ${clone_head:0:12}, where origin HEAD points" "$(row_value "$(<"$run_dir/report.txt")" refresh)"

  known_mkt main
  out=$(skip_run)
  assert_eq "refresh skip: a ref pinned to the checked-out branch asks for that branch" "refs/heads/main" \
    "$(jq -r '.marketplaces[0].refresh.skipped.ref' <<<"$out")"

  known_mkt release
  out=$(skip_run)
  assert_eq "refresh skip: a ref pinned to another branch runs the refresh" "1" \
    "$(grep -c 'plugin marketplace update market1' "$case_dir/claude.log")"
  assert_eq "refresh skip: a refresh that ran records no skip" "null" \
    "$(jq -c '.marketplaces[0].refresh.skipped' <<<"$out")"

  known_mkt ""
  printf 'edited\n' >"$case_dir/mkt/f"
  out=$(skip_run)
  assert_eq "refresh skip: a modified tracked file runs the refresh" "1" \
    "$(grep -c 'plugin marketplace update market1' "$case_dir/claude.log")"
  git -C "$case_dir/mkt" checkout -q -- f

  printf 'left over\n' >"$case_dir/mkt/untracked"
  out=$(skip_run)
  assert_eq "refresh skip: an untracked file runs the refresh" "1" \
    "$(grep -c 'plugin marketplace update market1' "$case_dir/claude.log")"
  rm -f "$case_dir/mkt/untracked"

  known_mkt main
  jq '.market1.source.sha = "0000000"' "$case_dir/known_marketplaces.json" >"$case_dir/km.next" &&
    mv "$case_dir/km.next" "$case_dir/known_marketplaces.json"
  out=$(skip_run)
  assert_eq "refresh skip: a source key the check does not know runs the refresh" "1" \
    "$(grep -c 'plugin marketplace update market1' "$case_dir/claude.log")"
  known_mkt ""

  printf 'two\n' >"$case_dir/origin/f"
  fixture_git "$case_dir/origin" commit -q -am two
  out=$(skip_run)
  assert_eq "refresh skip: a remote that moved on runs the refresh" "1" \
    "$(grep -c 'plugin marketplace update market1' "$case_dir/claude.log")"
  assert_eq "refresh skip: and its exit status is recorded" "0" \
    "$(jq -c '.marketplaces[0].refresh.rc' <<<"$out")"
}

case_fleet_state_reuse() {
  EXTRA_ENV=()
  needs_policy=none
  reuse_case() {
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    catalog_plugin "$case_dir" market1 alpha 0.1.0
    write "$case_dir/installed_plugins.json" '{
    "version": 1,
    "plugins": {"alpha@market1": [{"scope": "user", "installPath": "y", "version": "0.1.0"}]}
  }'
    write "$case_dir/known_marketplaces.json" "{\"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true}}'
    mkdir -p "$case_dir/.claude"
    setup_case "$case_dir"
    find "$case_dir" -exec touch -d "@$(($(date +%s) - 60))" {} +
    write "$case_dir/stubs/fleet-state.sh" "#!/usr/bin/env bash
  printf '%s\n' \"\$*\" >>\"$case_dir/fs.log\"
  exec bash \"$SCRIPT_DIR/fleet-state.sh\" \"\$@\"
  "
    chmod +x "$case_dir/stubs/fleet-state.sh"
    : >"$case_dir/fs.log"
  }
  reuse_run() {
    EXTRA_ENV=(SYNC_RUN_FLEET_STATE="$case_dir/stubs/fleet-state.sh" CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1
      SYNC_FLEET_STATE_STORE_MARGIN_S=0 "$@")
    out=$(run_sync "$case_dir" --marketplace market1 --install-new none --journal-root "$case_dir/journal")
    run_dir=$(jq -r '.run_dir' <<<"$out")
    reads=$(grep -vcE -- '--from|--fingerprint' "$case_dir/fs.log")
  }
  pre_stored() { grep '^# fleet-state read pre: ' "$run_dir/journal.log" | sed 's/.*, exit [0-9]*, //'; }

  reuse_case
  reuse_run
  assert_eq "reuse: an unchanged fleet runs fleet-state.sh twice for five reads" "2" "$reads"
  assert_eq "reuse: the journal names each of the three reuses" "3" \
    "$(grep -c '^# fleet-state reuse ' "$run_dir/journal.log")"
  assert_contains "reuse: the journal names the read the report came from" \
    "$(cat "$run_dir/journal.log")" "# fleet-state reuse post: inputs unchanged since the pre read"
  assert_eq "reuse: the pre read of an unchanged fleet is stored" "stored for reuse" "$(pre_stored)"
  env FLEET_STATE_INSTALLED_JSON="$case_dir/installed_plugins.json" \
    FLEET_STATE_MARKETPLACES_JSON="$case_dir/known_marketplaces.json" \
    FLEET_STATE_USER_SETTINGS="$case_dir/user_settings.json" FLEET_STATE_CATALOG_DIR="$case_dir/catalog" \
    CLAUDE_PROJECT_DIR="$case_dir" bash "$SCRIPT_DIR/fleet-state.sh" --marketplace market1 >"$case_dir/fresh.json"
  assert_eq "reuse: a reused report has the bytes a fresh read gives" "same" \
    "$(cmp -s "$case_dir/fresh.json" "$run_dir/post.market1.json" && echo same || echo differ)"

  reuse_case
  reuse_run CLAUDE_STUB_REFRESH_STAMP=2026-02-02T00:00:00Z
  assert_eq "reuse: a rewritten input runs fleet-state.sh again" "2" "$reads"
  assert_eq "reuse: and the read after the rewrite sees it" "2026-02-02T00:00:00Z" \
    "$(jq -r '.marketplace.lastUpdated' "$run_dir/pre.market1.json")"

  reuse_case
  reuse_run CLAUDE_STUB_REFRESH_TOUCH="$case_dir/user_settings.json"
  assert_eq "reuse: an input whose mtime alone moved runs fleet-state.sh again" "2" "$reads"
  assert_contains "reuse: the journal names that read" "$(cat "$run_dir/journal.log")" "# fleet-state read pre: "

  reuse_case
  reuse_run CLAUDE_STUB_REFRESH_SETTINGS="$case_dir/.claude/settings.local.json"
  assert_eq "reuse: a created settings file runs fleet-state.sh again" "2" "$reads"
  assert_eq "reuse: and the read after it sees the new scope" "false" \
    "$(jq -r '.enabled["alpha@market1"]' "$run_dir/pre.market1.json")"

  reuse_case
  mv "$case_dir/user_settings.json" "$case_dir/user_settings.target.json"
  ln -s "$case_dir/user_settings.target.json" "$case_dir/user_settings.json"
  touch -h -d "@$(($(date +%s) - 60))" "$case_dir/user_settings.json"
  reuse_run CLAUDE_STUB_REFRESH_SETTINGS="$case_dir/user_settings.json"
  assert_eq "reuse: a write through a symlinked input runs fleet-state.sh again" "2" "$reads"
  assert_eq "reuse: and the read after it sees the target's new content" "false" \
    "$(jq -r '.enabled["alpha@market1"]' "$run_dir/pre.market1.json")"

  ask_case() {
    reuse_case
    catalog_plugin "$case_dir" market1 beta 0.1.0
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
    find "$case_dir" -exec touch -d "@$(($(date +%s) - 60))" {} +
    EXTRA_ENV=(SYNC_RUN_FLEET_STATE="$case_dir/stubs/fleet-state.sh" CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1
      SYNC_FLEET_STATE_STORE_MARGIN_S=0)
    out=$(run_sync "$case_dir" --marketplace market1 --install-new ask --journal-root "$case_dir/journal")
    run_dir=$(jq -r '.run_dir' <<<"$out")
    : >"$case_dir/fs.log"
    journal_lines=$(wc -l <"$run_dir/journal.log")
  }
  ask_case
  assert_eq "reuse: the ask pass stopped before install" "true" \
    "$(jq -r '.marketplaces[0].stopped_before_install' <<<"$out")"
  out=$(run_sync "$case_dir" --only-install "" --run-dir "$run_dir")
  assert_exit "reuse: the --only-install re-entry exits 0" 0 $?
  assert_eq "reuse: an --only-install re-entry that installs nothing runs no fleet-state.sh read" "0" \
    "$(grep -vcE -- '--from|--fingerprint' "$case_dir/fs.log")"
  assert_contains "reuse: the re-entry journals its gate read as a reuse of the first pass's pre read" \
    "$(tail -n +$((journal_lines + 1)) "$run_dir/journal.log")" \
    "# fleet-state reuse pre-install: inputs unchanged since the pre read"

  ask_case
  assert_eq "reuse: the ask pass stored its pre read" "stored for reuse" "$(pre_stored)"
  write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": false}}'
  out=$(run_sync "$case_dir" --only-install "" --run-dir "$run_dir")
  assert_exit "reuse: the re-entry after an input changed exits 0" 0 $?
  assert_eq "reuse: a re-entry after an input changed runs one fleet-state.sh read" "1" \
    "$(grep -vcE -- '--from|--fingerprint' "$case_dir/fs.log")"
  assert_eq "reuse: and its pre-install snapshot sees the change" "false" \
    "$(jq -r '.enabled["alpha@market1"]' "$run_dir/pre-install.market1.json")"

  mutate_stub() {
    write "$case_dir/stubs/fleet-state.sh" "#!/usr/bin/env bash
  printf '%s\n' \"\$*\" >>\"$case_dir/fs.log\"
  bash \"$SCRIPT_DIR/fleet-state.sh\" \"\$@\"
  rc=\$?
  if [[ \"\$*\" != *--from* && \"\$(grep -vcE -- '--from|--fingerprint' \"$case_dir/fs.log\")\" == 2 ]]; then
    $1
  fi
  exit \$rc
  "
    chmod +x "$case_dir/stubs/fleet-state.sh"
  }
  reuse_case
  write "$case_dir/.claude/settings.local.json" '{"enabledPlugins": {"alpha@market1": false}}'
  touch -d "@$(($(date +%s) - 60))" "$case_dir/.claude/settings.local.json"
  mutate_stub "rm '$case_dir/.claude/settings.local.json'"
  reuse_run CLAUDE_STUB_REFRESH_TOUCH="$case_dir/user_settings.json"
  assert_contains "reuse: a read during which an input is deleted is not stored" "$(pre_stored)" "not stored"
  assert_eq "reuse: and the post report no longer sees the deleted scope" "true" \
    "$(jq -r '.enabled["alpha@market1"]' "$run_dir/post.market1.json")"

  reuse_case
  write "$case_dir/local.json" '{"enabledPlugins": {"alpha@market1": false}}'
  touch -d "@$(($(date +%s) - 60))" "$case_dir/local.json"
  mutate_stub "mv '$case_dir/local.json' '$case_dir/.claude/settings.local.json'"
  reuse_run CLAUDE_STUB_REFRESH_TOUCH="$case_dir/user_settings.json"
  assert_contains "reuse: a read during which an old-mtime input is moved into place is not stored" \
    "$(pre_stored)" "not stored"
  assert_eq "reuse: and the post report sees the moved-in scope" "false" \
    "$(jq -r '.enabled["alpha@market1"]' "$run_dir/post.market1.json")"

  ctime_label="reuse: a read of an input whose ctime is under 2 s old is not stored"
  ctime_probe="$TEST_TMPDIR/ctime-probe.json"
  printf '{}' >"$ctime_probe"
  ctime_probe_x_before=$(find "$ctime_probe" -perm -u+x)
  chmod u+x "$ctime_probe"
  if [[ -z "$ctime_probe_x_before" && -n "$(find "$ctime_probe" -perm -u+x)" ]]; then
    reuse_case
    reuse_run CLAUDE_STUB_REFRESH_TOUCH="$case_dir/user_settings.json" \
      CLAUDE_STUB_REFRESH_CHMOD="$case_dir/installed_plugins.json" SYNC_FLEET_STATE_STORE_MARGIN_S= \
      CLAUDE_STUB_REFRESH_PAUSE=3
    assert_contains "$ctime_label" "$(pre_stored)" "not stored"
  else
    printf 'SKIP: %s (chmod u+x does not turn on the owner execute bit on this host, so the stub cannot move a ctime alone)\n' "$ctime_label"
  fi
}

case_run_record() {
  EXTRA_ENV=()
  needs_policy=none
  RUN_RECORD_DECL="$SCRIPT_DIR/run-record.json"
  record_case_a() {
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    catalog_plugin "$case_dir" market1 alpha 0.3.0
    catalog_plugin "$case_dir" market1 beta 0.2.0
    catalog_plugin "$case_dir" market2 gamma 0.1.0
    local p
    p=$(norm_path "$case_dir")
    write "$case_dir/installed_plugins.json" "{
    \"version\": 1,
    \"plugins\": {
      \"alpha@market1\": [{\"scope\": \"user\", \"installPath\": \"a\", \"version\": \"0.1.0\"},
                          {\"scope\": \"project\", \"projectPath\": \"$p\", \"installPath\": \"a\", \"version\": \"0.1.0\"}],
      \"gamma@market2\": [{\"scope\": \"user\", \"installPath\": \"g\", \"version\": \"0.1.0\"}]
    }
  }"
    write "$case_dir/known_marketplaces.json" "{
    \"market1\": {\"source\": {\"source\": \"github\", \"repo\": \"e/m\"}, \"installLocation\": \"$case_dir/mkt\", \"lastUpdated\": \"2026-01-01T00:00:00Z\"},
    \"market2\": {\"source\": {\"source\": \"github\", \"repo\": \"e/n\"}, \"installLocation\": \"$case_dir/mkt2\", \"lastUpdated\": \"2026-02-01T00:00:00Z\"}}"
    write "$case_dir/catalog/market1.json" '{"plugins": [{"name": "alpha", "source": "alpha"}, {"name": "beta", "source": "beta"}]}'
    write "$case_dir/catalog/market2.json" '{"plugins": [{"name": "gamma", "source": "gamma"}]}'
    write "$case_dir/user_settings.json" '{"enabledPlugins": {"alpha@market1": true, "gamma@market2": true}}'
    setup_case "$case_dir"
    EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CLAUDE_STUB_UPDATE_FAIL_ID=alpha@market1
      CLAUDE_STUB_REFRESH_FAIL_MP=market2 CC_STUB_CLEAN=1)
    out=$(run_sync "$case_dir" --all --install-new all --allow-downgrade --source-pull never --pull-source market1 \
      --quiet-auto-update market1 --update-other-paths --journal-root "$case_dir/journal")
    run_dir=$(jq -r '.run_dir' <<<"$out")
  }
  record_case_b() {
    CASE_NUM=$((CASE_NUM + 1))
    case_dir=$(new_case_dir)
    golden_fixture "$case_dir" 0.1.0 0.5.0 true
    git init -q -b main "$case_dir/origin"
    printf 'one\n' >"$case_dir/origin/f"
    fixture_git "$case_dir/origin" add f
    fixture_git "$case_dir/origin" commit -q -m one
    git clone -q "$case_dir/origin" "$case_dir/mkt"
    jq -n --arg loc "$case_dir/mkt" --arg url "$(git -C "$case_dir/mkt" remote get-url origin)" \
      '{market1: {source: {source: "git", url: $url}, installLocation: $loc, lastUpdated: "2026-03-01T00:00:00Z"}}' \
      >"$case_dir/known_marketplaces.json"
    EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1)
    out=$(run_sync "$case_dir" --marketplace market1 --install-new bogus --source-pull bogus \
      --journal-root "$case_dir/journal")
    run_dir=$(jq -r '.run_dir' <<<"$out")
  }
  record_echo() {
    rm -f "$case_dir/echo.json"
    EXTRA_ENV+=(SYNC_RUN_RECORD_ECHO="$case_dir/echo.json")
    out2=$(run_sync "$case_dir" --only-install "" --run-dir "$run_dir" "$@")
    EXTRA_ENV=("${EXTRA_ENV[@]:0:${#EXTRA_ENV[@]}-1}")
  }
  record_mismatches() {
    jq -r -n --slurpfile d "$RUN_RECORD_DECL" --slurpfile r "$1" --slurpfile e "$2" '
      ($d[0].run | keys[] | select($r[0].run[.] != $e[0].run[.]) | "run.\(.)"),
      ($r[0].marketplaces | keys[] as $m | $d[0].marketplace | keys[]
       | select($r[0].marketplaces[$m][.] != $e[0].marketplaces[$m][.]) | "\($m).\(.)")'
  }

  record_case_a
  assert_eq "run record: the first pass writes run.json" "true" "$([[ -f "$run_dir/run.json" ]] && echo true || echo false)"
  assert_eq "run record: the first pass leaves none of the retired re-entry files" "" \
    "$(cd "$run_dir" && ls flags.json first-pass-run.json first-pass.market1.json other-paths.market1.json install-held.market1 2>/dev/null)"
  record_echo
  assert_eq "run record: an all-target re-entry restores every declared field" "" \
    "$(record_mismatches "$run_dir/run.json" "$case_dir/echo.json")"
  assert_eq "run record: the all-target re-entry reports no record error" "[]" \
    "$(jq -c '[.errors[] | select(contains("run record"))]' <<<"$out2")"
  assert_eq "run record: the hold survives the re-entry from the record" "all-target" \
    "$(jq -r '.marketplaces[] | select(.name == "market1") | .install_held' <<<"$out2")"
  record_a="$TEST_TMPDIR/record-a.json"
  cp "$run_dir/run.json" "$record_a"
  mv "$run_dir/run.json" "$run_dir/run.json.kept"
  record_echo --render
  assert_contains "run record: a missing record is a run error in the digest" "$(head -n 1 <<<"$out2" | jq -r '.errors[]')" \
    "run record unusable (run.json is missing)"
  assert_contains "run record: and the report shows it" "$out2" "run record unusable (run.json is missing)"
  record_default="$case_dir/echo.json"
  cp "$record_default" "$TEST_TMPDIR/record-default.json"
  record_default="$TEST_TMPDIR/record-default.json"
  printf '{' >"$run_dir/run.json"
  record_echo
  assert_contains "run record: a corrupt record is a run error in the digest" "$(jq -r '.errors[]' <<<"$out2")" \
    "run record unusable (run.json is not valid JSON)"
  jq 'del(.run.install_new) | .marketplaces.market1.errors = "x"' "$run_dir/run.json.kept" >"$run_dir/run.json"
  record_echo
  assert_contains "run record: a record missing a field names it" "$(jq -r '.errors[]' <<<"$out2")" \
    "fields missing or of the wrong type: run.install_new, marketplaces.market1.errors"
  assert_eq "run record: an unusable record restores no first-pass flag" "ask" "$(jq -r '.install_new' <<<"$out2")"
  jq 'del(.marketplaces.market2)' "$run_dir/run.json.kept" >"$run_dir/run.json"
  record_echo
  assert_eq "run record: a marketplace with no record entry says so in its block" "1" \
    "$(jq '[.marketplaces[] | select(.name == "market2") | .errors[] | select(contains("no first-pass entry"))] | length' <<<"$out2")"
  jq '.marketplaces.market1.errors = ["read failed (exit 3): first\nsecond"]' "$run_dir/run.json.kept" >"$run_dir/run.json"
  record_echo
  assert_eq "run record: a multi-line error restores as one entry" '["read failed (exit 3): first\nsecond"]' \
    "$(jq -c '.marketplaces.market1.errors' "$case_dir/echo.json")"

  record_case_b
  record_echo
  assert_eq "run record: a withheld-downgrade re-entry restores every declared field" "" \
    "$(record_mismatches "$run_dir/run.json" "$case_dir/echo.json")"
  assert_eq "run record: the refresh skip survives the re-entry" "true" \
    "$(jq -r '.marketplaces[0].refresh.skipped != null' <<<"$out2")"
  EXTRA_ENV=(CLAUDE_PROJECT_DIR="$case_dir" CC_STUB_CLEAN=1 CLAUDE_CODE_REMOTE=true)
  record_echo
  assert_eq "run record: an autonomous re-entry still forces the pull policy off" \
    "never autonomous session (CLAUDE_CODE_REMOTE set)" \
    "$(jq -r '.source_pull' <<<"$out2") $(jq -r '.run.source_pull_off' "$case_dir/echo.json")"
  assert_eq "run record: and keeps the first pass's invalid values named" "bogus bogus" \
    "$(jq -r '"\(.install_new_invalid) \(.source_pull_invalid)"' <<<"$out2")"
  assert_eq "run record: every declared field is set off its default by one of the two first passes" "" \
    "$(jq -r -n --slurpfile d "$RUN_RECORD_DECL" --slurpfile a "$record_a" --slurpfile b "$run_dir/run.json" \
      --slurpfile z "$record_default" '
      ($z[0].marketplaces | to_entries[0].value) as $zm
      | ($d[0].run | keys[] | select(. as $k | all($a[0], $b[0]; .run[$k] == $z[0].run[$k])) | "run.\(.)"),
        ($d[0].marketplace | keys[]
         | select(. as $k | all($a[0], $b[0]; all(.marketplaces[]; .[$k] == $zm[$k]))) | "marketplace.\(.)")')"
}

CASE_GROUPS=(
  core_sync_audit
  parallel_sweep
  downgrade_and_ask_fail
  install_policies
  projection_and_all
  noop_and_self_update
  timings
  render_core
  json_text_and_moved
  render_stale_and_reentry
  render_ask_and_hold
  render_needs_and_layout
  divergences_and_unset_config
  render_audit_and_errors
  source_checkout_and_ff
  cli_edge_cases
  disabled_installs
  delisted_and_cache
  pending_enable_and_self_sourced
  other_paths_and_catalog_move
  in_repo_guard_and_refresh_skip
  fleet_state_reuse
  run_record
)

usage() {
  cat <<'EOF'
usage: sync-run.test.sh [--list] [--jobs N] [--filter GLOB] [--shard I/N] [group ...]

Environment:
  SYNC_RUN_TEST_JOBS    parallel worker count (default: auto, up to 6 on Windows / 8 on Linux; 1 for serial)
  SYNC_RUN_TEST_FILTER  glob matched against group names (for example "*render*")
  SYNC_RUN_TEST_CASES   space-separated group names to run
  SYNC_RUN_TEST_SHARD   1-based shard I/N (for example 1/4)
EOF
}

default_jobs() {
  local cpus=4 cap=8
  case "$(uname -s 2>/dev/null || true)" in
    MINGW* | MSYS* | CYGWIN*) cap=6 ;;
    *) ;;
  esac
  if [[ -n "${NUMBER_OF_PROCESSORS:-}" && "${NUMBER_OF_PROCESSORS}" =~ ^[0-9]+$ ]]; then
    cpus="$NUMBER_OF_PROCESSORS"
  elif command -v nproc >/dev/null 2>&1; then
    cpus=$(nproc 2>/dev/null || echo 4)
  fi
  ((cpus < 1)) && cpus=1
  ((cpus > cap)) && cpus=$cap
  printf '%d' "$cpus"
}

JOBS="${SYNC_RUN_TEST_JOBS:-}"
FILTER="${SYNC_RUN_TEST_FILTER:-}"
SHARD="${SYNC_RUN_TEST_SHARD:-}"
LIST_ONLY=0
SELECTED_ARGS=()
if [[ -n "${SYNC_RUN_TEST_CASES:-}" ]]; then
  read -r -a SELECTED_ARGS <<<"$SYNC_RUN_TEST_CASES"
fi

while (($# > 0)); do
  case "$1" in
    --list)
      LIST_ONLY=1
      shift
      ;;
    --jobs | -j)
      (($# >= 2)) || {
        printf '%s requires a value\n' "$1" >&2
        exit 2
      }
      JOBS="$2"
      shift 2
      ;;
    --filter)
      (($# >= 2)) || {
        printf '%s requires a value\n' "$1" >&2
        exit 2
      }
      FILTER="$2"
      shift 2
      ;;
    --shard)
      (($# >= 2)) || {
        printf '%s requires a value\n' "$1" >&2
        exit 2
      }
      SHARD="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      SELECTED_ARGS+=("$@")
      break
      ;;
    -*)
      printf 'unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
    *)
      SELECTED_ARGS+=("$1")
      shift
      ;;
  esac
done

listed=" "
for g in "${CASE_GROUPS[@]}"; do
  if [[ "$listed" == *" $g "* ]]; then
    printf 'group %s is listed twice\n' "$g" >&2
    exit 2
  fi
  if ! declare -F "case_$g" >/dev/null; then
    printf 'group %s is listed but no case_%s is defined\n' "$g" "$g" >&2
    exit 2
  fi
  listed+="$g "
done
for f in $(compgen -A function case_); do
  if [[ "$listed" != *" ${f#case_} "* ]]; then
    printf '%s is defined but not in CASE_GROUPS, so no run executes it\n' "$f" >&2
    exit 2
  fi
done

if ((LIST_ONLY == 1)); then
  printf '%s\n' "${CASE_GROUPS[@]}"
  exit 0
fi

RUN_GROUPS=()
if ((${#SELECTED_ARGS[@]} > 0)); then
  for g in "${SELECTED_ARGS[@]}"; do
    if [[ "$listed" != *" $g "* ]]; then
      printf 'unknown group: %s (run with --list to see valid groups)\n' "$g" >&2
      exit 2
    fi
    RUN_GROUPS+=("$g")
  done
else
  RUN_GROUPS=("${CASE_GROUPS[@]}")
fi

if [[ -n "$FILTER" ]]; then
  FILTERED_GROUPS=()
  for g in "${RUN_GROUPS[@]}"; do
    # shellcheck disable=SC2053  # FILTER is an intentional glob pattern
    [[ "$g" == $FILTER ]] && FILTERED_GROUPS+=("$g")
  done
  RUN_GROUPS=("${FILTERED_GROUPS[@]}")
fi

if [[ -n "$SHARD" ]]; then
  if [[ ! "$SHARD" =~ ^([0-9]+)/([0-9]+)$ ]]; then
    printf 'invalid shard %s: expected I/N (1-based)\n' "$SHARD" >&2
    exit 2
  fi
  shard_idx="${BASH_REMATCH[1]}"
  shard_total="${BASH_REMATCH[2]}"
  if ((shard_idx < 1 || shard_total < 1 || shard_idx > shard_total)); then
    printf 'invalid shard %s: index must be in 1..%d\n' "$SHARD" "$shard_total" >&2
    exit 2
  fi
  SHARDED_GROUPS=()
  for ((i = 0; i < ${#RUN_GROUPS[@]}; i++)); do
    (((i % shard_total) + 1 == shard_idx)) && SHARDED_GROUPS+=("${RUN_GROUPS[i]}")
  done
  RUN_GROUPS=("${SHARDED_GROUPS[@]}")
fi

if ((${#RUN_GROUPS[@]} == 0)); then
  printf 'no test groups matched the selection\n' >&2
  exit 2
fi

if [[ -z "$JOBS" ]]; then
  JOBS=$(default_jobs)
fi
if [[ ! "$JOBS" =~ ^[0-9]+$ ]] || ((JOBS < 1)); then
  printf 'invalid jobs value: %s\n' "$JOBS" >&2
  exit 2
fi

run_group_worker() {
  local g="$1" g_dir="$2"
  TEST_TMPDIR="$g_dir"
  CASE_NUM=0
  FAILED=0
  "case_$g"
  printf '%d\n' "$FAILED" >"$g_dir.failed"
  ((FAILED == 0))
}

if ((JOBS == 1 || ${#RUN_GROUPS[@]} == 1)); then
  for g in "${RUN_GROUPS[@]}"; do
    TEST_TMPDIR="$SUITE_TMPDIR/group-$g"
    mkdir -p "$TEST_TMPDIR"
    CASE_NUM=0
    "case_$g"
  done
else
  pids=()
  active=0
  for g in "${RUN_GROUPS[@]}"; do
    g_dir="$SUITE_TMPDIR/group-$g"
    mkdir -p "$g_dir"
    run_group_worker "$g" "$g_dir" >"$g_dir.out" 2>"$g_dir.err" &
    # shellcheck disable=SC2031  # background worker PID belongs to this shell
    pids+=($!)
    active=$((active + 1))
    if ((active >= JOBS)); then
      wait -n 2>/dev/null || wait "${pids[0]}"
      active=$((active - 1))
    fi
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || true
  done
  for g in "${RUN_GROUPS[@]}"; do
    g_dir="$SUITE_TMPDIR/group-$g"
    cat "$g_dir.out"
    cat "$g_dir.err" >&2
    g_failed=1
    if [[ -f "$g_dir.failed" ]]; then
      g_failed=$(tr -d '\r\n' <"$g_dir.failed")
      [[ "$g_failed" =~ ^[0-9]+$ ]] || g_failed=1
    fi
    FAILED=$((FAILED + g_failed))
  done
fi

if ((FAILED > 0)); then
  printf '\n%d test(s) failed\n' "$FAILED" >&2
  exit 1
fi
printf '\nAll tests passed (%d group(s))\n' "${#RUN_GROUPS[@]}"
