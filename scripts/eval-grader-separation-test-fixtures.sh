# shellcheck shell=bash
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

SCRIPT="$SELF_DIR/check-eval-grader-separation.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/eval-sep.XXXXXX")" || exit 2
trap 'rm -rf "$TMP"' EXIT

OUT=""
ERR=""
RC=0

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then
    ok "$name"
  else
    bad "$name" "want '$want', got '$got'"
  fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then
    ok "$name"
  else
    bad "$name" "missing '$needle' in '$hay'"
  fi
}

make_repo() { cp -R "$TMP/template" "$1"; }

trim_skill() { printf '# Demo Skill\nTrimmed.\n' >"$1/plugins/alpha/skills/demo/SKILL.md"; }

commit_all() {
  local dir="$1" msg="$2"
  git_test_config "$dir" add -A >/dev/null || return 2
  git_test_config "$dir" commit -qm "$msg" >/dev/null || return 2
}

# shellcheck disable=SC2034  # false-positive: each suite reads OUT, ERR and RC after this call
run_sep() {
  local dir="$1"
  shift
  OUT=""
  ERR=""
  RC=0
  local outf="$TMP/out" errf="$TMP/err"
  CHECK_DATA_ROOT="$dir" bash "$SCRIPT" "$@" >"$outf" 2>"$errf" || RC=$?
  OUT="$(cat "$outf")"
  ERR="$(cat "$errf")"
}
