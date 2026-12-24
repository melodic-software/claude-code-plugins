#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SELF_DIR/../test-git-helpers.sh"

# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"
# shellcheck source=fixture-tree.sh
. "$SELF_DIR/fixture-tree.sh"
# shellcheck source=changelog-fragments.sh
. "$SELF_DIR/changelog-fragments.sh"

f=""

base_fixture() {
  local dir name
  fixture_tree::build "$1" --git --plugins --label fragments-lib || return 1
  dir="${!1}"
  for name in alpha beta; do
    mkdir -p "$dir/plugins/$name/.claude-plugin"
    printf '{"name":"%s","version":"1.0.0"}\n' "$name" >"$dir/plugins/$name/.claude-plugin/plugin.json"
  done
  if [[ -n "$2" ]]; then
    printf '%s\n' "$2" >"$dir/scripts/fragment-plugins.txt"
  fi
  git_test_config "$dir" add -A
  git_test_config "$dir" commit -qm base
}

fragment() {
  mkdir -p "$1/.changes/$2"
  printf -- '---\nbump: %s\n---\n\n### Fixed\n\n- x\n' "$3" >"$1/.changes/$2/feat-x-0123abcd.md"
  git_test_config "$1" add -A
}

delivered() {
  (cd "$1" && changelog_fragments::bump_delivered HEAD "$2" "$3" "$4")
}

expect_rc() {
  if (($2 == $3)); then ok "$1"; else fail "$1: want rc $2, got $3"; fi
}

base_fixture f $'# comment\nalpha  # pilot'
(cd "$f" && changelog_fragments::in_mode alpha)
expect_rc "a listed plugin is in fragment mode, inline comment stripped" 0 $?
(cd "$f" && changelog_fragments::in_mode beta)
expect_rc "an unlisted plugin is not" 1 $?
rm -rf "$f"

base_fixture f ""
(cd "$f" && changelog_fragments::in_mode alpha)
expect_rc "a missing list puts no plugin in fragment mode" 1 $?
rm -rf "$f"

base_fixture f 'alpha'
(
  cd "$f" || exit 1
  read_list::into() { return 1; }
  changelog_fragments::in_mode alpha
  changelog_fragments::in_mode alpha
)
expect_rc "a list that cannot be read stays an error on the second call" 2 $?
rm -rf "$f"

(CHANGELOG_HEAD_REF=release/plugins changelog_fragments::is_release_pr)
expect_rc "the release branch is the release pull request" 0 $?
(CHANGELOG_HEAD_REF=feat/release/plugins changelog_fragments::is_release_pr)
expect_rc "a branch that only contains the release branch name is not" 1 $?
(unset CHANGELOG_HEAD_REF && changelog_fragments::is_release_pr)
expect_rc "no head ref (a push, a fork, a local run) is not" 1 $?

base_fixture f alpha
delivered "$f" beta 1.0.0 1.0.1
expect_rc "a moved version is a bump for a legacy plugin" 0 $?
delivered "$f" alpha 1.0.0 1.0.1
expect_rc "a moved version is a bump for a fragment-mode plugin" 0 $?
delivered "$f" alpha 1.0.0 1.0.0
expect_rc "an unmoved version with no fragment is no bump" 1 $?
fragment "$f" alpha minor
delivered "$f" alpha 1.0.0 1.0.0
expect_rc "an added minor fragment is a bump for a fragment-mode plugin" 0 $?
fragment "$f" beta minor
delivered "$f" beta 1.0.0 1.0.0
expect_rc "an added fragment is no bump for a plugin not in fragment mode" 1 $?
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha none
delivered "$f" alpha 1.0.0 1.0.0
expect_rc "an added bump: none fragment is no bump" 1 $?
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha patch
git_test_config "$f" commit -qm pending
delivered "$f" alpha 1.0.0 1.0.0
expect_rc "a fragment already on the base is not this change set's bump" 1 $?
(cd "$f" && changelog_fragments::bump_delivered no-such-ref alpha 1.0.0 1.0.0 2>/dev/null)
expect_rc "a git failure is rc 2, never a pass or a plain stale" 2 $?
rm -rf "$f"

expect_out() {
  local label="$1" want="$2" got
  shift 2
  got="$(cd "$f" && "$@")"
  if [[ "$got" == "$want" ]]; then ok "$label"; else fail "$label: want '$want', got '$got'"; fi
}
base_fixture f alpha
mkdir -p "$f/docs/contracts/ctr" "$f/docs/conventions/cnv" "$f/docs/conventions/ctr" "$f/docs/contracts/alpha"
for d in contracts/ctr conventions/cnv contracts/alpha; do
  printf '# Changelog\n\n## 1.0.0 - 2026-01-01\n' >"$f/docs/$d/CHANGELOG.md"
