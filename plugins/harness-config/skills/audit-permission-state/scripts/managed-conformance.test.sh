#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/managed-conformance.sh"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

report() { printf '%s\n' "$1" | bash "$SCRIPT"; }

FIXTURE=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
project settings present /proj/.claude/settings.json
conf managed file autoModePresent true
rule managed file deny Read(./.env)
rule user settings allow Bash(npm test)
EOF
)
OUT=$(report "$FIXTURE")
assert_contains "a managed deny is reported enforced" "$OUT" "managed enforced deny Read(./.env)"
assert_contains "a managed autoMode section is reported loosenable" "$OUT" "managed loosenable autoMode"
assert_contains "and the loosenable finding names the remedy" "$OUT" "use permissions.deny in managed settings"
assert_contains "the summary counts both sides" "$OUT" "enforced=1 loosenable=1"

NEUTRAL=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file deny Read(./.env)
rule managed file deny WebFetch
rule managed file allow Bash(git status)
rule user settings allow Bash(npm test)
EOF
)
OUT=$(report "$NEUTRAL")
leaked=0
while IFS= read -r line; do
  case "$line" in
    "managed enforced deny "*)
      rule="${line#managed enforced deny }"
      grep -qF -- "$rule" <<<"$NEUTRAL" || {
        leaked=1
        printf '  leaked rule not present in input: %s\n' "$rule" >&2
      }
      ;;
    *) ;;
  esac
done < <(printf '%s\n' "$OUT")
assert_eq "every rule the report prints came from a file it read" 0 "$leaked"
assert_not_contains "the report never prescribes a rule to add" "$OUT" "should contain"
assert_not_contains "nor recommends one" "$OUT" "recommend"

OUTRANKED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file allow Bash(npm test)
rule user settings deny Bash(npm test)
EOF
)
OUT=$(report "$OUTRANKED")
assert_contains "a managed allow beaten by a lower deny is loosenable" "$OUT" "managed loosenable rule the managed allow rule Bash(npm test)"
assert_contains "the finding names the scope that beat it" "$OUT" "in scope(s) user"
assert_contains "and cites the mechanic rather than asserting it" "$OUT" "evaluation order (deny, then ask, then allow)"
assert_not_contains "it is not also reported enforced" "$OUT" "managed enforced allow Bash(npm test)"

ASK_BEATEN=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
project settings present /proj/.claude/settings.json
rule managed file ask WebFetch
rule project settings deny WebFetch
EOF
)
OUT=$(report "$ASK_BEATEN")
assert_contains "a managed ask beaten by a lower deny is loosenable" "$OUT" "managed loosenable rule the managed ask rule WebFetch"

UNBEATEN=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file allow Bash(git status)
rule user settings allow Bash(npm test)
EOF
)
OUT=$(report "$UNBEATEN")
assert_contains "an unbeaten managed allow is enforced" "$OUT" "managed enforced allow Bash(git status)"

DENY_CHALLENGED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file deny Read(./.env)
rule user settings allow Read(./.env)
EOF
)
OUT=$(report "$DENY_CHALLENGED")
assert_contains "a managed deny stays enforced against a lower allow" "$OUT" "managed enforced deny Read(./.env)"
assert_eq "and nothing about it is called loosenable" 0 "$(count_matching "$OUT" 'loosenable rule.*Read')"

WHOLE_TOOL=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file allow Bash(npm test)
rule user settings deny Bash
EOF
)
OUT=$(report "$WHOLE_TOOL")
assert_contains "a whole-tool deny beneath a managed allow makes it loosenable" "$OUT" "managed loosenable rule the managed allow rule Bash(npm test)"
assert_contains "and the finding names it as whole-tool" "$OUT" "whole-tool deny rule (Bash)"
assert_not_contains "it is never also reported enforced" "$OUT" "managed enforced allow Bash(npm test)"

WHOLE_ASK=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file allow WebFetch(domain:example.com)
rule user settings ask WebFetch
EOF
)
OUT=$(report "$WHOLE_ASK")
assert_contains "a whole-tool ask does the same" "$OUT" "whole-tool ask rule (WebFetch)"

UNRELATED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
user settings present /fx/home/.claude/settings.json
rule managed file allow Bash(git status)
rule user settings deny WebFetch
EOF
)
OUT=$(report "$UNRELATED")
assert_contains "a whole-tool deny for another tool changes nothing" "$OUT" "managed enforced allow Bash(git status)"

LOCKED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
conf managed file disableAutoMode "disable"
EOF
)
OUT=$(report "$LOCKED")
assert_contains "a correctly-typed lock-out is enforced" "$OUT" "managed enforced lockout disableAutoMode"

MISTYPED=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
conf managed file permissions.disableAutoMode true
EOF
)
OUT=$(report "$MISTYPED")
assert_contains "a mistyped lock-out is loosenable, not enforced" "$OUT" "managed loosenable lockout permissions.disableAutoMode"
assert_contains "and says plainly that auto mode is not disabled" "$OUT" "auto mode is NOT disabled"

