#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/secret-pattern-detection.sh
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/secret-pattern-detection.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

unset CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ALLOWED_ROOTS \
  CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_SKIP_GITIGNORED CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH

AWS_TOKEN='AKIA''IOSFODNN7EXAMPLE'
GH_PAT="gh""p_$(printf 'a%.0s' {1..36})"
SLACK_TOKEN='xox''b-1234567890123-9876543210987'
STRIPE_TOKEN='sk_live''_abcdefghij1234567890'
OPENAI_BARE_KEY="sk""-$(printf 'A%.0s' {1..25})"
FIXTURE="$TEST_TMPDIR/fixture.txt"

# shellcheck source=../lib/secret-detection/secret-patterns.sh
source "$HOOK_DIR/../lib/secret-detection/secret-patterns.sh"
assert_eq "prefilter: one needle entry per pattern" "${#SECRET_PATTERNS[@]}" "${#SECRET_NEEDLES[@]}"
# cant-fail-ok: pins SECRET_PATTERNS so a pattern edit fails here until SECRET_NEEDLES is rechecked.
PINNED_PATTERNS=(
  '(AKIA|ASIA|ABIA|ACCA)[A-Z0-9]{16}'
  'ghp_[0-9a-zA-Z]{36}'
  'gho_[0-9a-zA-Z]{36}'
  'gh[us]_[0-9a-zA-Z]{36}'
  '(^|[^A-Za-z0-9_])ghs_[A-Za-z0-9._-]{36,}|ghs_([0-9]+_)?eyJ[A-Za-z0-9._-]{20,}'
  'github_pat_[0-9a-zA-Z_]{82}'
  'glpat-[0-9a-zA-Z_-]{20}'
  'xoxb-[0-9]{10,13}-[0-9]{10,13}'
  'xox[pe]-[0-9]{10,13}-'
  '[sr]k_(test|live|prod)_[0-9a-zA-Z]{10,99}'
  'sk-(proj|svcacct|admin)-[A-Za-z0-9_-]{20,}'
  'sk-[A-Za-z0-9]{20,}'
  '-----BEGIN [A-Z ]*PRIVATE KEY-----'
)
assert_eq "prefilter: SECRET_PATTERNS match the list SECRET_NEEDLES was checked against (recheck the needles, then update this list)" \
  "$(printf '%s\n' "${PINNED_PATTERNS[@]}")" "$(printf '%s\n' "${SECRET_PATTERNS[@]}")"
NEEDLE_SAMPLES=(
  "$AWS_TOKEN"
  "$GH_PAT"
  "gh""o_$(printf 'a%.0s' {1..36})"
  "gh""u_$(printf 'a%.0s' {1..36})"
  " gh""s_abc.def-$(printf 'b%.0s' {1..30})"
  "github""_pat_$(printf 'c%.0s' {1..82})"
  "gl""pat-$(printf 'd%.0s' {1..20})"
  "$SLACK_TOKEN"
  "xo""xe-1234567890-"
  "$STRIPE_TOKEN"
  "sk""-admin-ab_cd-$(printf 'f%.0s' {1..14})"
  "$OPENAI_BARE_KEY"
  "-----BEGIN RSA ""PRIVATE KEY-----"
)
for i in "${!SECRET_PATTERNS[@]}"; do
  if LC_ALL=C grep -qE -- "${SECRET_PATTERNS[i]}" < <(printf '%s' "${NEEDLE_SAMPLES[i]-}"); then
    ok "prefilter: sample $i matches its pattern"
  else
    bad "prefilter: sample $i does not match ${SECRET_PATTERNS[i]}"
  fi
  if secrets::may_match "x ${NEEDLE_SAMPLES[i]-} y"; then
    ok "prefilter: pattern $i (${SECRET_LABELS[i]}) passes its sample to grep"
  else
    bad "prefilter: pattern $i (${SECRET_LABELS[i]}) drops a matching sample"
  fi
