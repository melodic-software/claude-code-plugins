#!/usr/bin/env bash
set -euo pipefail

usage="usage: time-git-hooks.sh <new folder> <repository> <base commit> <change commit> [--hooks-from-tree]"
trees="${1:?$usage}" repository="${2:?$usage}" base="${3:?$usage}" change="${4:?$usage}" hooks_from="${5:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$trees"
# Why: Git and Lefthook for Windows need C:/... paths, which pwd -W prints.
trees="$(cd "$trees" && { pwd -W 2>/dev/null || pwd; })"

make_tree() {
  local tree="$trees/$1" commit="$2"
  git clone -q --no-checkout "$repository" "$tree"
  # Why: a clone of a shallow repository leaves out a commit that no branch holds.
  git -C "$tree" fetch -q origin "$commit"
  git -C "$tree" config user.name Fixture
  git -C "$tree" config user.email fixture@noreply.github.com
  git -C "$tree" config commit.gpgsign false
  git -C "$tree" checkout -q -B main "$commit"
  git -C "$tree" update-ref refs/remotes/origin/main HEAD
  # Why: without a default branch the push hooks take the whole history as new.
  git -C "$tree" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  git -C "$tree" checkout -q -b timed
  cp -R "$here/fixture/." "$tree/"
  printf '\nA short line.\n' >>"$tree/README.md"
  git -C "$tree" add hook-timing README.md
  git -C "$tree" update-index --chmod=+x hook-timing/hello.sh
  git -C "$tree" commit -q -m "test: change one small file of each kind"
  git -C "$tree" update-ref refs/tags/fixture HEAD
  (
    cd "$tree"
    if [[ "$hooks_from" == --hooks-from-tree ]]; then
      export GIT_CONFIG_COUNT=1 GIT_CONFIG_VALUE_0=https://github.com/melodic-software/standards
      export GIT_CONFIG_KEY_0="url.$tree.insteadOf"
    fi
    lefthook install
  )
}

make_tree base "$base"
make_tree change "$change"
failed=0
while IFS= read -r hook; do
  case "$hook" in
    pre-commit)
      prepare="git -C {side} reset -q --hard fixture && git -C {side} reset -q --soft main"
      command='git -C {side} commit -q -m "test: time the hooks"'
      ;;
    pre-push)
      prepare="git -C {side} status -s"
      command="git -C {side} push -q --dry-run origin HEAD:refs/heads/hook-timing"
      ;;
    *)
      echo "check-defaults.json: commandTiming.gitHooks names $hook, but only pre-commit and pre-push can be timed. Fix: remove it there or add its command here. Not a fix: leaving the hook untimed." >&2
      exit 1
      ;;
  esac
  node "$here/compare-times.mjs" --trees "$trees" --budget gitHookBudgetMs --prepare "$prepare" "$command" || failed=1
done < <(node -p 'JSON.parse(fs.readFileSync(process.argv[1], "utf8")).commandTiming.gitHooks.join("\n")' \
  "$here/../check-defaults/check-defaults.json")
exit "$failed"
