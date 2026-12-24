#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit-permission-state/scripts/*.sh plugins/harness-config/skills/audit-permission-state/scripts/*.awk  # the terminal cases copy every script in the dir
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/permission-merge.sh"
STATE_SCRIPT="$SCRIPT_DIR/permission-state.sh"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

export PERMISSION_STATE_OSTYPE=linux-gnu

merge() { printf '%s\n' "$1" | bash "$SCRIPT" --merge-only; }

CROSS_KIND=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings allow Bash(git status)
rule project settings deny Bash(git status)
EOF
)
OUT=$(merge "$CROSS_KIND")
assert_eq "cross-kind contest yields exactly one effective record" 1 "$(count_matching "$OUT" '^effective .*Bash\(git status\)$')"
assert_contains "the deny wins" "$OUT" "effective deny scopes=project precedence_basis=evaluation-order Bash(git status)"
assert_contains "the beaten allow is reported inert" "$OUT" "inert allow scopes=user outranked_by=deny Bash(git status)"

REVERSE=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings deny Bash(git push)
rule project settings allow Bash(git push)
EOF
)
OUT=$(merge "$REVERSE")
assert_contains "a user-level deny blocks a project-level allow" "$OUT" "effective deny scopes=user precedence_basis=evaluation-order Bash(git push)"
assert_contains "the project allow is inert, not the winner" "$OUT" "inert allow scopes=project outranked_by=deny Bash(git push)"

ASK=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings allow WebFetch
rule project settings ask WebFetch
EOF
)
OUT=$(merge "$ASK")
assert_contains "ask outranks allow" "$OUT" "effective ask scopes=project precedence_basis=evaluation-order WebFetch"
assert_contains "the allow beneath an ask is inert" "$OUT" "inert allow scopes=user outranked_by=ask WebFetch"

SAME_KIND=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule managed file deny Read(./.env)
rule user settings deny Read(./.env)
rule project settings deny Read(./.env)
EOF
)
OUT=$(merge "$SAME_KIND")
assert_eq "same-kind duplication yields one effective record" 1 "$(count_matching "$OUT" '^effective .*Read')"
assert_contains "every contributing scope is named" "$OUT" "effective deny scopes=managed,user,project precedence_basis=merged-across-scopes Read(./.env)"
assert_not_contains "nothing is reported as beaten when nothing lost" "$OUT" "inert"

BOTH=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings deny Bash(curl *)
rule project settings deny Bash(curl *)
rule project settings allow Bash(curl *)
EOF
)
OUT=$(merge "$BOTH")
assert_contains "both mechanics are cited when both applied" "$OUT" "precedence_basis=evaluation-order+merged-across-scopes"

BARE=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file deny Bash
rule user settings allow Bash(git status)
rule user settings deny Bash(rm *)
EOF
)
OUT=$(merge "$BARE")
assert_contains "the bare deny itself is effective" "$OUT" "effective deny scopes=managed precedence_basis=uncontested Bash"
assert_contains "a scoped allow under a bare deny is inert" "$OUT" "inert allow scopes=user removed_by=deny@Bash Bash(git status)"
assert_contains "a scoped deny under a bare deny is moot too" "$OUT" "inert deny scopes=user removed_by=deny@Bash Bash(rm *)"
assert_eq "removal leaves exactly one effective record for the tool" 1 "$(count_matching "$OUT" '^effective .*Bash')"
assert_contains "removal is announced, not just implied" "$OUT" "removes Bash from the model context entirely"

END_CONV=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file deny EndConversation
rule user settings allow EndConversation(x)
EOF
)
OUT=$(merge "$END_CONV")
assert_not_contains "EndConversation is exempt from bare-name removal" "$OUT" "removed_by"
assert_contains "its scoped rule stays effective" "$OUT" "effective allow scopes=user precedence_basis=uncontested EndConversation(x)"

