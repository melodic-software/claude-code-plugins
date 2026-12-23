#!/usr/bin/env bash
# test-scope: plugins/code-tidying/git-hooks/comment-lint.sh plugins/code-tidying/git-hooks/comment-lint.py plugins/code-tidying/git-hooks/entries.json plugins/code-tidying/lib/git-hooks/check-lib.sh plugins/code-tidying/scripts/comment-settings.sh plugins/code-tidying/lib/resolve-convention-home.sh plugins/code-tidying/lib/parse-concern-value.sh plugins/code-tidying/lib/yaml-subset.awk plugins/code-tidying/scripts/comment-census.py
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT STANDARDS_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/.." && pwd)"
SUT="$HERE/comment-lint-ci.sh"
TEAM=docs/conventions/comment-policy.yaml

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
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q --no-verify -m "$2"
}

new_clone() {
  local origin="$TMP/origin.$1" clone="$TMP/clone.$1"
  git init -q -b main "$origin"
  mkdir -p "$origin/docs/conventions" "$origin/src"
  printf 'comment_posture: necessary\ncomment_lint: %s\n' "$2" >"$origin/$TEAM"
  printf 'x = 1\n' >"$origin/src/app.py"
  commit_all "$origin" base
  git clone -q "$origin" "$clone"
  git -C "$clone" checkout -q -b feature
  printf '%s\n' "$clone"
}

planted() { printf 'y = 2  %s restates the assignment\n' '#'; }
linked() { printf 'y = 2  %s https://example.com/limits/42\n' '#'; }

run_gate() {
  (cd "$1" && bash "${2:-$SUT}" "$(git rev-parse HEAD)" origin/main 2>&1)
}

clone="$(new_clone planted block)"
planted >>"$clone/src/app.py"
commit_all "$clone" planted
out="$(run_gate "$clone")"
check 'a planted comment fails the change' '1' "$?"
check 'the finding names the file, the line and the fix' '1' \
  "$(grep -c '^src/app.py:2: comment outside the necessary posture: delete it' <<<"$out")"
check 'the worktree is removed' '1' "$(git -C "$clone" worktree list | wc -l | tr -d ' ')"
check 'the clone'"'"'s own checkout is untouched' 'feature' "$(git -C "$clone" branch --show-current)"

caller_state() {
  printf '%s %s %s %s %s' "$(git -C "$1" symbolic-ref HEAD)" "$(git -C "$1" rev-parse HEAD)" \
    "$(git -C "$1" rev-parse refs/heads/inside)" "$(git -C "$1" write-tree)" "$(cat "$1/$TEAM")"
}

clone="$(new_clone inside block)"
planted >>"$clone/src/app.py"
commit_all "$clone" planted
wt="$TMP/inside.wt"
git -C "$clone" worktree add -q -b inside "$wt" feature
printf 'z = 3\n' >"$wt/src/staged.py"
git -C "$wt" add src/staged.py
printf 'comment_lint: off\n' >"$wt/$TEAM"
gitdir="$(git -C "$wt" rev-parse --absolute-git-dir)"
wt_head="$(git -C "$wt" rev-parse HEAD)"
want="$(caller_state "$wt")"
run_gate "$wt" >/dev/null
check 'a run in a linked worktree fails the planted comment' '1' "$?"
check 'a run in a linked worktree leaves its branch, HEAD, index and files unchanged' "$want" "$(caller_state "$wt")"
for pair in "GIT_DIR=$gitdir" "GIT_INDEX_FILE=$gitdir/index" "GIT_WORK_TREE=$wt"; do
  (cd "$wt" && env "$pair" bash "$SUT" "$wt_head" origin/main >/dev/null 2>&1)
  check "a run in a linked worktree with ${pair%%=*} exported, as a git hook has, fails the planted comment" '1' "$?"
  check "a run in a linked worktree with ${pair%%=*} exported leaves its branch, HEAD, index and files unchanged" \
    "$want" "$(caller_state "$wt")"
done

