#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-cross-domain.sh plugins/guardrails/hooks/run-guards.sh

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=block-cross-domain-fixtures.sh
source "$HOOK_DIR/block-cross-domain-fixtures.sh"

NO_MAP="$TEST_TMPDIR/no-map"
mkdir -p "$NO_MAP"

PARSE_CREATIONS=7
PARSE_EXECVE=2
strace_census() {
  local log="$TEST_TMPDIR/strace.log"
  CENSUS_RC=0
  (cd "$NEUTRAL" && env -u HOOK_TELEMETRY_SINK -u GUARDRAILS_CROSS_DOMAIN_TRACE CLAUDE_PROJECT_DIR= \
    CLAUDE_PLUGIN_DATA="$3" HOME="$HOME_DIR" \
    strace -f -e trace=clone,clone3,fork,vfork,execve -o "$log" \
    bash "$HOOK_DIR/run-guards.sh" "$2" <<<"$1" >/dev/null 2>&1) || CENSUS_RC=$?
  CENSUS_CREATIONS=$(grep -E '(clone3?|v?fork)\(' "$log" | grep -v CLONE_THREAD | grep -cE '= [0-9]+$|<unfinished \.\.\.>$')
  CENSUS_EXECVE=$(grep -cE '(execve\(|<\.\.\. execve resumed>).* = 0$' "$log")
}
census_share() {
  local payload noop_cre noop_exe
  payload=$(MSYS_NO_PATHCONV=1 jq -nc --arg c "$1" --arg d "$A_ROOT/repo" \
    '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')
  strace_census "$payload" "$TEST_TMPDIR/noop-guard.sh" "$2"
  noop_cre=$CENSUS_CREATIONS
  noop_exe=$CENSUS_EXECVE
  strace_census "$payload" block-cross-domain.sh "$2"
  SHARE_RC=$CENSUS_RC
  SHARE_CREATIONS=$((CENSUS_CREATIONS - noop_cre))
  SHARE_EXECVE=$((CENSUS_EXECVE - noop_exe))
}
if command -v strace >/dev/null 2>&1 && strace -o /dev/null -e trace=execve true 2>/dev/null; then
  printf '#!/usr/bin/env bash\nexit 0\n' >"$TEST_TMPDIR/noop-guard.sh"
  CENSUS="$TEST_TMPDIR/census"
  write_map "$CENSUS" "$MAP"

  census_share 'git status --short' "$NO_MAP"
  assert_exit "strace: no map: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: no map: the guard's process creations" 0 "$SHARE_CREATIONS"
  assert_eq "strace: no map: the guard's execve count" 0 "$SHARE_EXECVE"

  census_share 'git status --short' "$CENSUS"
  assert_exit "strace: a map not yet compiled: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: a map not yet compiled: jq and mv are the two creations" 2 "$SHARE_CREATIONS"
  assert_eq "strace: a map not yet compiled: jq and mv are the two execve" 2 "$SHARE_EXECVE"

  census_share 'git status --short' "$CENSUS"
  assert_eq "strace: compiled map, nothing named: the guard's process creations" 0 "$SHARE_CREATIONS"
  assert_eq "strace: compiled map, nothing named: the guard's execve count" 0 "$SHARE_EXECVE"

  census_share "ls $B_ROOT/repo" "$CENSUS"
  assert_exit "strace: compiled map, another domain's root: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: compiled map, another domain's root parsed and denied (plain words): zero creations" 0 "$SHARE_CREATIONS"
  assert_eq "strace: compiled map, another domain's root parsed and denied (plain words): zero execve" 0 "$SHARE_EXECVE"

  census_share "ls $B_ROOT/repo && true" "$CENSUS"
  assert_exit "strace: compiled map, compound command targeting another domain's root: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: compiled map, compound command parsed and denied: the guard's process creations are one parse" "$PARSE_CREATIONS" "$SHARE_CREATIONS"
  assert_eq "strace: compiled map, compound command parsed and denied: the guard's execve count are one parse" "$PARSE_EXECVE" "$SHARE_EXECVE"

  census_share "git remote add origin git@example.invalid:beta-org/repo.git" "$CENSUS"
  assert_exit "strace: compiled map, an identity position denied: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: compiled map, an identity position denied (plain words): zero creations" 0 "$SHARE_CREATIONS"
  assert_eq "strace: compiled map, an identity position denied (plain words): zero execve" 0 "$SHARE_EXECVE"

  census_share "gh pr list" "$CENSUS"
  assert_exit "strace: compiled map, gh without its directory denied: exit 0" 0 "$SHARE_RC"
  assert_eq "strace: compiled map, gh without its directory denied (plain words): zero creations" 0 "$SHARE_CREATIONS"
  assert_eq "strace: compiled map, gh without its directory denied (plain words): zero execve" 0 "$SHARE_EXECVE"

  for data in "$NO_MAP" "$CENSUS"; do
    census_share "git config --global user.email dev@example.invalid" "$data"
    assert_exit "strace: an identity write denied ($data): exit 0" 0 "$SHARE_RC"
    assert_eq "strace: an identity write denied ($data, plain words): zero creations" 0 "$SHARE_CREATIONS"
    assert_eq "strace: an identity write denied ($data, plain words): zero execve" 0 "$SHARE_EXECVE"
  done
else
  echo "ok: process-creation pins skipped (no working strace on this host)"
fi

report