BARE_ASK=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings ask WebFetch
rule project settings allow WebFetch(domain:example.com)
EOF
)
OUT=$(merge "$BARE_ASK")
assert_contains "a scoped allow under a whole-tool ask is inert" "$OUT" "inert allow scopes=project outranked_by=ask@WebFetch WebFetch(domain:example.com)"
assert_eq "and it is not also reported effective" 0 "$(count_matching "$OUT" '^effective .*WebFetch\(')"

MIXED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule managed file deny Read(./.env)
rule user settings allow Bash(git status)
rule project settings deny Bash(git status)
rule user settings allow Bash(npm test)
rule project settings allow Bash(npm test)
rule project settings ask Bash(rm *)
EOF
)
OUT=$(merge "$MIXED")
assert_eq "every effective record carries a precedence_basis" \
  "$(count_matching "$OUT" '^effective ')" "$(count_matching "$OUT" '^effective .* precedence_basis=')"
assert_eq "four distinct rule texts, four effective records" 4 "$(count_matching "$OUT" '^effective ')"
assert_not_contains "inert records never carry a basis they did not earn" \
  "$(printf '%s\n' "$OUT" | grep '^inert ')" "precedence_basis"
assert_contains "the invisible command-line scope is stated" "$OUT" "CAVEAT: the command-line scope"
assert_contains "the exact-text limitation states its error direction" "$OUT" "over-reporting allow"

DUP_SURFACE=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
managed dropin-file:10-first.json present /policy/managed-settings.d/10-first.json
rule managed file deny Read(./.env)
rule managed dropin-file:10-first.json deny Read(./.env)
EOF
)
OUT=$(merge "$DUP_SURFACE")
assert_contains "one scope, however many of its surfaces carry the rule" "$OUT" "scopes=managed precedence_basis=uncontested Read(./.env)"

SPACED=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
rule user settings allow Bash(git commit -m *)
EOF
)
OUT=$(merge "$SPACED")
assert_contains "spaces inside a rule are preserved" "$OUT" "precedence_basis=uncontested Bash(git commit -m *)"

STATUSES=$(
  cat <<'EOF'
managed registry skipped -
managed plist not-applicable -
user settings absent /fx/home/.claude/settings.json
project settings invalid-json /proj/.claude/settings.json
local settings unreadable /proj/.claude/settings.local.json
startdir-local settings not-applicable /start/.claude/settings.local.json
EOF
)
OUT=$(merge "$STATUSES")
assert_eq "one caveat per surface that could not be read" 3 "$(count_matching "$OUT" '^CAVEAT: .*could not be read')"
assert_contains "a skipped surface is named" "$OUT" "managed registry (skipped)"
assert_contains "invalid JSON is not an empty scope" "$OUT" "project settings (invalid-json)"
assert_not_contains "an absent scope raises no caveat" "$OUT" "user settings (absent)"
assert_not_contains "a not-applicable scope raises no caveat" "$OUT" "not-applicable"