flat="$TMP/flat"
mkdir "$flat"
cp "$HERE/comment-lint.sh" "$HERE/comment-lint-ci.sh" "$PLUGIN/lib/git-hooks/check-lib.sh" "$flat/"
while IFS= read -r asset; do
  cp "$PLUGIN/$asset" "$flat/"
done < <(python3 -c 'import json, sys; print(*json.load(open(sys.argv[1]))["entries"][0]["assets"], sep="\n")' "$HERE/entries.json")
run_gate "$clone" "$flat/comment-lint-ci.sh" >/dev/null
check 'a flat copy beside the installed hook assets runs the same lint' '1' "$?"

clone="$(new_clone quiet block)"
linked >>"$clone/src/app.py"
commit_all "$clone" linked
out="$(run_gate "$clone")"
check 'an allowed shape passes' '0' "$?"
check 'an allowed shape prints no finding' '0' "$(grep -c 'comment outside' <<<"$out")"

clone="$(new_clone adr block)"
mkdir -p "$clone/docs/adr"
printf '# 42\n' >"$clone/docs/adr/0042-limits.md"
printf 'y = 2  %s ADR-0042\n' '#' >>"$clone/src/app.py"
commit_all "$clone" 'an ADR pointer and its record'
run_gate "$clone" >/dev/null
check 'an ADR pointer passes on a record the head commits, with no files checked out' '0' "$?"

clone="$(new_clone lowered block)"
planted >>"$clone/src/app.py"
printf 'comment_posture: necessary\ncomment_lint: off\n' >"$clone/$TEAM"
commit_all "$clone" 'planted, level lowered'
run_gate "$clone" >/dev/null
check 'a branch cannot lower its own level' '1' "$?"

legacy_clone() {
  local clone
  clone="$(new_clone "$1" off)"
  git -C "$TMP/origin.$1" mv "$TEAM" docs/conventions/code-tidying.yaml
  printf 'comment_posture: necessary\ncomment_lint: block\n' >"$TMP/origin.$1/docs/conventions/code-tidying.yaml"
  commit_all "$TMP/origin.$1" 'the base keeps its level in code-tidying.yaml'
  git -C "$clone" fetch -q origin
  git -C "$clone" checkout -q -B feature origin/main
  printf '%s\n' "$clone"
}

clone="$(legacy_clone legacy)"
planted >>"$clone/src/app.py"
commit_all "$clone" planted
out="$(run_gate "$clone")"
check 'a base level in code-tidying.yaml still blocks' '1' "$?"
check 'a base level in code-tidying.yaml is named as a key to move' '1' \
  "$(grep -c '^comment-settings: docs/conventions/code-tidying.yaml sets comment_posture, comment_lint; move them to docs/conventions/comment-policy.yaml$' <<<"$out")"

clone="$(legacy_clone added)"
planted >>"$clone/src/app.py"
printf 'comment_lint: off\n' >"$clone/$TEAM"
commit_all "$clone" 'planted, comment-policy.yaml added at off'
run_gate "$clone" >/dev/null
check 'a branch that adds comment-policy.yaml at off still gets the base level' '1' "$?"

ORG=docs/conventions/comment-policy.org.yaml
org_clone() {
  local clone
  clone="$(new_clone "$1" off)"
  git -C "$TMP/origin.$1" mv "$TEAM" "$ORG"
  printf 'comment_posture: necessary\ncomment_lint: block\n' >"$TMP/origin.$1/$ORG"
  [[ -n "${2:-}" ]] && printf '%s' "$2" >"$TMP/origin.$1/$TEAM"
  commit_all "$TMP/origin.$1" 'the base takes its level from the org file'
  git -C "$clone" fetch -q origin
  git -C "$clone" checkout -q -B feature origin/main
  printf '%s\n' "$clone"
}

clone="$(org_clone org)"
planted >>"$clone/src/app.py"
commit_all "$clone" planted
run_gate "$clone" >/dev/null
check 'a base level in the org file alone blocks' '1' "$?"

clone="$(org_clone org-edited)"
planted >>"$clone/src/app.py"
printf 'comment_lint: off\n' >"$clone/$ORG"
commit_all "$clone" 'planted, org file lowered'
run_gate "$clone" >/dev/null
check 'a branch that lowers the org file still gets the base level' '1' "$?"

