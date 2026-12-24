#!/usr/bin/env bash
set -uo pipefail

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "$SELF_DIR/.." && pwd)"
# shellcheck source=changed-files.sh
. "$SELF_DIR/changed-files.sh"
# shellcheck source=../test-git-helpers.sh
. "$SCRIPTS_DIR/test-git-helpers.sh"

# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"

commit_all() {
  git_test_config "$1" add -A >/dev/null
  git_test_config "$1" commit -qm "$2" >/dev/null
}

mk_repo() {
  local dir
  dir="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git_init_test_repo "$dir" >/dev/null || return 1
  mkdir -p "$dir/plugins/p1/skills/alpha" "$dir/docs"
  printf 'seed\n' >"$dir/plugins/p1/skills/alpha/SKILL.md"
  printf 'seed\n' >"$dir/docs/README.md"
  printf 'seed\n' >"$dir/keep.sh"
  commit_all "$dir" base
  printf '%s' "$dir"
}

run_into() {
  local repo="$1"
  shift
  local prev="$PWD"
  cd "$repo" || return 1
  local rc=0
  changed_files::into "$@" || rc=$?
  cd "$prev" || return 1
  return "$rc"
}

counted() {
  printf '%s:' "$#"
  printf ' %q' "$@"
}

expect_paths() {
  local label="$1" rc=0 got expected
  shift
  paths=()
  run_into "$repo" paths "$base" "$@" || rc=$?
  got="$(counted ${paths[@]+"${paths[@]}"})"
  expected="$(counted ${want[@]+"${want[@]}"})"
  if ((rc == 0)) && [[ "$got" == "$expected" ]]; then
    ok "$label"
  else
    fail "$label: rc=$rc got [$got] want [$expected]"
  fi
}

repo="$(mk_repo)" || exit 2
if (cd "$repo" && changed_files::verify_base HEAD); then
  ok "verify_base accepts a resolvable ref"
else
  fail "verify_base rejected HEAD"
fi
if (cd "$repo" && changed_files::verify_base definitely-not-a-ref 2>/dev/null); then
  fail "verify_base accepted a bogus ref"
else
  ok "verify_base rejects a bogus ref"
fi
if (cd "$repo" && changed_files::verify_base "HEAD^{tree}" 2>/dev/null); then
  fail "verify_base accepted a tree-ish"
else
  ok "verify_base rejects a non-commit ref"
fi

if (
  cd "$repo" || exit 1
  b=""
  changed_files::resolve_base b && [[ "$b" == "main" || "$b" == "master" ]]
); then
  ok "resolve_base falls through to a local default branch"
else
  fail "resolve_base did not fall through to main/master"
fi
if (
  cd "$repo" || exit 1
  b=""
  changed_files::resolve_base b && changed_files::verify_base "$b"
); then
  ok "resolve_base only returns a resolvable ref"
else
  fail "resolve_base returned an unresolvable ref"
fi
bare="$(mk_repo)" || exit 2
git_test_config "$bare" branch -m not-a-default >/dev/null
if (
  cd "$bare" || exit 1
  b=""
  changed_files::resolve_base b
); then
  fail "resolve_base invented a base with no candidate present"
else
  ok "resolve_base fails when no candidate ref resolves"
fi

paths=(sentinel)
if run_into "$repo" paths no-such-base -- 2>/dev/null; then
  fail "into succeeded against an unresolvable base"
else
  ok "into fails against an unresolvable base rather than reporting nothing"
fi
paths=()
if run_into "$repo" paths HEAD --bogus-flag 2>/dev/null; then
  fail "into accepted an unknown option"
else
  ok "into rejects an unknown option"
fi

repo="$(mk_repo)" || exit 2
base="$(git -C "$repo" rev-parse HEAD)"
printf 'changed\n' >"$repo/plugins/p1/skills/alpha/SKILL.md"
printf 'changed\n' >"$repo/docs/README.md"
commit_all "$repo" change

want=(docs/README.md plugins/p1/skills/alpha/SKILL.md)
expect_paths "into reports every changed path with no pathspec" --

want=(plugins/p1/skills/alpha/SKILL.md)
expect_paths "into honors a pathspec" -- 'plugins/'

repo="$(mk_repo)" || exit 2
base="$(git -C "$repo" rev-parse HEAD)"
git_test_config "$repo" rm -q keep.sh >/dev/null
git_test_config "$repo" commit -qm delete >/dev/null

want=()
expect_paths "into drops deleted paths by default (--diff-filter=d)" --

want=(keep.sh)
expect_paths "into keeps deleted paths under --include-deleted" --include-deleted --

repo="$(mk_repo)" || exit 2
base="$(git -C "$repo" rev-parse HEAD)"
git_test_config "$repo" mv keep.sh moved.sh >/dev/null
git_test_config "$repo" commit -qm move >/dev/null

want=(moved.sh)
expect_paths "into collapses a byte-identical move to its destination by default" --include-deleted --

want=(keep.sh moved.sh)
expect_paths "into reports both sides of a move under --no-renames" --include-deleted --no-renames --

git_test_config "$repo" config diff.renames false >/dev/null
want=(keep.sh moved.sh)
expect_paths "diff.renames=false does split a move by default (the fixture is discriminating)" --include-deleted --

want=(moved.sh)
expect_paths "into --find-renames collapses a move even under diff.renames=false" --include-deleted --find-renames --

repo="$(mk_repo)" || exit 2
base="$(git -C "$repo" rev-parse HEAD)"
quoted_name='café.sh'
printf 'seed\n' >"$repo/$quoted_name"
commit_all "$repo" unicode

want=("$quoted_name")
expect_paths "into returns a C-quotable pathname verbatim" --
line_wise="$(git -C "$repo" diff --name-only "$base")"
if [[ "$line_wise" == "$quoted_name" ]]; then
  fail "line-wise read did not mangle the name — core.quotePath may be off, weakening the guard above"
else
  ok "the line-wise read this helper replaced does mangle that name (guard is live)"
fi

repo="$(mk_repo)" || exit 2
base="$(git -C "$repo" rev-parse HEAD)"
nl_name="$(printf 'two\nlines.sh')"
printf 'seed\n' >"$repo/$nl_name"
commit_all "$repo" newline
want=("$nl_name")
expect_paths "into returns a pathname containing a newline verbatim" --

repo="$(mk_repo)" || exit 2
base_sha="$(git -C "$repo" rev-parse HEAD)"
printf 'changed\n' >"$repo/docs/README.md"
commit_all "$repo" change

for victim in base filter tmp path; do
  if (
    cd "$repo" || exit 1
    unset -v "$victim"
    declare -a "$victim"
    changed_files::into "$victim" "$base_sha" -- >/dev/null 2>&1 || exit 1
    count=0
    eval "count=\${#${victim}[@]}"
    [[ "$count" == "1" ]]
  ); then
    ok "an out-array named '$victim' receives the change set"
  else
    fail "an out-array named '$victim' did not receive the change set (internal local shadows it)"
  fi
done

test_harness::report