done
printf 'stub\n' >"$f/docs/conventions/ctr/README.md"
expect_out "root_of finds a plugin first" plugins/alpha changelog_fragments::root_of alpha
expect_out "root_of finds a convention under docs/contracts/" docs/contracts/ctr changelog_fragments::root_of ctr
expect_out "root_of finds a convention under docs/conventions/" docs/conventions/cnv changelog_fragments::root_of cnv
expect_out "convention_of names a docs/contracts/ convention" ctr changelog_fragments::convention_of docs/contracts/ctr/README.md
expect_out "convention_of names a docs/conventions/ convention" cnv changelog_fragments::convention_of docs/conventions/cnv/CHANGELOG.md
expect_out "convention_of skips a stub left at the old home" "" changelog_fragments::convention_of docs/conventions/ctr/README.md
expect_out "convention_of skips a name a plugin owns" "" changelog_fragments::convention_of docs/contracts/alpha/README.md
expect_out "convention_of skips a path outside both homes" "" changelog_fragments::convention_of plugins/alpha/README.md
rm -rf "$f"

reference() {
  local from="$1" to="$2" path="$3" moved=false reshaped=false
  if [[ "$path" == */plugin.json ]]; then
    [[ "$(git show "$from:$path" 2>/dev/null | jq -r '.version // empty' 2>/dev/null)" == "$(git show "$to:$path" 2>/dev/null | jq -r '.version // empty' 2>/dev/null)" ]] || moved=true
    [[ "$(git show "$from:$path" 2>/dev/null | jq -cS 'del(.version)' 2>/dev/null)" == "$(git show "$to:$path" 2>/dev/null | jq -cS 'del(.version)' 2>/dev/null)" ]] || reshaped=true
  elif [[ "$(git show "$from:$path" 2>/dev/null | changelog_fragments::newest_version -)" != "$(git show "$to:$path" 2>/dev/null | changelog_fragments::newest_version -)" ]]; then
    moved=true
  fi
  printf '%s %s\n' "$moved" "$reshaped"
}
answer() {
  local path
  changelog_fragments::compare_newest "$@"
  shift 2
  for path; do
    printf '%s %s\n' "$([[ -n "${CF_MOVED[$path]:-}" ]] && echo true || echo false)" "$([[ -n "${CF_RESHAPED[$path]:-}" ]] && echo true || echo false)"
  done
}
expected_for() {
  local path
  for path; do printf '%s\n' "${expected[$path]}"; done
}
calls="$(mktemp)"
git() {
  printf 'git\n' >>"$calls"
  command git "$@"
}
put() { mkdir -p "$(dirname "$f/$1")" && printf '%b' "$2" >"$f/$1"; }
fixture_tree::build f --git --label fragments-compare || exit 1
cases=(
  'a/.claude-plugin/plugin.json' '{"name":"a","version":"1.0.0","x":[1,2]}\n' '{"x":[1,2],"version":"1.0.0","name":"a"}\n'
  'b/.claude-plugin/plugin.json' '{"version":"1.0.0"}\n' '{"version":"1.0.1"}\n'
  'c/.claude-plugin/plugin.json' '{"version":"1","n":1.0}\n' '{"version":"1","n":1}\n'
  'd/.claude-plugin/plugin.json' '-' '{"version":"1.0.0"}\n'
  'e/.claude-plugin/plugin.json' '{"version":"1.0.0"}\n' '-'
  'f/.claude-plugin/plugin.json' '{"version":"1.0.0"}\n' '{"version":"1.0.0",\n'
  'g/.claude-plugin/plugin.json' '{"version":1}\n' '{"version":"1"}\n'
  'h/.claude-plugin/plugin.json' '{\r\n  "description": "\xc3\xa9t\xc3\xa9 \xe2\x80\x94 x",\r\n  "version": "2.0.0"\r\n}\r\n' '{"description":"\xc3\xa9t\xc3\xa9 \xe2\x80\x94 y","version":"2.0.0"}'
  'i/.claude-plugin/plugin.json' '\xef\xbb\xbf{"version":"1.0.0"}\n' '{"version":"1.0.0"}\n'
  'j/.claude-plugin/plugin.json' '{"version":null,"k":{"b":1,"a":2}}\n' '{"k":{"a":2,"b":1}}\n'
  'k/.claude-plugin/plugin.json' '\n' '{"version":"1.0.0"}\n'
  'l/.claude-plugin/plugin.json' '[1]\n' '[2]\n'
  'm/.claude-plugin/plugin.json' '{"version":"1.0.0\\n"}\n' '{"version":"1.0.0"}\n'
  'n/.claude-plugin/plugin.json' '{"version":"1.0.0"} {"version":"2.0.0"}\n' '{"version":"1.0.0"}\n'
  'o/.claude-plugin/plugin.json' '{"version":"1.0.0","d":"\xff"}\n' '{"version":"1.0.0","d":"x"}\n'
  'x/CHANGELOG.md' '# Changelog\r\n\r\n## [1.2.0] - 2026-01-01\r\n' '# Changelog\n\n## 1.3.0\n\n## 1.2.0\n'
  'y/CHANGELOG.md' '# Changelog\n\nno heading\n' '## 2.0 - x'
  'z/CHANGELOG.md' '-' '##\t1.2.3.4x\n'
  'w/CHANGELOG.md' '## [1.0.0]\n### 2.0.0\n' '## [1.0.0] later\n'
)
for ((i = 0; i < ${#cases[@]}; i += 3)); do [[ "${cases[i + 1]}" == - ]] || put "${cases[i]}" "${cases[i + 1]}"; done
put keep '\n'
git_test_config "$f" add -A
git_test_config "$f" commit -qm one
for ((i = 0; i < ${#cases[@]}; i += 3)); do
  rm -f "$f/${cases[i]}"
  [[ "${cases[i + 2]}" == - ]] || put "${cases[i]}" "${cases[i + 2]}"
done
git_test_config "$f" add -A
git_test_config "$f" commit -qm two
paths=()
for ((i = 0; i < ${#cases[@]}; i += 3)); do paths+=("${cases[i]}"); done
declare -A expected=()
for path in "${paths[@]}"; do
  want="$(cd "$f" && reference HEAD~1 HEAD "$path")"
  expected["$path"]="$want"
  got="$(cd "$f" && answer HEAD~1 HEAD "$path")"
  if [[ "$got" == "$want" ]]; then ok "compare_newest matches the per-file pipelines on $path ($want)"; else fail "compare_newest on $path: want '$want', got '$got'"; fi
done
want="$(expected_for "${paths[@]}")"
got="$(cd "$f" && answer HEAD~1 HEAD "${paths[@]}")"
if [[ "$got" == "$want" ]]; then ok "compare_newest matches the per-file pipelines on every case at once"; else fail "compare_newest on every case: want '$want', got '$got'"; fi
clean=(a/.claude-plugin/plugin.json b/.claude-plugin/plugin.json c/.claude-plugin/plugin.json d/.claude-plugin/plugin.json e/.claude-plugin/plugin.json h/.claude-plugin/plugin.json)
: >"$calls"
(cd "$f" && changelog_fragments::compare_newest HEAD~1 HEAD "${clean[@]}")
expect_rc "well-formed manifests are read with one git start" 1 "$(wc -l <"$calls")"
want="$(expected_for "${clean[@]}")"
: >"$calls"
got="$(cd "$f" && jq() { command jq "$@" | sed 's/$/\r/'; } && answer HEAD~1 HEAD "${clean[@]}")"
if [[ "$got" == "$want" && "$(wc -l <"$calls")" == 1 ]]; then ok "a jq that ends lines with CRLF (native jq.exe) keeps the one-start read and its answers"; else fail "CRLF jq: want '$want' in one git start, got '$got' in $(wc -l <"$calls")"; fi
: >"$calls"
(cd "$f" && changelog_fragments::existing_at HEAD~1 keep a/.claude-plugin/plugin.json d/.claude-plugin/plugin.json nope)
expect_rc "existing_at reads every path with one git start" 1 "$(wc -l <"$calls")"
want="$(cd "$f" && for path in keep d/.claude-plugin/plugin.json nope a; do command git cat-file -e "HEAD~1:$path" 2>/dev/null && echo "$path"; done | LC_ALL=C sort)"
got="$(cd "$f" && changelog_fragments::existing_at HEAD~1 keep d/.claude-plugin/plugin.json nope a && printf '%s\n' "${!CF_EXISTS[@]}" | LC_ALL=C sort)"
if [[ "$got" == "$want" ]]; then ok "existing_at answers as git cat-file -e (a file, an absent file, a tree)"; else fail "existing_at: want '$want', got '$got'"; fi
unset -f git
rm -rf "$f" "$calls"

test_harness::report
