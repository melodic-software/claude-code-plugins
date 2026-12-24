#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=exclude-paths.sh
source "$SCRIPT_DIR/exclude-paths.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok() {
  echo "ok: $1"
  PASS=$((PASS + 1))
}
bad() {
  echo "FAIL: $1" >&2
  FAIL=$((FAIL + 1))
}

assert_glob_match() {
  local label="$1" pat="$2" path="$3" re=""
  re="$(exclude_paths_glob_to_ere "$pat")"
  if [[ "$path" =~ $re ]]; then
    ok "$label ($pat matches $path)"
  else
    bad "$label ($pat -> $re should match $path)"
  fi
}

assert_glob_no_match() {
  local label="$1" pat="$2" path="$3" re=""
  re="$(exclude_paths_glob_to_ere "$pat")"
  if [[ "$path" =~ $re ]]; then
    bad "$label ($pat -> $re should not match $path)"
  else
    ok "$label ($pat does not match $path)"
  fi
}

assert_glob_match "exact root file" "README.md" "README.md"
assert_glob_no_match "exact root file does not match subdir" "README.md" "docs/README.md"
assert_glob_match "root wildcard" "*.md" "README.md"
assert_glob_no_match "root wildcard does not cross slash" "*.md" "docs/README.md"
assert_glob_match "subdir wildcard" "docs/*.md" "docs/guide.md"
assert_glob_no_match "subdir wildcard does not cross slash" "docs/*.md" "docs/sub/guide.md"
assert_glob_match "single-char wildcard" "docs/v?.md" "docs/v1.md"
assert_glob_no_match "single-char wildcard does not match slash" "docs/v?.md" "docs/v/.md"
assert_glob_match "double-star subtree direct child" "vendor/**" "vendor/a.md"
assert_glob_match "double-star subtree deep child" "vendor/**" "vendor/a/b/c.md"
assert_glob_no_match "double-star subtree prefix isolation" "vendor/**" "vendor2/a.md"
assert_glob_no_match "double-star subtree does not match nested root" "vendor/**" "sub/vendor/a.md"
assert_glob_match "trailing slash shorthand" "vendor/" "vendor/a/b.md"
assert_glob_match "leading double-star matches root" "**/fixtures/**" "fixtures/a.md"
assert_glob_match "leading double-star matches nested" "**/fixtures/**" "a/b/fixtures/c/d.md"
assert_glob_no_match "leading double-star respects segment boundary" "**/fixtures/**" "a/myfixtures/c.md"
assert_glob_match "leading double-star extension at root" "**/*.generated.md" "foo.generated.md"
assert_glob_match "leading double-star extension nested" "**/*.generated.md" "a/b/foo.generated.md"
assert_glob_no_match "leading double-star extension suffix" "**/*.generated.md" "a/foo.generated.md.bak"
assert_glob_match "interior double-star zero segments" "docs/**/notes.md" "docs/notes.md"
assert_glob_match "interior double-star one segment" "docs/**/notes.md" "docs/a/notes.md"
assert_glob_match "interior double-star many segments" "docs/**/notes.md" "docs/a/b/c/notes.md"
assert_glob_match "regex metacharacters escaped" "docs/a+b(1).md" "docs/a+b(1).md"
assert_glob_no_match "regex metacharacters stay literal" "docs/a+b(1).md" "docs/aaab1.md"
assert_glob_match "leading ./ normalized" "./vendor/**" "vendor/x.md"
assert_glob_match "leading / normalized" "/vendor/**" "vendor/x.md"

repo_new() {
  local d
  d="$(mktemp -d "$TMP/repo.XXXXXX")" || exit 2
  git -C "$d" init -q
  printf '%s\n' "$d"
}

expect_excluded() {
  if (cd "$2" && exclude_paths_is_excluded "$3"); then ok "$1"; else bad "$1 ($3 was kept)"; fi
}
expect_kept() {
  if (cd "$2" && ! exclude_paths_is_excluded "$3"); then ok "$1"; else bad "$1 ($3 was excluded)"; fi
}

r1="$(repo_new)" || exit 2
mkdir -p "$r1/docs/conventions" "$r1/vendor/sub" "$r1/notes"
cat >"$r1/docs/conventions/docs-hygiene.yaml" <<'EOF'
exclude_paths:
  - "vendor/**"
  - "**/*.generated.md"
  - "ROOT.md"