NO_MANAGED=$(
  cat <<'EOF'
managed file absent /policy/managed-settings.json
managed remote-cache absent /fx/home/.claude/remote-settings.json
user settings present /fx/home/.claude/settings.json
rule user settings deny Read(./.env)
EOF
)
OUT=$(merge "$NO_MANAGED")
assert_eq "one mod caveat line is printed" 1 "$(count_matching "$OUT" '^CAVEAT: mods: ')"
assert_contains "the caveat bounds deny rules by the guard" "$OUT" "only where the built-in sec-default guard loads"
assert_contains "the caveat names the calls no deny rule covers" "$OUT" '$.fs or $.process'
assert_contains "no managed file: the guard is not seated by managed settings" "$OUT" "Guard on this machine: not seated by managed settings"
WITH_MANAGED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
EOF
)
assert_contains "a managed file present: the guard is seated" "$(merge "$WITH_MANAGED")" "Guard on this machine: seated (managed settings present: file)"
assert_contains "an unread managed surface: the guard state is unknown" "$(merge 'managed registry skipped -')" "Guard on this machine: unknown"
assert_contains "no managed records: the guard state is not read" "$(merge 'user settings present /u')" "Guard on this machine: not read"
OMITS_GUARD=$(printf '%s\n' "$WITH_MANAGED" 'conf managed file prependPluginsNamesGuard false')
OUT=$(merge "$OMITS_GUARD")
assert_contains "managed prependPlugins without the guard: not seated" "$OUT" "Guard on this machine: not seated (managed prependPlugins does not name sec-default@builtin)"
assert_not_contains "managed prependPlugins without the guard: never seated" "$OUT" "Guard on this machine: seated"
NAMES_GUARD=$(printf '%s\n' "$WITH_MANAGED" 'conf managed dropin-file:10-a.json prependPluginsNamesGuard false' 'conf managed file prependPluginsNamesGuard true')
assert_contains "one managed prependPlugins naming the guard: seated" "$(merge "$NAMES_GUARD")" "Guard on this machine: seated (managed settings present: file)"
OVERRIDE=$(printf '%s\n' "$WITH_MANAGED" 'conf managed file modsOverrideDenyRules true')
assert_contains "managed allowModsToOverrideDenyRules: deny rules not final" "$(merge "$OVERRIDE")" "seated (managed settings present: file), but managed allowModsToOverrideDenyRules is true, so a user's mod can approve a call a deny rule refuses"
OVERRIDE_OFF=$(printf '%s\n' "$WITH_MANAGED" 'conf managed file modsOverrideDenyRules true' 'conf managed dropin-file:10-a.json modsOverrideDenyRules false')
assert_not_contains "a later drop-in turning the override off wins" "$(merge "$OVERRIDE_OFF")" "allowModsToOverrideDenyRules is true"
OVERRIDE_BACK_ON=$(printf '%s\n' "$OVERRIDE_OFF" 'conf managed dropin-file:20-b.json modsOverrideDenyRules true')
assert_contains "a still later drop-in turning it back on wins" "$(merge "$OVERRIDE_BACK_ON")" "allowModsToOverrideDenyRules is true"
assert_not_contains "a user-scope override does not change the guard state" "$(merge "$(printf '%s\n' "$WITH_MANAGED" 'conf user settings modsOverrideDenyRules true')")" "allowModsToOverrideDenyRules is true"
assert_contains "a present plist: its contents are not read" "$(merge 'managed plist present com.anthropic.claudecode')" "seated (managed settings present: plist; the plist's prependPlugins and guard options are not read)"
assert_contains "an invalid managed registry value: the guard state is unknown" "$(merge 'managed registry invalid-json HKCU')" "Guard on this machine: unknown"
CACHE_SKIPPED=$(printf '%s\n' 'managed file absent /policy/managed-settings.json' 'managed remote-cache skipped -' 'user settings present /u')
assert_contains "a skipped remote cache does not make the guard state unknown" "$(merge "$CACHE_SKIPPED")" "Guard on this machine: not seated by managed settings"
CACHE_PRESENT=$(printf '%s\n' 'managed file absent /policy/managed-settings.json' 'managed remote-cache present /r' 'user settings present /u')
assert_contains "a present remote cache points to a sign-in" "$(merge "$CACHE_PRESENT")" "a server-managed cache is present"

rc=0
err_out=$(printf '' | bash "$SCRIPT" --merge-only 2>&1) || rc=$?
assert_exit "exit 2 on empty input" 2 "$rc"
assert_contains "the empty-input error says why" "$err_out" "no scope records on input"

rc=0
printf 'NOTE: a note and nothing else\n' | bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_exit "notes alone are not scope records" 2 "$rc"

rc=0
err_out=$(bash "$SCRIPT" --bogus </dev/null 2>&1) || rc=$?
assert_exit "exit 2 on an unknown argument" 2 "$rc"
assert_contains "the unknown argument is named" "$err_out" "unknown argument"

rc=0
help_out=$(bash "$SCRIPT" --help </dev/null 2>&1) || rc=$?
assert_exit "--help exits 0" 0 "$rc"
assert_contains "--help documents the merge-only mode" "$help_out" "--merge-only"