clone="$(org_clone org-loosened $'comment_lint: off\n')"
planted >>"$clone/src/app.py"
commit_all "$clone" planted
out="$(run_gate "$clone")"
check 'a base team file looser than the org file still blocks' '1' "$?"
check 'a base team file looser than the org file is named' '1' \
  "$(grep -c "^comment-settings: $TEAM sets comment_lint: off, looser than block in $ORG; block stands$" <<<"$out")"

clone="$(new_clone standards off)"
git -C "$TMP/origin.standards" rm -q "$TEAM"
mkdir -p "$TMP/origin.standards/docs/conventions"
printf 'standards_repository: acme/rules\n' >"$TMP/origin.standards/docs/conventions/source-control.yaml"
commit_all "$TMP/origin.standards" 'the base names a standards repository'
git -C "$clone" fetch -q origin
git -C "$clone" checkout -q -B feature origin/main
planted >>"$clone/src/app.py"
git -C "$clone" rm -q docs/conventions/source-control.yaml
commit_all "$clone" 'planted, standards_repository removed'
out="$(run_gate "$clone")"
check 'a named standards repository with no checkout does not fail the change' '0' "$?"
check 'a named standards repository with no checkout is reported' '1' "$(grep -c 'comment_lint acme/rules:.*did not run$' <<<"$out")"
mkdir -p "$clone/rel/components/comment-policy"
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$clone/rel/components/comment-policy/comment-policy.org.yaml"
STANDARDS_DIR=rel run_gate "$clone" >/dev/null
check 'a relative STANDARDS_DIR is read from the directory the gate runs in' '1' "$?"
shipped="$clone/.git/info/lefthook-remotes/rules-main/components/comment-policy"
mkdir -p "$shipped"
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$shipped/comment-policy.org.yaml"
run_gate "$clone" >/dev/null
check 'the base names a standards repository: its level blocks, though the branch removes the name' '1' "$?"

clone="$(new_clone personal block)"
planted >>"$clone/src/app.py"
printf 'comment_posture: explanatory\n' >"$clone/docs/conventions/comment-policy.local.yaml"
commit_all "$clone" 'planted, personal override committed'
run_gate "$clone" >/dev/null
check 'a committed personal override cannot switch the lint off' '1' "$?"

clone="$(new_clone rehomed block)"
planted >>"$clone/src/app.py"
mkdir -p "$clone/own"
printf 'comment_lint: off\n' >"$clone/own/comment-policy.yaml"
printf '<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in %s.\n<!-- END GENERATED: convention-home -->\n' "\`own\`" >"$clone/AGENTS.md"
commit_all "$clone" 'planted, convention home moved'
run_gate "$clone" >/dev/null
check 'a branch cannot move the convention home to its own team file' '1' "$?"

pointer() {
  printf '<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in %s.\n<!-- END GENERATED: convention-home -->\n' "\`$1\`"
}
clone="$(new_clone renamed off)"
mkdir "$TMP/origin.renamed/team"
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$TMP/origin.renamed/team/comment-policy.yaml"
pointer team >"$TMP/origin.renamed/AGENTS.md"
commit_all "$TMP/origin.renamed" 'the base binds its home to team'
git -C "$clone" fetch -q origin
git -C "$clone" checkout -q -B feature origin/main
git -C "$clone" mv team new-team
pointer new-team >"$clone/AGENTS.md"
planted >>"$clone/src/app.py"
commit_all "$clone" 'planted, the home directory renamed'
run_gate "$clone" >/dev/null
check 'a branch that renames the home directory still gets the base level' '1' "$?"

clone="$(new_clone linked-out block)"
planted >>"$clone/src/app.py"
printf 'keep\n' >"$TMP/outside.txt"
ln -s "$TMP/outside.txt" "$clone/docs/conventions/comment-policy.local.yaml"
commit_all "$clone" 'planted, a symlink where a settings file goes'
run_gate "$clone" >/dev/null
check 'a planted symlink fails like any planted comment' '1' "$?"
check 'a planted symlink leaves the file it points at untouched' 'keep' "$(cat "$TMP/outside.txt")"

