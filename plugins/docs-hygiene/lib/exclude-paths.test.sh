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

r1="$(repo_new)" || exit 2
mkdir -p "$r1/docs/conventions" "$r1/vendor/sub" "$r1/notes"
cat >"$r1/docs/conventions/docs-hygiene.yaml" <<'EOF'
exclude_paths:
  - "vendor/**"
  - "**/*.generated.md"
  - "ROOT.md"
EOF
exclude_paths_load "$r1"
if (cd "$r1" && exclude_paths_is_excluded "vendor/sub/a.md"); then ok "block list excludes vendor/sub/a.md"; else bad "block list should exclude vendor/sub/a.md"; fi
if (cd "$r1" && exclude_paths_is_excluded "top.generated.md"); then ok "block list excludes root **/*.generated.md"; else bad "block list should exclude root **/*.generated.md"; fi
if (cd "$r1" && exclude_paths_is_excluded "notes/sub.generated.md"); then ok "block list excludes nested **/*.generated.md"; else bad "block list should exclude nested **/*.generated.md"; fi
if (cd "$r1" && exclude_paths_is_excluded "ROOT.md"); then ok "block list excludes exact root file"; else bad "block list should exclude ROOT.md"; fi
if (cd "$r1" && exclude_paths_is_excluded "$r1/vendor/sub/a.md"); then ok "absolute path under repo root excluded"; else bad "absolute path under repo root should be excluded"; fi
if (cd "$r1" && ! exclude_paths_is_excluded "notes/keep.md"); then ok "unmatched path is kept"; else bad "notes/keep.md should not be excluded"; fi
if (cd "$r1" && ! exclude_paths_is_excluded "$TMP/outside/vendor/a.md"); then ok "path outside repo root is never excluded"; else bad "outside path should not be excluded"; fi
if (cd "$r1/notes" && exclude_paths_is_excluded "../vendor/sub/a.md"); then ok "parent traversal from subdir excludes ../vendor/sub/a.md"; else bad "parent traversal from subdir should exclude ../vendor/sub/a.md"; fi
if (cd "$r1" && exclude_paths_is_excluded "$r1/notes/../vendor/nonexistent/a.md"); then ok "lexical parent traversal for nonexistent path excludes vendor"; else bad "lexical parent traversal should exclude nonexistent vendor path"; fi
if (cd "$r1/notes" && ! exclude_paths_is_excluded "../../outside/vendor/a.md"); then ok "parent traversal escaping repo root is not excluded"; else bad "parent traversal escaping repo root should not be excluded"; fi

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
err4="$(exclude_paths_load "$r4" 2>&1)"
exclude_paths_load "$r4" 2>/dev/null
if [[ "$err4" == *"WARN"* && "${#EXCLUDE_PATHS_PATTERNS[@]}" -eq 0 ]]; then
  ok "scalar exclude_paths warns and drops layer"
else
  bad "scalar exclude_paths should warn and drop (err=$err4 count=${#EXCLUDE_PATHS_PATTERNS[@]})"
fi

printf 'exclude_paths:\n  - ""\n' >"$r4/docs/conventions/docs-hygiene.yaml"
err5="$(exclude_paths_load "$r4" 2>&1)"
exclude_paths_load "$r4" 2>/dev/null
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
