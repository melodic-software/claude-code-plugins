#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2034
set -uo pipefail
export LC_ALL=C
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/resolve-targets.sh
source "$SCRIPT_DIR/lib/resolve-targets.sh"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$3" "$2"; fi
}

join_lines() {
  local -n arr="$1"
  if [[ ${#arr[@]} -eq 0 ]]; then
    printf ''
    return 0
  fi
  printf '%s\n' "${arr[@]}"
}

REPO="$TEST_TMPDIR/repo"
mkdir -p "$REPO/nested"
printf 'a\n' >"$REPO/a.md"
printf 'e\n' >"$REPO/nested/notes-é.md"
git -C "$REPO" init -q
git -C "$REPO" add a.md "nested/notes-é.md"
git -C "$REPO" -c user.email=t@example.com -c user.name=t commit -q -m init
printf 'l\n' >"$REPO/loose.md"

assert_eq "ordinary trailing slash is stripped" "$(normalize_dir_target "docs/")" "docs"
assert_eq "nested trailing slash is stripped" "$(normalize_dir_target "C:/tmp/")" "C:/tmp"
assert_eq "unix root keeps its slash" "$(normalize_dir_target "/")" "/"
assert_eq "windows drive root keeps its slash" "$(normalize_dir_target "C:/")" "C:/"
assert_eq "lowercase windows drive root keeps its slash" "$(normalize_dir_target "d:/")" "d:/"
assert_eq "windows drive-root backslash is unchanged" "$(normalize_dir_target "C:\\")" "C:\\"
assert_eq "already-drive-relative spelling is left alone" "$(normalize_dir_target "C:")" "C:"
assert_eq "ordinary path without a slash is unchanged" "$(normalize_dir_target "docs")" "docs"

declare -a bare=() explicit=() directory=() from_file=()
resolve_targets bare "$REPO" "" 0 0 0
resolve_targets explicit "$REPO" "" 0 0 0 "$REPO/a.md" "$REPO/nested/notes-é.md"
resolve_targets directory "$REPO" "" 0 0 0 "$REPO"
pf="$TEST_TMPDIR/paths"
printf '%s\n' "$REPO/a.md" $'key\t'"$REPO/nested/notes-é.md" >"$pf"
resolve_targets from_file "$REPO" "$pf" 0 0 0

bare_text="$(join_lines bare)"
assert_eq "explicit files match the bare list" "$(join_lines explicit)" "$bare_text"
assert_eq "a directory matches the bare list" "$(join_lines directory)" "$bare_text"
assert_eq "a paths file matches the bare list" "$(join_lines from_file)" "$bare_text"
pf_nonl="$TEST_TMPDIR/paths-no-newline"
printf '%s\n%s' "$REPO/a.md" "$REPO/nested/notes-é.md" >"$pf_nonl"
declare -a no_newline=() one_entry=()
resolve_targets no_newline "$REPO" "$pf_nonl" 0 0 0
assert_eq "a paths file without a trailing newline keeps its last entry" "$(join_lines no_newline)" "$bare_text"
pf_one="$TEST_TMPDIR/paths-one"
printf '%s' "$REPO/a.md" >"$pf_one"
resolve_targets one_entry "$REPO" "$pf_one" 0 0 0
assert_eq "a one-entry paths file without a trailing newline lists that entry" "$(join_lines one_entry)" "$REPO/a.md"

assert_eq "the non-ASCII tracked name is in the bare list" "$(printf '%s\n' "${bare[@]}" | grep -c 'notes-é.md' || true)" "1"
assert_eq "untracked markdown is not in the bare list" "$(printf '%s\n' "${bare[@]}" | grep -c 'loose.md' || true)" "0"

declare -a bare_away=()
away_text="$(cd "$TEST_TMPDIR" && resolve_targets bare_away "$REPO" "" 0 0 0 && join_lines bare_away)"
assert_eq "a bare invocation from outside the checkout lists the same paths" "$away_text" "$bare_text"

mkdir -p "$REPO/untrackedonly"
printf 'u\n' >"$REPO/untrackedonly/loose.md"
declare -a untracked_only=()
resolve_targets untracked_only "$REPO" "" 0 0 0 "$REPO/untrackedonly" 2>"$TEST_TMPDIR/untracked-only.err"
assert_eq "a directory with no tracked markdown expands to nothing" "$(join_lines untracked_only)" ""
assert_eq "a directory with no tracked markdown does not name a walk" "$(cat "$TEST_TMPDIR/untracked-only.err")" ""

declare -a win_bare=() win_dir=()
resolve_targets win_bare "$REPO" "" 1 1 0
resolve_targets win_dir "$REPO" "" 1 1 0 "$REPO"
assert_eq "offset/limit windows the bare list and a directory the same way" "$(join_lines win_dir)" "$(join_lines win_bare)"
assert_eq "the window is the second sorted path" "$(join_lines win_bare)" "$REPO/nested/notes-é.md"

BADLS_BIN="$TEST_TMPDIR/bin-badls"
mkdir -p "$BADLS_BIN"
REAL_GIT="$(command -v git)"
cat >"$BADLS_BIN/git" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == "ls-files" ]]; then
    echo "fatal: stubbed ls-files failure" >&2
    exit 128
  fi
done
exec "$REAL_GIT" "\$@"
STUB
chmod +x "$BADLS_BIN/git"
declare -a badls_bare=() badls_dir=()
PATH="$BADLS_BIN:$PATH" resolve_targets badls_bare "$REPO" "" 0 0 0 2>"$TEST_TMPDIR/badls-bare.err"
assert_eq "a failing listing on a bare invocation names the status and keeps git's stderr" \
  "$(cat "$TEST_TMPDIR/badls-bare.err")" \
  "fatal: stubbed ls-files failure
detect.sh: git ls-files failed in $REPO (exit 128); nothing was scanned"
assert_eq "a failing listing on a bare invocation is an empty list" "$(join_lines badls_bare)" ""
PATH="$BADLS_BIN:$PATH" resolve_targets badls_dir "$REPO" "" 0 0 0 "$REPO/nested" 2>"$TEST_TMPDIR/badls-dir.err"
assert_eq "a failing listing on a directory names the status and keeps git's stderr" \
  "$(cat "$TEST_TMPDIR/badls-dir.err")" \
  "fatal: stubbed ls-files failure
detect.sh: git ls-files failed under $REPO/nested (exit 128); that directory expanded to nothing"
assert_eq "a failing listing on a directory is an empty list" "$(join_lines badls_dir)" ""

EXTREPO="$TEST_TMPDIR/ext"
PLAIN="$TEST_TMPDIR/plain"
mkdir -p "$EXTREPO/sub" "$PLAIN/sub"
for f in a.md sub/b.mdx c.txt d.amd; do
  printf 'x\n' >"$EXTREPO/$f"
  printf 'x\n' >"$PLAIN/$f"
done
git -C "$EXTREPO" init -q
git -C "$EXTREPO" add .
declare -a ext_bare=() ext_dir=() ext_walk=()
resolve_targets ext_bare "$EXTREPO" "" 0 0 0
assert_eq "the default extension is md" "$(join_lines ext_bare)" "$EXTREPO/a.md"
PROSE_EXTENSIONS=(md mdx)
resolve_targets ext_bare "$EXTREPO" "" 0 0 0
resolve_targets ext_dir "$EXTREPO" "" 0 0 0 "$EXTREPO"
resolve_targets ext_walk "$EXTREPO" "" 0 0 0 "$PLAIN" 2>/dev/null
PROSE_EXTENSIONS=(md)
assert_eq "prose_extensions applies to the bare listing" "$(join_lines ext_bare)" "$EXTREPO/a.md
$EXTREPO/sub/b.mdx"
assert_eq "prose_extensions applies to a tracked directory" "$(join_lines ext_dir)" "$EXTREPO/a.md
$EXTREPO/sub/b.mdx"
assert_eq "prose_extensions does not widen the filesystem walk" "$(join_lines ext_walk)" "$PLAIN/a.md"

OUTSIDE="$TEST_TMPDIR/outside"
mkdir -p "$OUTSIDE/sub"
printf 'x\n' >"$OUTSIDE/one.md"
printf 'y\n' >"$OUTSIDE/sub/two.md"
declare -a outside=()
resolve_targets outside "$REPO" "" 0 0 0 "$OUTSIDE" 2>"$TEST_TMPDIR/outside.err"
err="$(cat "$TEST_TMPDIR/outside.err")"
assert_eq "a directory outside a checkout names the filesystem walk" "$err" \
  "detect.sh: git could not confirm a work tree under $OUTSIDE (exit 128); expanding via filesystem walk"
mapfile -t expected_walk < <(find "$OUTSIDE" -name '*.md' -type f | sort -u)
assert_eq "a directory outside a checkout lists the walked markdown" "$(join_lines outside)" "$(join_lines expected_walk)"

declare -a outside_bare=()
resolve_targets outside_bare "$OUTSIDE" "" 0 0 0 2>"$TEST_TMPDIR/outside-bare.err"
assert_eq "a bare invocation outside a checkout says so" "$(cat "$TEST_TMPDIR/outside-bare.err")" \
  "detect.sh: git could not confirm a work tree at $OUTSIDE; a bare invocation has no tracked markdown to list (pass paths explicitly)"
assert_eq "a bare invocation outside a checkout is an empty list" "$(join_lines outside_bare)" ""

if ln -s /dev/null "$TEST_TMPDIR/link-probe" 2>/dev/null && [[ -L "$TEST_TMPDIR/link-probe" ]]; then
  NOGIT="$TEST_TMPDIR/nogit"
  mkdir -p "$NOGIT"
  for cmd in find sort awk; do
    ln -s "$(command -v "$cmd")" "$NOGIT/$cmd"
  done
  declare -a absent_bare=() absent_dir=()
  PATH="$NOGIT" resolve_targets absent_bare "$REPO" "" 0 0 0 2>"$TEST_TMPDIR/absent-bare.err"
  err="$(cat "$TEST_TMPDIR/absent-bare.err")"
  assert_eq "bare invocation without git reports it and lists nothing" "$err" \
    "detect.sh: git is not on PATH; a bare invocation has no tracked markdown to list (pass paths explicitly)"
  assert_eq "bare invocation without git is an empty list" "$(join_lines absent_bare)" ""
  PATH="$NOGIT" resolve_targets absent_dir "$REPO" "" 0 0 0 "$OUTSIDE" 2>"$TEST_TMPDIR/absent-dir.err"
  err="$(cat "$TEST_TMPDIR/absent-dir.err")"
  assert_eq "a directory without git reports the walk" "$err" \
    "detect.sh: git is not on PATH; directory $OUTSIDE expanded via filesystem walk (tracked-files-only is not achievable)"
  assert_eq "a directory without git lists the walked markdown" "$(join_lines absent_dir)" "$(join_lines expected_walk)"
else
  for name in \
    "bare invocation without git reports it and lists nothing" \
    "bare invocation without git is an empty list" \
    "a directory without git reports the walk" \
    "a directory without git lists the walked markdown"; do
    skip "$name" 'ln -s copies here, so a git-less PATH cannot be built out of the real binaries'
  done
fi

LINK_CASES=(
  "a repository-wide listing reads a link only when it reaches a tracked file"
  "a repository-wide listing names each skipped link and where it leads"
  "a directory target skips the same links"
  "a link named as a target is skipped the same way"
  "a link outside any repository is still read"
  "without realpath a link inside a repository is skipped and named"
  "a directory target that is a link out of the repository lists nothing it reaches"
  "a file named through a linked directory is skipped and named"
  "a directory target that links to another repository's top lists nothing it reaches"
  "a file named through a link to a directory inside the repository is read"
  "a repository entered through a link keeps the rule for links inside it"
  "without git a symlinked path inside a repository is skipped and named"
  "a link above the audited repository does not bound the files inside it"
  "a link outside the repository is read by a relative path through .."
)
if ln -s /dev/null "$TEST_TMPDIR/link-probe2" 2>/dev/null && [[ -L "$TEST_TMPDIR/link-probe2" ]] &&
  command -v realpath >/dev/null 2>&1; then
  LREPO="$TEST_TMPDIR/link-repo"
  LOUT="$TEST_TMPDIR/link-outside"
  LOTHER="$TEST_TMPDIR/link-other"
  mkdir -p "$LREPO/docs" "$LOUT" "$LOTHER/docs"
  printf 'other\n' >"$LOTHER/docs/o.md"
  git -C "$LOTHER" init -q
  git -C "$LOTHER" add docs
  printf 'outside\n' >"$LOUT/secret.md"
  printf 'a\n' >"$LREPO/docs/a.md"
  printf 'local\n' >"$LREPO/notes.local.md"
  printf 'notes.local.md\n' >"$LREPO/.gitignore"
  ln -s "$LOUT/secret.md" "$LREPO/docs/abs-out.md"
  ln -s ../../link-outside/secret.md "$LREPO/docs/rel-out.md"
  ln -s ../notes.local.md "$LREPO/docs/ignored.md"
  ln -s ../.git/config "$LREPO/docs/git-config.md"
  ln -s a.md "$LREPO/docs/in.md"
  ln -s ../link-other/docs "$LREPO/vendor"
  ln -s ../link-other "$LREPO/peer"
  ln -s docs "$LREPO/alias"
  git -C "$LREPO" init -q
  git -C "$LREPO" add .gitignore docs vendor peer alias
  real_out="$(realpath -- "$LOUT/secret.md")"
  real_ignored="$(realpath -- "$LREPO/notes.local.md")"
  real_config="$(realpath -- "$LREPO/.git/config")"
  real_other="$(realpath -- "$LOTHER/docs/o.md")"
  declare -a link_bare=() link_dir=() link_named=() link_plain=() link_nort=() link_vendor=() link_through=() \
  link_peer=() link_alias=() link_entry=() link_nogit=()
  resolve_targets link_bare "$LREPO" "" 0 0 0 2>"$TEST_TMPDIR/link-bare.err"
  assert_eq "${LINK_CASES[0]}" "$(join_lines link_bare)" "$LREPO/docs/a.md
$LREPO/docs/in.md"
  assert_eq "${LINK_CASES[1]}" "$(cat "$TEST_TMPDIR/link-bare.err")" \
    "detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/docs/abs-out.md -> $real_out
detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/docs/git-config.md -> $real_config
detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/docs/ignored.md -> $real_ignored
detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/docs/rel-out.md -> $real_out"
  resolve_targets link_dir "$LREPO" "" 0 0 0 "$LREPO/docs" 2>/dev/null
  assert_eq "${LINK_CASES[2]}" "$(join_lines link_dir)" "$(join_lines link_bare)"
  resolve_targets link_named "$LREPO" "" 0 0 0 "$LREPO/docs/abs-out.md" "$LREPO/docs/in.md" 2>/dev/null
  assert_eq "${LINK_CASES[3]}" "$(join_lines link_named)" "$LREPO/docs/in.md"
  ln -s "$LOUT/secret.md" "$LOUT/plain-link.md"
  resolve_targets link_plain "$LREPO" "" 0 0 0 "$LOUT/plain-link.md" 2>/dev/null
  assert_eq "${LINK_CASES[4]}" "$(join_lines link_plain)" "$LOUT/plain-link.md"
  NORT="$TEST_TMPDIR/no-realpath"
  mkdir -p "$NORT"
  for cmd in git sort awk dirname; do
    ln -s "$(command -v "$cmd")" "$NORT/$cmd"
  done
  PATH="$NORT" resolve_targets link_nort "$LREPO" "" 0 0 0 "$LREPO/docs/a.md" "$LREPO/docs/in.md" 2>"$TEST_TMPDIR/link-nort.err"
  assert_eq "${LINK_CASES[5]}" "$(join_lines link_nort)|$(cat "$TEST_TMPDIR/link-nort.err")" \
    "$LREPO/docs/a.md|detect.sh: realpath is not on PATH; skipped a symlinked path inside a repository: $LREPO/docs/in.md"
  resolve_targets link_vendor "$LREPO" "" 0 0 0 "$LREPO/vendor" 2>"$TEST_TMPDIR/link-vendor.err"
  assert_eq "${LINK_CASES[6]}" "$(join_lines link_vendor)|$(cat "$TEST_TMPDIR/link-vendor.err")" \
    "|detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/vendor/o.md -> $real_other"
  resolve_targets link_through "$LREPO" "" 0 0 0 "$LREPO/vendor/o.md" 2>"$TEST_TMPDIR/link-through.err"
  assert_eq "${LINK_CASES[7]}" "$(join_lines link_through)|$(cat "$TEST_TMPDIR/link-through.err")" \
    "|detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $LREPO/vendor/o.md -> $real_other"
  resolve_targets link_peer "$LREPO" "" 0 0 0 "$LREPO/peer" 2>/dev/null
  assert_eq "${LINK_CASES[8]}" "$(join_lines link_peer)" ""
  resolve_targets link_alias "$LREPO" "" 0 0 0 "$LREPO/alias/a.md" "$LREPO/alias/abs-out.md" 2>/dev/null
  assert_eq "${LINK_CASES[9]}" "$(join_lines link_alias)" "$LREPO/alias/a.md"
  ln -s "$LREPO" "$TEST_TMPDIR/link-entry"
  resolve_targets link_entry "$LREPO" "" 0 0 0 "$TEST_TMPDIR/link-entry/docs/a.md" "$TEST_TMPDIR/link-entry/docs/abs-out.md" 2>/dev/null
  assert_eq "${LINK_CASES[10]}" "$(join_lines link_entry)" "$TEST_TMPDIR/link-entry/docs/a.md"
  NOGIT="$TEST_TMPDIR/no-git"
  mkdir -p "$NOGIT"
  for cmd in realpath sort awk dirname; do
    ln -s "$(command -v "$cmd")" "$NOGIT/$cmd"
  done
  PATH="$NOGIT" resolve_targets link_nogit "$LREPO" "" 0 0 0 "$LREPO/docs/a.md" "$LREPO/docs/in.md" 2>"$TEST_TMPDIR/link-nogit.err"
  assert_eq "${LINK_CASES[11]}" "$(join_lines link_nogit)|$(cat "$TEST_TMPDIR/link-nogit.err")" \
    "$LREPO/docs/a.md|detect.sh: git is not on PATH; skipped a symlinked path inside a repository: $LREPO/docs/in.md"
  LOUTER="$TEST_TMPDIR/link-outer"
  mkdir -p "$LOUTER"
  git -C "$LOUTER" init -q
  ln -s "$LREPO" "$LOUTER/work"
  declare -a link_outer=() link_dotdot=()
  resolve_targets link_outer "$LOUTER/work/docs" "" 0 0 0 "$LOUTER/work/docs/a.md" "$LOUTER/work/docs/abs-out.md" 2>/dev/null
  assert_eq "${LINK_CASES[12]}" "$(join_lines link_outer)" "$LOUTER/work/docs/a.md"
  pushd "$LREPO/docs" >/dev/null || exit 1
  resolve_targets link_dotdot "$LREPO" "" 0 0 0 ../../link-outside/plain-link.md 2>/dev/null
  popd >/dev/null || exit 1
  assert_eq "${LINK_CASES[13]}" "$(join_lines link_dotdot)" "../../link-outside/plain-link.md"
else
  for name in "${LINK_CASES[@]}"; do
    skip "$name" 'no symlinks or no realpath here'
  done
fi

FSM="$TEST_TMPDIR/fsmonitor-repo"
git init -q "$FSM"
printf '# A\n' >"$FSM/a.md"
git -C "$FSM" -c user.name=t -c user.email=t@invalid add a.md
git -C "$FSM" -c user.name=t -c user.email=t@invalid commit -qm t
printf '#!/bin/sh\ntouch %q\n' "$TEST_TMPDIR/fsmonitor-ran" >"$TEST_TMPDIR/fsmonitor.sh"
chmod +x "$TEST_TMPDIR/fsmonitor.sh"
git -C "$FSM" config core.fsmonitor "$TEST_TMPDIR/fsmonitor.sh"
declare -a fsm_list=()
resolve_targets fsm_list "$TEST_TMPDIR" "" 0 0 0 "$FSM" 2>/dev/null
assert_eq "a target repository's core.fsmonitor does not run" "$([[ -e "$TEST_TMPDIR/fsmonitor-ran" ]] && echo ran || echo not-run)" "not-run"

if [[ "$FAILED" -ne 0 ]]; then
  printf 'Result: %s failed, %s host skip(s)\n' "$FAILED" "$SKIPPED" >&2
  exit 1
fi
printf 'Result: all passed, %s host skip(s)\n' "$SKIPPED"