done
for clean in "hello world" "task-list, risk-free and disk-usage" "sk""-$(printf 'g%.0s' {1..19})" "akia lowercase"; do
  if secrets::may_match "$clean"; then
    bad "prefilter: '$clean' should skip grep"
  else
    ok "prefilter: '$clean' skips grep"
  fi
done
printf -v LONG_CLEAN '%*s' "$((SECRET_NEEDLE_MAX_LEN + 1))" ""
assert_exit "prefilter: clean text over the length cap goes to grep" 0 \
  "$(secrets::may_match "$LONG_CLEAN" && echo 0 || echo 1)"
assert_exit "prefilter: clean text at the length cap skips grep" 1 \
  "$(secrets::may_match "${LONG_CLEAN:1}" && echo 0 || echo 1)"
assert_exit "prefilter: any_match finds the AWS key" 0 "$(secrets::any_match "k = $AWS_TOKEN" && echo 0 || echo 1)"
assert_exit "prefilter: any_match passes clean text" 1 "$(secrets::any_match "k = hello" && echo 0 || echo 1)"
assert_exit "prefilter: any_match finds a key on a last line with no newline" 0 "$(secrets::any_match $'a\nk = '"$AWS_TOKEN" && echo 0 || echo 1)"
assert_exit "prefilter: any_match finds a key beside the old fixed end marker" 0 \
  "$(secrets::any_match $'secrets-any-match-feed-end-7f3c\nk = '"$AWS_TOKEN" && echo 0 || echo 1)"
assert_exit "prefilter: any_match finds a key in text that copies its marker shape" 0 \
  "$(secrets::any_match $'secrets-feed-end-1-2-3\nk = '"$AWS_TOKEN" && echo 0 || echo 1)"
assert_eq "prefilter: an unset LC_ALL stays unset" "unset" \
  "$(
    unset LC_ALL
    secrets::may_match hello
    printf '%s' "${LC_ALL-unset}"
  )"
assert_eq "prefilter: an exported LC_ALL is restored and stays exported" "LC_ALL=POSIX" \
  "$(
    export LC_ALL=POSIX
    secrets::may_match hello
    env | grep '^LC_ALL='
  )"
assert_exit "prefilter: a readonly LC_ALL leaves the decision to grep" 0 \
  "$( (
    readonly LC_ALL=C
    secrets::may_match hello
  ) && echo 0 || echo 1)"
assert_exit "prefilter: POSIX mode leaves the decision to grep" 0 \
  "$( (
    set -o posix
    secrets::may_match hello
  ) && echo 0 || echo 1)"

GREP_SHIM="$TEST_TMPDIR/grep-shim"
GREP_LOG="$TEST_TMPDIR/grep-shim.log"
mkdir -p "$GREP_SHIM"
{
  printf '#!/usr/bin/env bash\n'
  printf 'printf "grep\\n" >>"%s"\n' "$GREP_LOG"
  printf 'exec "%s" "$@"\n' "$(command -v grep)"
} >"$GREP_SHIM/grep"
chmod +x "$GREP_SHIM/grep"
: >"$GREP_LOG"
assert_exit "grep shim: clean Write → exit 0" 0 \
  "$(
    env PATH="$GREP_SHIM:$PATH" bash "$HOOK" <<<"$(write_json "$FIXTURE" "hello world")" >/dev/null 2>&1
    echo $?
  )"
assert_eq "grep shim: a clean Write starts no grep" "" "$(cat "$GREP_LOG")"
assert_exit "grep shim: AWS key Write → exit 2" 2 \
  "$(
    env PATH="$GREP_SHIM:$PATH" bash "$HOOK" <<<"$(write_json "$FIXTURE" "k = $AWS_TOKEN")" >/dev/null 2>&1
    echo $?
  )"
assert_contains "grep shim: a Write holding a key reaches grep" "$(cat "$GREP_LOG")" "grep"