PASS_IN=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
NOTE: something the operator must know
rule user settings allow Bash(ls)
EOF
)
OUT=$(printf '%s\n' "$PASS_IN" | bash "$SCRIPT")
assert_contains "the reader's surface records pass through" "$OUT" "user settings present"
assert_contains "the reader's notes pass through" "$OUT" "NOTE: something the operator must know"
assert_contains "the merge section follows them" "$OUT" "effective allow scopes=user"
OUT=$(merge "$PASS_IN")
assert_not_contains "--merge-only drops the input records" "$OUT" "NOTE: something the operator"

CONF_IN=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
conf user settings classifyAllShell true
rule user settings allow Bash(npm test)
EOF
)
OUT=$(merge "$CONF_IN")
assert_contains "--merge-only preserves conf records" "$OUT" "conf user settings classifyAllShell true"
OUT=$(printf '%s\n' "$CONF_IN" | bash "$SCRIPT")
assert_contains "and so does the default pass-through" "$OUT" "conf user settings classifyAllShell true"

CARVE=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
rule user settings deny Read(./.env)
rule project settings deny Read(*.env)
rule project settings deny Read(!.env)
rule project settings ask Edit(!)
EOF
)
OUT=$(merge "$CARVE")
assert_contains "a project carve-out is reported against its own source" "$OUT" "carveout deny source=project:settings Read(!.env)"
assert_contains "it does not cancel another file's deny" "$OUT" "effective deny scopes=user precedence_basis=uncontested Read(./.env)"
assert_eq "a carve-out is never an effective rule" 0 "$(count_matching "$OUT" '^effective .*\(!')"
assert_contains "a bare ! carve-out is tagged as the known gap" "$OUT" "carveout ask source=project:settings bare Edit(!)"

if command -v jq >/dev/null 2>&1; then
  FX="$TEST_TMPDIR/fx"
  mkdir -p "$FX/proj/.claude" "$FX/home/.claude" "$FX/policy/managed-settings.d" "$FX/startdir/.claude"
  jq -n '{permissions:{allow:["Bash(git status)"],deny:["WebFetch"]}}' >"$FX/proj/.claude/settings.json"
  jq -n '{permissions:{allow:["Bash(npm test)"]}}' >"$FX/proj/.claude/settings.local.json"
  jq -n '{permissions:{allow:["Bash(npm test)","WebFetch"]}}' >"$FX/home/.claude/settings.json"
  jq -n '{permissions:{deny:["Read(./.env)"]}}' >"$FX/policy/managed-settings.json"
  jq -n '{permissions:{allow:["Bash(ls)"]}}' >"$FX/startdir/.claude/settings.local.json"

  read_and_merge() {
    state_env "$FX/home" "$FX/proj" "$FX/startdir" "$FX/policy/managed-settings.json" \
      bash "$STATE_SCRIPT" | bash "$SCRIPT" --merge-only
  }
  E2E=$(read_and_merge)

  assert_contains "the project deny beats both allows of the same tool" "$E2E" "effective deny scopes=project precedence_basis=evaluation-order WebFetch"
  assert_contains "the user allow of that tool is inert" "$E2E" "inert allow scopes=user outranked_by=deny WebFetch"
  assert_contains "a rule at user and local scope merges without an election" "$E2E" "effective allow scopes=user,local precedence_basis=merged-across-scopes Bash(npm test)"
  assert_contains "the start-directory copy contributes its own rules" "$E2E" "scopes=startdir-local precedence_basis=uncontested Bash(ls)"
  assert_contains "managed policy contributes" "$E2E" "scopes=managed precedence_basis=uncontested Read(./.env)"
  assert_eq "every end-to-end effective record carries a basis" \
    "$(count_matching "$E2E" '^effective ')" "$(count_matching "$E2E" 'precedence_basis=')"
  assert_contains "a plain managed file seats the guard end to end" "$E2E" "Guard on this machine: seated (managed settings present: file)."

  guard_e2e() {
    jq -n "$1" >"$FX/policy/managed-settings.json"
    read_and_merge
  }
  assert_contains "the reader carries a prependPlugins that omits the guard" \
    "$(guard_e2e '{prependPlugins:["acme-guard@acme"]}')" "Guard on this machine: not seated (managed prependPlugins"
  assert_contains "the reader accepts the guard under either id" \
    "$(guard_e2e '{prependPlugins:["acme-guard@acme","cc-plugin-sec-default@builtin"]}')" "Guard on this machine: seated (managed settings present: file)."
  assert_contains "the reader carries the managed deny override" \
    "$(guard_e2e '{prependPlugins:["sec-default@builtin"],pluginConfigs:{"cc-plugin-sec-default@builtin":{options:{allowModsToOverrideDenyRules:true}}}}')" \
    "but managed allowModsToOverrideDenyRules is true"