EOF
exclude_paths_load "$r1"
expect_excluded "block list excludes vendor/sub/a.md" "$r1" "vendor/sub/a.md"
expect_excluded "block list excludes root **/*.generated.md" "$r1" "top.generated.md"
expect_excluded "block list excludes nested **/*.generated.md" "$r1" "notes/sub.generated.md"
expect_excluded "block list excludes exact root file" "$r1" "ROOT.md"
expect_excluded "absolute path under repo root excluded" "$r1" "$r1/vendor/sub/a.md"
expect_kept "unmatched path is kept" "$r1" "notes/keep.md"
expect_kept "path outside repo root is never excluded" "$r1" "$TMP/outside/vendor/a.md"
expect_excluded "parent traversal from subdir excludes ../vendor/sub/a.md" "$r1/notes" "../vendor/sub/a.md"
expect_excluded "lexical parent traversal for nonexistent path excludes vendor" "$r1" "$r1/notes/../vendor/nonexistent/a.md"
expect_kept "parent traversal escaping repo root is not excluded" "$r1/notes" "../../outside/vendor/a.md"

r2="$(repo_new)" || exit 2
mkdir -p "$r2/docs/conventions"
printf 'exclude_paths: ["mirror/**", "exact.md"]\n' >"$r2/docs/conventions/docs-hygiene.yaml"
exclude_paths_load "$r2"
if (cd "$r2" && exclude_paths_is_excluded "mirror/x/y.md" && exclude_paths_is_excluded "exact.md" && ! exclude_paths_is_excluded "other.md"); then
  ok "flow list loads and filters cleanly"
else
  bad "flow list load failed"
fi

r3="$(repo_new)" || exit 2
mkdir -p "$r3/team-conventions"
cat >"$r3/AGENTS.md" <<'EOF'
<!-- BEGIN GENERATED: convention-home -->
Team conventions live in `team-conventions`.
<!-- END GENERATED: convention-home -->
EOF
printf 'exclude_paths: ["synced/**"]\n' >"$r3/team-conventions/docs-hygiene.yaml"
exclude_paths_load "$r3"
if (cd "$r3" && exclude_paths_is_excluded "synced/file.md"); then
  ok "custom convention home is honored"
else
  bad "custom convention home should be honored"
fi

r4="$(repo_new)" || exit 2
mkdir -p "$r4/docs/conventions"
printf 'exclude_paths: "vendor/**"\n' >"$r4/docs/conventions/docs-hygiene.yaml"
exclude_paths_load "$r4" 2>"$TMP/err"
err4="$(<"$TMP/err")"
if [[ "$err4" == *"WARN"* && "${#EXCLUDE_PATHS_PATTERNS[@]}" -eq 0 ]]; then
  ok "scalar exclude_paths warns and drops layer"
else
  bad "scalar exclude_paths should warn and drop (err=$err4 count=${#EXCLUDE_PATHS_PATTERNS[@]})"
fi

printf 'exclude_paths:\n  - ""\n' >"$r4/docs/conventions/docs-hygiene.yaml"
exclude_paths_load "$r4" 2>"$TMP/err"
err5="$(<"$TMP/err")"
if [[ "$err5" == *"WARN"* && "${#EXCLUDE_PATHS_PATTERNS[@]}" -eq 0 ]]; then
  ok "empty item in exclude_paths warns and drops layer"
else
  bad "empty item should warn and drop (err=$err5)"
fi

r5="$(repo_new)" || exit 2
mkdir -p "$r5/docs/conventions"
printf 'exclude_paths: ["vendor/**"]\n' >"$r5/docs/conventions/docs-hygiene.yaml"
if (HOME="$r5" exclude_paths_load "$r5" && [[ "${#EXCLUDE_PATHS_PATTERNS[@]}" -eq 0 ]]); then
  ok "repository rooted at \$HOME is skipped"
else
  bad "repository rooted at \$HOME should be skipped"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "$FAIL check(s) failed." >&2
  exit 1
fi
echo "OK: exclude-paths.sh tests passed ($PASS checks)"