ROOT_DIR="$TEST_TMPDIR/root"
[[ "$OSTYPE" != msys* && "$OSTYPE" != cygwin* ]] || ROOT_DIR="$(cygpath -l -m "$TEST_TMPDIR")/root"
mkdir -p "$ROOT_DIR" "$TEST_TMPDIR/home" "$TEST_TMPDIR/stub"
for tool in grep cut; do
  # shellcheck disable=SC2016 # DEAD_* and the arguments expand when the stub runs
  printf '%s\n' '#!/usr/bin/env bash' \
    'if [[ "${0##*/} $*" == $DEAD_FAIL && ( -z "${DEAD_ONCE-}" || ! -e "$DEAD_ONCE" ) ]]; then' \
    '  [[ -z "${DEAD_ONCE-}" ]] || : >"$DEAD_ONCE"' '  exit 139' 'fi' "exec \"$(command -v "$tool")\" \"\$@\"" >"$TEST_TMPDIR/stub/$tool"
  chmod +x "$TEST_TMPDIR/stub/$tool"
done
dead_run() { RC=0 && OUT=$(env PATH="$TEST_TMPDIR/stub:$PATH" DEAD_FAIL="$1" "${@:3}" bash "$HOOK" <<<"$2" 2>&1) || RC=$?; }
DEAD_COMBINED='grep -hE *' DEAD_NOTICE='guard did not run (internal error, rc=70)'
DEAD_WRITE=$(write_json "$FIXTURE" "${NEEDLE_SAMPLES[12]}")
for dead in 'grep -m 3 *' 'cut *'; do
  dead_run "$dead" "$DEAD_WRITE"
  assert_exit "Write: the secret is found but '$dead' dies → exit 2" 2 "$RC"
  assert_contains "Write: '$dead' dies → fallback label" "$OUT" "a secret pattern (line unknown)"
  dead_run "$dead" "$(mcp_single_json "src/app.py" "token = '$GH_PAT'")"
  assert_exit "MCP: the secret is found but '$dead' dies → exit 2" 2 "$RC"
  assert_contains "MCP: '$dead' dies → names the repo path" "$OUT" "src/app.py"
done
dead_run "$DEAD_COMBINED" "$DEAD_WRITE"
assert_exit "Write: the combined grep dies → exit 0" 0 "$RC"
assert_contains "Write: the combined grep dies → notice" "$OUT" "$DEAD_NOTICE"
dead_run "$DEAD_COMBINED" "$DEAD_WRITE" CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH=secret-pattern-detection
assert_exit "Write: the combined grep dies, guard in deny_on_crash → exit 2" 2 "$RC"
dead_run "$DEAD_COMBINED" "$(write_json "$ROOT_DIR/sub/x.md" "${NEEDLE_SAMPLES[12]}")" HOME="$TEST_TMPDIR/home" USERPROFILE= \
  CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ALLOWED_ROOTS="$ROOT_DIR"
assert_exit "Write under an allowed root: the combined grep dies → exit 0" 0 "$RC"
assert_silent "Write under an allowed root: the combined grep dies → no notice" "$OUT"
closed_reader() {
  # shellcheck disable=SC2016 # the single-quoted script expands in the child bash
  env PATH="$TEST_TMPDIR/stub:$PATH" DEAD_FAIL="$1" bash -c \
    'trap "" PIPE; source "$0"; secrets::'"$2"' "$1$(head -c 262144 /dev/zero | tr "\0" b)"' \
    "$HOOK_DIR/../lib/secret-detection/secret-patterns.sh" "$3" 2>&1
}
assert_absent "a combined grep that exits before reading leaves no broken-pipe text" \
  "$(closed_reader "$DEAD_COMBINED" any_match "${NEEDLE_SAMPLES[12]}")" "Broken pipe"
assert_absent "a scan grep that exits before reading leaves no broken-pipe text" \
  "$(closed_reader 'grep -m 3 *' scan_text "k = '$GH_PAT' ")" "Broken pipe"