else
  pass "end-to-end reader merge (skipped — jq not installed)"
fi

EMPTY_IN=$(
  cat <<'EOF'
managed file absent <managed>/managed-settings.json
user settings present <userhome>/.claude/settings.json
project settings present <proj>/.claude/settings.json
EOF
)
OUT_EMPTY=$(printf '%s\n' "$EMPTY_IN" | bash "$SCRIPT")
assert_contains "an empty plane still reports a summary" "$OUT_EMPTY" "merge summary allow=0 ask=0 deny=0"
assert_contains "and says every scope was read" "$OUT_EMPTY" "status=read"

COUNT_IN=$(
  cat <<'EOF'
user settings present <userhome>/.claude/settings.json
project settings present <proj>/.claude/settings.json
rule user settings allow Bash(npm test)
rule user settings allow Bash(git status)
rule project settings ask Bash(git push *)
rule project settings deny Read(./.env)
EOF
)
OUT_COUNT=$(printf '%s\n' "$COUNT_IN" | bash "$SCRIPT")
assert_contains "the summary counts each kind" "$OUT_COUNT" "merge summary allow=2 ask=1 deny=1"

assert_not_contains "the summary field is not named inert" "$OUT_COUNT" "inert="

UNREAD_MERGE=$(
  cat <<'EOF'
managed file unreadable <managed>/managed-settings.json
user settings present <userhome>/.claude/settings.json
rule user settings deny Bash(rm -rf:*)
EOF
)
OUT_UNREAD_MERGE=$(printf '%s\n' "$UNREAD_MERGE" | bash "$SCRIPT")
assert_contains "an unread scope makes the merge incomplete" "$OUT_UNREAD_MERGE" "status=incomplete"

COUNTED_DENY=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
rule user settings deny Bash
rule user settings allow Bash(git status)
EOF
)
OUT=$(merge "$COUNTED_DENY")
assert_eq "the whole-tool deny branch emits one inert record" 1 "$(count_matching "$OUT" '^inert ')"
assert_contains "and the summary counts it" "$OUT" "beaten=1"

COUNTED_ASK=$(
  cat <<'EOF'
user settings present /fx/home/.claude/settings.json
rule user settings ask Bash
rule user settings allow Bash(git status)
EOF
)
OUT=$(merge "$COUNTED_ASK")
assert_eq "the whole-tool ask branch emits one inert record" 1 "$(count_matching "$OUT" '^inert ')"
assert_contains "and the summary counts that too" "$OUT" "beaten=1"

LOCKED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
conf managed file allowManagedPermissionRulesOnly true
rule managed file deny Read(./.env)
rule user settings allow Bash(npm test)
rule user settings deny Bash
EOF
)
OUT=$(merge "$LOCKED")
assert_contains "the lock caveat names --allowedTools as ignored" "$OUT" "--allowedTools is ignored"
assert_contains "and keeps --disallowedTools" "$OUT" "--disallowedTools"
assert_contains "the managed deny stays effective" "$OUT" "effective deny scopes=managed"
assert_contains "the user allow is ignored" "$OUT" "ignored_by=allowManagedPermissionRulesOnly Bash(npm test)"
assert_contains "a user whole-tool deny is ignored too" "$OUT" "ignored_by=allowManagedPermissionRulesOnly Bash"
assert_not_contains "a user whole-tool deny does not remove the tool" "$OUT" "removes Bash from the model context"

