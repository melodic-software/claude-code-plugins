#!/usr/bin/env bash
# test-scope: plugins/code-tidying/git-hooks/* plugins/code-tidying/scripts/* plugins/code-tidying/lib/* plugins/code-tidying/lib/git-hooks/check-lib.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT STANDARDS_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/.." && pwd)"
TEAM=docs/conventions/comment-policy.yaml
OPT_IN=docs/conventions/source-control.yaml

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

real_py=""
while IFS= read -r candidate; do
  if "$candidate" -c 'import pygments' 2>/dev/null; then
    real_py="$candidate"
    break
  fi
done < <(type -ap python3)
if [[ -z "$real_py" ]]; then
  echo "FAIL - no python3 on PATH can import pygments, which the comment lint needs" >&2
  exit 1
fi
mkdir "$TMP/bin"
ln -s "$real_py" "$TMP/bin/python3"
PATH="$TMP/bin:$PATH"

fails=0
check() {
  if [[ "$3" == "$2" ]]; then
    printf 'ok   - %s\n' "$1"
  else
    printf 'FAIL - %s\n  want: %q\n  got:  %q\n' "$1" "$2" "$3" >&2
    fails=$((fails + 1))
  fi
}

commit_all() {
  git -C "$1" add -A 2>/dev/null
  git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q --no-verify -m "$2" 2>/dev/null
}

new_clone() {
  local origin="$TMP/$suite.origin.$1" clone="$TMP/$suite.clone.$1"
  git init -q -b main "$origin"
  mkdir -p "$origin/docs/conventions" "$origin/src"
  printf '%s\n' "$3" >"$origin/$2"
  printf 'x = 1\n' >"$origin/src/app.py"
  commit_all "$origin" base
  git clone -q "$origin" "$clone"
  git -C "$clone" checkout -q -b feature
  printf 'y = 2  # restates the assignment\n' >>"$clone/src/app.py"
  commit_all "$clone" planted
  printf '%s\n' "$clone"
}

run_gate() {
  out="$(cd "$1" && bash "$SUT" HEAD origin/main 2>&1)"
  rc=$?
}
found() { printf '%s|%s' "$rc" "$(grep -c '^src/app.py:2: comment outside the necessary posture' <<<"$out")"; }

flat="$TMP/flat"
mkdir "$flat"
cp "$HERE/comment-lint.sh" "$PLUGIN"/lib/git-hooks/*.{sh,awk} "$flat/"
while IFS= read -r asset; do
  cp "$PLUGIN/$asset" "$flat/"
done < <(python3 -c 'import json, sys; print(*json.load(open(sys.argv[1]))["entries"][0]["assets"], sep="\n")' "$HERE/entries.json")

for suite in plugin flat; do
  SUT="$HERE/comment-lint-ci.sh"
  [[ "$suite" == plugin ]] || SUT="$flat/comment-lint-ci.sh"

  clone="$(new_clone planted "$TEAM" 'comment_lint: block')"
  run_gate "$clone"
  check "$suite: a planted comment fails the change at its line" '1|1' "$(found)"

  printf 'comment_lint: off\n' >"$clone/$TEAM"
  commit_all "$clone" 'level lowered'
  run_gate "$clone"
  check "$suite: a branch cannot lower its own level" '1|1' "$(found)"

  clone="$(new_clone rehomed "$TEAM" 'comment_lint: block')"
  mkdir "$clone/team"
  printf 'comment_lint: off\n' >"$clone/team/comment-policy.yaml"
  printf '<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in %s.\n<!-- END GENERATED: convention-home -->\n' "\`team\`" >"$clone/AGENTS.md"
  git -C "$clone" rm -q "$TEAM"
  commit_all "$clone" 'the convention home moved'
  run_gate "$clone"
  check "$suite: a branch cannot point the lint at a convention home of its own" '1|1' "$(found)"

  clone="$(new_clone encoded "$TEAM" 'comment_lint: block')"
  printf 'docs/conventions/* working-tree-encoding=UTF-16LE-BOM\n' >"$clone/.gitattributes"
  commit_all "$clone" 'the policy files re-encoded'
  run_gate "$clone"
  check "$suite: a branch that re-encodes the policy files its base has is refused with the fix" '2|0|1' \
    "$(found)|$(grep -c "^comment-settings: $TEAM: .* does not parse at line 1: .* Fix: .* Not a fix: " <<<"$out")"

  clone="$(new_clone named "$OPT_IN" 'standards_repository: melodic-software/standards')"
  run_gate "$clone"
  check "$suite: a named standards repository without a checkout is reported and does not judge the change" '0|0|1' \
    "$(found)|$(grep -c 'comment lint did not run$' <<<"$out")"
  checkout="$clone/.git/info/lefthook-remotes/standards-main"
  git init -q "$checkout"
  git -C "$checkout" config remote.origin.url https://github.com/melodic-software/standards
  mkdir -p "$checkout/components/comment-policy"
  printf 'comment_posture: necessary\ncomment_lint: block\n' >"$checkout/components/comment-policy/comment-policy.org.yaml"
  run_gate "$clone"
  check "$suite: a policy that git does not track in the named checkout fails and names the fix" '2|0|1' \
    "$(found)|$(grep -c 'git does not track components/comment-policy/comment-policy.org.yaml there. Fix: delete that file, .* Not a fix: ' <<<"$out")"
  git -C "$checkout" add components
  git -C "$clone" rm -q "$OPT_IN"
  commit_all "$clone" 'the opt-in removed'
  run_gate "$clone"
  check "$suite: the named standards repository sets the level, though the branch removes the name" '1|1' "$(found)"
done

((fails == 0))
