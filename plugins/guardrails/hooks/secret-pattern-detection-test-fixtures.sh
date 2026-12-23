# shellcheck shell=bash
# Shared setup for the secret-pattern-detection test suites; sourced, never run.
# shellcheck disable=SC2034 # the suites read these values

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/secret-pattern-detection.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
D1_LINKDIR=""
D1_SEAMDIR=""
d1_cleanup() {
  if [[ -n "$D1_SEAMDIR" ]]; then
    rmdir "$D1_SEAMDIR/lowtemp" "$D1_SEAMDIR/CapTemp" 2>/dev/null
    rmdir "$D1_SEAMDIR" 2>/dev/null
  fi
  [[ -n "$D1_LINKDIR" ]] || return 0
  if [[ -L "$D1_LINKDIR/ToHooks" ]]; then
    if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then
      MSYS_NO_PATHCONV=1 cmd /c rmdir "$(cygpath -w "$D1_LINKDIR/ToHooks")" >/dev/null 2>&1
    else
      rm -f "$D1_LINKDIR/ToHooks"
    fi
  fi
  rm -f "$D1_LINKDIR/hl-src.txt" "$D1_LINKDIR/hl.txt" "$D1_LINKDIR/plain.txt"
  rmdir "$D1_LINKDIR/sub" 2>/dev/null
  rmdir "$D1_LINKDIR" 2>/dev/null
  return 0
}
trap 'd1_cleanup; rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

unset CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ALLOWED_ROOTS \
  CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_SKIP_GITIGNORED

AWS_PREFIX='AKIA'
AWS_TOKEN="${AWS_PREFIX}IOSFODNN7EXAMPLE"
GH_PREFIX='ghp_'
GH_PAT="${GH_PREFIX}$(printf 'a%.0s' {1..36})"
GHS_PREFIX='ghs_'
GH_APP_TOKEN="${GHS_PREFIX}$(printf 'b%.0s' {1..36})"
GH_APP_TOKEN_JWT="${GHS_PREFIX}1234567_eyJFAKE.FAKEpayload$(printf 'A%.0s' {1..450}).FAKEsignatureNOTreal"
SLACK_PREFIX='xoxb-'
SLACK_TOKEN="${SLACK_PREFIX}1234567890123-9876543210987"
STRIPE_PREFIX='sk_live_'
STRIPE_TOKEN="${STRIPE_PREFIX}abcdefghij1234567890"
OPENAI_PREFIX='sk-'
OPENAI_BARE_KEY="${OPENAI_PREFIX}$(printf 'A%.0s' {1..25})"
PEM_HEADER='-----BEGIN '"PRIVATE KEY-----"

run_hook_windows() {
  bash -c 'OSTYPE=msys; source "$1"' _ "$HOOK" <<<"$1"
}

FIXTURE="$TEST_TMPDIR/fixture.txt"

SCOPE_REPO="$TEST_TMPDIR/scoperepo"
mkdir -p "$SCOPE_REPO"
git -C "$SCOPE_REPO" init -q

NONREPO="$TEST_TMPDIR/nonrepo"
mkdir -p "$NONREPO"

nb_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg np "$1" --arg s "$2" --arg m "${3:-}" --arg fp "${4:-}" \
    '{tool_name:"NotebookEdit",tool_input:({notebook_path:$np,new_source:$s}
      + (if $m == "" then {} else {edit_mode:$m} end)
      + (if $fp == "" then {} else {file_path:$fp} end))}'
}
GUARD_UNDER_TEST="$HOOK"
NB_ALSO=(--also "$HOOK_DIR/hardcoded-path-check.sh" --also "$HOOK_DIR/block-windows-drive-tmp.sh")
nb_both() {
  local label="$1" expected="$2" needle="$3" payload="$4" via
  shift 4
  for via in direct dispatched; do
    expect "$label ($via)" "$expected" --via "$via" --merge-stderr --payload "$payload" "${NB_ALSO[@]}" -- "$@"
    [[ -z "$needle" ]] || assert_contains "$label ($via) names '$needle'" "$GUARD_OUT" "$needle"
  done
}

make_dir_link() {
  if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then
    command -v cmd >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1 || return 1
    MSYS_NO_PATHCONV=1 cmd /c mklink /J "$(cygpath -w "$2")" "$(cygpath -w "$1")" >/dev/null 2>&1
  else
    ln -s "$1" "$2" 2>/dev/null
  fi
  [[ -L "$2" ]]
}

D1_WIN=0
[[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]] && D1_WIN=1