mkdir -p "$TEST_TMPDIR/feedless"
# shellcheck disable=SC2016 # the stub script keeps $1 and $@ literal
printf '%s\n' '#!/usr/bin/env bash' 'case "$1" in -qE | -hE) exec "'"$(command -v grep)"'" "$@" </dev/null ;; esac' \
  'exec "'"$(command -v grep)"'" "$@"' >"$TEST_TMPDIR/feedless/grep"
chmod +x "$TEST_TMPDIR/feedless/grep"
FEEDLESS_RC=$(
  PATH="$TEST_TMPDIR/feedless:$PATH" secrets::any_match "k = ${NEEDLE_SAMPLES[12]}"
  echo $?
)
if ((FEEDLESS_RC > 1)); then
  ok "any_match: a combined grep that reads no bytes of non-empty content reports it could not check (rc $FEEDLESS_RC)"
else
  bad "any_match: a combined grep that reads no bytes of non-empty content returned $FEEDLESS_RC, want > 1 (could not check)"
fi
mkdir -p "$TEST_TMPDIR/firstline"
# shellcheck disable=SC2016 # the stub script keeps $1 and $@ literal
printf '%s\n' '#!/usr/bin/env bash' 'case "$1" in -hE) head -n 1 | "'"$(command -v grep)"'" "$@"; exit ;; esac' \
  'exec "'"$(command -v grep)"'" "$@"' >"$TEST_TMPDIR/firstline/grep"
chmod +x "$TEST_TMPDIR/firstline/grep"
CUT_RC=$(
  PATH="$TEST_TMPDIR/firstline:$PATH" secrets::any_match $'k = '"${NEEDLE_SAMPLES[12]}"$'\nnext line'
  echo $?
)
assert_exit "any_match: a feed cut short after one secret line still finds the secret" 0 "$CUT_RC"
CUT_CLEAN_RC=$(
  PATH="$TEST_TMPDIR/firstline:$PATH" secrets::any_match $'k = hello\n'"${NEEDLE_SAMPLES[12]}"
  echo $?
)
if ((CUT_CLEAN_RC > 1)); then
  ok "any_match: a feed cut short before the secret and its end reports it could not check (rc $CUT_CLEAN_RC)"
else
  bad "any_match: a feed cut short before the secret and its end returned $CUT_CLEAN_RC, want > 1"
fi
RC=0
OUT=$(env PATH="$TEST_TMPDIR/feedless:$PATH" bash "$HOOK" <<<"$DEAD_WRITE" 2>&1) || RC=$?
assert_exit "Write: the combined grep reads no bytes → exit 0" 0 "$RC"
assert_contains "Write: the combined grep reads no bytes → guard-did-not-run notice" "$OUT" "$DEAD_NOTICE"
RC=0
OUT=$(env PATH="$TEST_TMPDIR/feedless:$PATH" CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH=secret-pattern-detection bash "$HOOK" <<<"$DEAD_WRITE" 2>&1) || RC=$?
assert_exit "Write: the combined grep reads no bytes, guard in deny_on_crash → exit 2" 2 "$RC"
DEAD_PUSH=$(mcp_push_json "a.py" "${NEEDLE_SAMPLES[12]}" "b.py" "k = '$GH_PAT'")
dead_run "$DEAD_COMBINED" "$DEAD_PUSH"
assert_exit "MCP push_files: the combined grep dies → exit 0" 0 "$RC"
assert_contains "MCP push_files: the combined grep dies → notice" "$OUT" "$DEAD_NOTICE"
dead_run "$DEAD_COMBINED" "$DEAD_PUSH" DEAD_ONCE="$TEST_TMPDIR/once"
assert_exit "MCP push_files: the combined grep dies on the first file only → exit 2" 2 "$RC"
assert_contains "MCP push_files: the file that was scanned is named" "$OUT" "b.py"

report