clone="$(new_clone raised off)"
planted >>"$clone/src/app.py"
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$clone/$TEAM"
commit_all "$clone" 'planted, level raised'
run_gate "$clone" >/dev/null
check 'a level the branch sets takes effect only once merged' '0' "$?"

clone="$(new_clone moved block)"
linked >>"$clone/src/app.py"
commit_all "$clone" linked
planted >"$TMP/origin.moved/src/other.py"
commit_all "$TMP/origin.moved" 'base moves ahead with a comment of its own'
git -C "$clone" fetch -q origin
run_gate "$clone" >/dev/null
check 'a comment the base added after the branch point is not the branch'"'"'s' '0' "$?"

level_of() {
  (cd "$1" && bash "$SUT" --level "$(git rev-parse HEAD)" origin/main 2>/dev/null)
}

clone="$(new_clone level-block block)"
planted >>"$clone/src/app.py"
printf 'comment_posture: necessary\ncomment_lint: off\n' >"$clone/$TEAM"
commit_all "$clone" 'planted, level lowered'
out="$(level_of "$clone")"
check '--level exits 0 over a planted comment, running no lint' '0' "$?"
check '--level prints the base level, not the one the branch sets' 'block' "$out"
check '--level removes its worktree' '1' "$(git -C "$clone" worktree list | wc -l | tr -d ' ')"

clone="$(new_clone level-report report)"
check '--level prints report for a base at report' 'report' "$(level_of "$clone")"

clone="$(new_clone level-off off)"
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$clone/$TEAM"
commit_all "$clone" 'level raised'
check '--level prints off for a base at off that the branch raises' 'off' "$(level_of "$clone")"

clone="$(org_clone level-org $'comment_lint: off\n')"
check '--level prints the org level a looser base team file cannot lower' 'block' "$(level_of "$clone")"

clone="$(new_clone level-invalid loud)"
out="$(cd "$clone" && bash "$SUT" --level HEAD origin/main 2>&1 >/dev/null)"
check '--level names an invalid base value on stderr' '1' "$(grep -c '^comment-lint-ci: comment_lint .*loud' <<<"$out")"
check '--level prints off for an invalid base value' 'off' "$(level_of "$clone")"

clone="$(new_clone level-unset off)"
printf 'comment_posture: necessary\n' >"$TMP/origin.level-unset/$TEAM"
commit_all "$TMP/origin.level-unset" 'the base sets no comment_lint'
git -C "$clone" fetch -q origin
git -C "$clone" checkout -q -B feature origin/main
out="$(level_of "$clone")"
check '--level exits 0 when no layer sets comment_lint' '0' "$?"
check '--level prints off when no layer sets comment_lint' 'off' "$out"

clone="$(new_clone level-nofile off)"
git -C "$TMP/origin.level-nofile" rm -q "$TEAM"
commit_all "$TMP/origin.level-nofile" 'the base has no comment settings file'
git -C "$clone" fetch -q origin
git -C "$clone" checkout -q -B feature origin/main
check '--level prints off when the base has no settings file' 'off' "$(level_of "$clone")"

usage_exit() {
  (cd "$clone" && bash "$SUT" "$@" >/dev/null 2>&1)
  echo "$?"
}
check 'no arguments is a usage error' '2' "$(usage_exit)"
check 'one argument is a usage error' '2' "$(usage_exit HEAD)"
check 'an option where a revision goes is a usage error' '2' "$(usage_exit --head HEAD)"
check 'a head that names no commit is a usage error' '2' "$(usage_exit nope origin/main)"
check 'a base that names no commit is a usage error' '2' "$(usage_exit HEAD origin/nope)"
check 'help exits 0' '0' "$(usage_exit --help)"
check '--level with one revision is a usage error' '2' "$(usage_exit --level HEAD)"
(cd "$TMP" && bash "$SUT" HEAD origin/main >/dev/null 2>&1)
check 'outside a git clone is a usage error' '2' "$?"

if ((fails > 0)); then
  printf '%d check(s) failed\n' "$fails" >&2
  exit 1
fi
echo "all checks passed"