UNREAD=$(
  cat <<'EOF'
managed file present /policy/managed-settings.json
managed registry skipped -
managed plist unreadable com.anthropic.claudecode
rule managed file deny Read(./.env)
EOF
)
OUT=$(report "$UNREAD")
assert_eq "one note per surface that could not be read" 2 "$(count_matching "$OUT" 'MANAGED-NOTE: the managed surface')"
assert_contains "an unread surface is not evidence of absence" "$OUT" "not evidence that no policy is deployed"
assert_contains "server-managed settings are disclosed on every run" "$OUT" "remote-settings.json"
assert_contains "server-managed settings are disclosed on every run" "$OUT" "no local path"
assert_contains "managed-policy diagnosis routes to /status" "$OUT" "Organization policy"

NO_POLICY=$(
  cat <<'EOF'
managed file absent /policy/managed-settings.json
managed dropin-dir absent /policy/managed-settings.d
managed registry not-applicable -
managed plist not-applicable -
user settings present /fx/home/.claude/settings.json
rule user settings allow Bash(npm test)
EOF
)
OUT=$(report "$NO_POLICY")
assert_contains "no local policy is stated explicitly" "$OUT" "status=no-local-policy"
assert_eq "and no conformance claim is made" 0 "$(count_matching "$OUT" '^managed enforced')"

CORRUPT=$(
  cat <<'EOF'
managed file invalid-json /policy/managed-settings.json
managed dropin-dir absent /policy/managed-settings.d
managed registry not-applicable -
managed plist not-applicable -
user settings present /fx/home/.claude/settings.json
rule user settings allow Bash(npm test)
EOF
)
OUT=$(report "$CORRUPT")
assert_contains "a corrupt managed file is reported unread" "$OUT" "the managed surface file (invalid-json) was NOT read"
assert_contains "and the status says incomplete, not absent" "$OUT" "status=incomplete"
assert_contains "and explicitly not as absence of policy" "$OUT" "not evidence that no policy is deployed"
assert_not_contains "it is never reported as no local policy" "$OUT" "status=no-local-policy"

LOCKED='managed file present /policy/managed-settings.json
managed dropin-dir absent /policy/managed-settings.d
conf managed file allowManagedPermissionRulesOnly true
rule managed file allow Bash(ls)
rule user settings deny Bash(ls)'
OUT=$(report "$LOCKED")
assert_contains "under the managed lock a lower rule cannot outrank a managed one" "$OUT" "managed enforced allow Bash(ls)"
OUT=$(report "$LOCKED
conf managed dropin-file:50-b.json allowManagedPermissionRulesOnly false")
assert_contains "a later drop-in that turns the lock off is followed" "$OUT" "managed loosenable rule the managed allow rule Bash(ls)"
for value in '"true"' '"yes"' 1 null; do
  OUT=$(report "$LOCKED
conf managed dropin-file:50-b.json allowManagedPermissionRulesOnly $value")
  assert_contains "a later drop-in value of $value leaves the lock on" "$OUT" "managed enforced allow Bash(ls)"
done
for value in '"true"' '"yes"' 1; do
  OUT=$(report "${LOCKED/RulesOnly true/RulesOnly $value}")
  assert_contains "$value as the only lock value turns the lock on" "$OUT" "managed enforced allow Bash(ls)"
done
for value in false '"false"' null; do
  OUT=$(report "${LOCKED/RulesOnly true/RulesOnly $value}")
  assert_contains "$value as the only lock value leaves the lock off" "$OUT" "managed loosenable rule the managed allow rule Bash(ls)"
done
OUT=$(report "$LOCKED
conf managed registry allowManagedPermissionRulesOnly false")
assert_contains "a merged registry false does not loosen the file's lock" "$OUT" "managed enforced allow Bash(ls)"

OUT=$(report 'managed file absent /policy/managed-settings.json
managed dropin-dir present /policy/managed-settings.d
user settings present /fx/home/.claude/settings.json')
assert_contains "an empty drop-in directory is not a policy" "$OUT" "status=no-local-policy"

rc=0
err=$(printf '' | bash "$SCRIPT" 2>&1) || rc=$?
assert_exit "exit 2 on empty input" 2 "$rc"
assert_contains "the error refuses to report on an unread policy" "$err" "never read"

rc=0
err=$(bash "$SCRIPT" --bogus </dev/null 2>&1) || rc=$?
assert_exit "exit 2 on an unknown argument" 2 "$rc"

rc=0
help=$(bash "$SCRIPT" --help </dev/null 2>&1) || rc=$?
assert_exit "--help exits 0" 0 "$rc"
assert_contains "--help states the read-only construction" "$help" "read-only by construction"

report_and_exit