OUT=$(merge "$LOCKED
conf managed dropin-file:50-b.json allowManagedPermissionRulesOnly false")
assert_not_contains "a later drop-in that turns the lock off is followed" "$OUT" "ignored_by=allowManagedPermissionRulesOnly"
OUT=$(merge "$LOCKED
conf managed dropin-file:50-b.json allowManagedPermissionRulesOnly \"false\"")
assert_not_contains "a quoted false is read as false" "$OUT" "ignored_by=allowManagedPermissionRulesOnly"
OUT=$(merge "$LOCKED
conf managed dropin-file:50-b.json allowManagedPermissionRulesOnly \"yes\"")
assert_contains "an unreadable lock value is read as on" "$OUT" "ignored_by=allowManagedPermissionRulesOnly"
for value in '"true"' '"yes"' 1; do
  OUT=$(merge "${LOCKED/RulesOnly true/RulesOnly $value}")
  assert_contains "$value as the only lock value turns the lock on" "$OUT" "ignored_by=allowManagedPermissionRulesOnly Bash(npm test)"
done

OUT=$(merge "$LOCKED
rule managed file ask WebFetch
rule user settings ask WebFetch
rule managed file allow WebFetch(domain:example.com)
rule user settings ask Bash
rule managed file allow Bash(ls)")
assert_contains "a managed whole-tool ask keeps its note under the lock" "$OUT" "NOTE: ask WebFetch names the whole tool"
assert_contains "and still outranks a scoped managed allow" "$OUT" "inert allow scopes=managed outranked_by=ask@WebFetch WebFetch(domain:example.com)"
assert_not_contains "a user whole-tool ask has no note under the lock" "$OUT" "NOTE: ask Bash"
assert_contains "and leaves a scoped managed allow effective" "$OUT" "effective allow scopes=managed precedence_basis=uncontested Bash(ls)"

if script -qec true /dev/null </dev/null >/dev/null 2>&1; then
  on_terminal() {
    local cmd
    printf -v cmd '%q ' bash "$1"
    CLAUDE_PLUGIN_ROOT="$SCRIPT_DIR/../../.." script -qec "$cmd" /dev/null </dev/null 2>&1 | tr -d '\r'
    return "${PIPESTATUS[0]}"
  }
  LONE="$TEST_TMPDIR/lone"
  mkdir -p "$LONE"
  cp "$SCRIPT_DIR"/*.{sh,awk} "$LONE/"
  rm "$LONE/permission-state.sh"
  for stage in "permission-merge merge" "permission-plane-lint lint" "managed-conformance report on"; do
    rc=0
    OUT=$(on_terminal "$LONE/${stage%% *}.sh") || rc=$?
    assert_exit "${stage%% *} on a terminal without the inventory script exits 2" 2 "$rc"
    assert_eq "and says what it could not do" "ERROR: cannot read $LONE/permission-state.sh — nothing to ${stage#* }" "$OUT"
  done
  rm "$LONE/permission-merge.sh"
  rc=0
  OUT=$(on_terminal "$LONE/automode-entry-diff.sh") || rc=$?
  assert_exit "the entry diff on a terminal without the merge script exits 2" 2 "$rc"
  assert_eq "and names the merge script" "ERROR: cannot read $LONE/permission-merge.sh — nothing to diff" "$OUT"

  printf '#!/usr/bin/env bash\nprintf "user settings present /fx\\nrule user settings allow Bash(ls)\\n"\n' >"$LONE/permission-state.sh"
  cp "$SCRIPT" "$LONE/"
  OUT=$(on_terminal "$LONE/permission-merge.sh")
  assert_contains "on a terminal the merge runs the inventory itself" "$OUT" "effective allow scopes=user precedence_basis=uncontested Bash(ls)"
else
  # prereq-ok: only util-linux script(1) can give a stage a terminal for its input
  echo "SKIP: no usable script(1); the terminal-input cases did not run" >&2
fi

report_and_exit
