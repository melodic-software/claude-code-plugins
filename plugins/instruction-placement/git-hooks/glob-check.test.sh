#!/usr/bin/env bash
# test-scope: plugins/instruction-placement/git-hooks/glob-check.sh plugins/instruction-placement/git-hooks/index-check.sh plugins/instruction-placement/git-hooks/entries.json plugins/instruction-placement/scripts/check-rule-globs.sh plugins/instruction-placement/scripts/glob-tools.sh plugins/instruction-placement/scripts/render-index.sh plugins/instruction-placement/scripts/lib/discover.sh plugins/instruction-placement/scripts/lib/rule-frontmatter.awk plugins/instruction-placement/lib/git-hooks/check-lib.sh plugins/instruction-placement/lib/git-hooks/install.mjs plugins/instruction-placement/.claude-plugin/plugin.json
# fixture-isolation-scope: this suite builds git fixtures and clears inherited git env
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG CLAUDECODE AI_AGENT

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/glob-check.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  mkdir -p "$REPO/src" "$REPO/.claude/rules"
  printf 'class X {}\n' >"$REPO/src/a.cs"
  printf -- '---\npaths:\n  - "src/**/*.cs"\n---\n\n# C# rule\n' >"$REPO/.claude/rules/csharp.md"
  if [[ "${1:-}" == with-stale ]]; then
    printf -- '---\npaths:\n  - "nowhere/**/*.rs"\n---\n\n# Stale rule\n' >"$REPO/.claude/rules/stale.md"
  fi
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}

check() {
  local repo="$1" out rc
  shift
  out="$(cd "$repo" && sh "$CHECK" "$@" 2>"$WORK/stderr")"
  rc=$?
  printf '%s|%s|%s' "$rc" "$out" "$(cat "$WORK/stderr")"
}

rc_of() { printf '%s' "${1%%|*}"; }
err_of() {
  local rest="${1#*|}"
  printf '%s' "${rest#*|}"
}

new_repo
git -C "$REPO" mv src/a.cs src/a.txt
got="$(check "$REPO")"
expect "renaming the only file a rule glob matched fails" 1 "$(rc_of "$got")"
expect "failure names the rule file" yes \
  "$(grep -qF '.claude/rules/csharp.md:1:' < <(err_of "$got") && echo yes)"
expect "failure names the broken pattern and status" yes \
  "$(grep -qF "paths glob 'src/**/*.cs' became zero-match" < <(err_of "$got") && echo yes)"

new_repo with-stale
printf 'other\n' >"$REPO/src/extra.txt"
git -C "$REPO" add src/extra.txt
git -C "$REPO" commit -q -m extra --no-verify
git -C "$REPO" rm -q src/extra.txt
expect "pre-existing zero-match on base passes on unrelated delete" "0||" "$(check "$REPO")"

STUB="$WORK/stub"
mkdir -p "$STUB"
cp "$CHECK" "$STUB/glob-check.sh"
cp "$PLUGIN/lib/git-hooks/check-lib.sh" "$STUB/check-lib.sh"
cp "$PLUGIN/scripts/check-rule-globs.sh" "$STUB/check-rule-globs.sh"
printf '#!/usr/bin/env bash\necho INVOKED >"%s/glob-tools.ran"\nexit 2\n' "$WORK" >"$STUB/glob-tools.sh"
chmod +x "$STUB/glob-tools.sh"

new_repo with-stale
printf 'added\n' >"$REPO/src/b.cs"
git -C "$REPO" add src/b.cs
rm -f "$WORK/glob-tools.ran"
got="$(CHECK="$STUB/glob-check.sh" check "$REPO")"
expect "commit with no deletes, renames, or rules changes passes silently" "0||" "$got"
expect "and exits without invoking glob-tools.sh" no \
  "$([[ -e "$WORK/glob-tools.ran" ]] && echo yes || echo no)"

new_repo
printf -- '---\npaths:\n  - "src/[bad/**/*.cs"\n---\n\n# Bad\n' >"$REPO/.claude/rules/csharp.md"
git -C "$REPO" add .claude/rules/csharp.md
got="$(check "$REPO")"
expect "staged edit introducing bad-bracket fails" 1 "$(rc_of "$got")"
expect "bad-bracket failure names rule and pattern" yes \
  "$(grep -qF ".claude/rules/csharp.md:1: paths glob 'src/[bad/**/*.cs' is bad-bracket" < <(err_of "$got") && echo yes)"

new_repo
rm "$REPO/src/a.cs"
got="$(check "$REPO" --worktree)"
expect "--worktree catches unstaged deletion breaking rule glob" 1 "$(rc_of "$got")"

OUTSIDE="$WORK/outside"
mkdir -p "$OUTSIDE"
expect "outside a git repository exits 0 silently" "0||" "$(check "$OUTSIDE" --worktree)"

new_repo
status="$(node "$INSTALL" copy --scope local --repo "$REPO")"
expect "the vendored installer installs both entries" \
  '[{"entry":"index-check","status":"installed"},{"entry":"glob-check","status":"installed"}]' "$status"
expect "the installed glob-check copy carries the stamp on line 2" yes \
  "$(grep -qE '^# instruction-placement glob-check sha256:[0-9a-f]{64}$' < <(sed -n 2p "$REPO/.git/hooks/instruction-placement/glob-check.sh") && echo yes)"
expect "check-rule-globs.sh, glob-tools.sh, discover.sh, and rule-frontmatter.awk sit beside the installed copy" yes \
  "$([[ -f "$REPO/.git/hooks/instruction-placement/check-rule-globs.sh" && -f "$REPO/.git/hooks/instruction-placement/glob-tools.sh" && -f "$REPO/.git/hooks/instruction-placement/discover.sh" && -f "$REPO/.git/hooks/instruction-placement/rule-frontmatter.awk" ]] && echo yes)"

printf -- '---\nglobs: "src/**/*.cs"\n---\n\n# Globs rule\n' >"$REPO/.claude/rules/globs.md"
git -C "$REPO" add .claude/rules/globs.md
err="$(git -C "$REPO" commit -q -m globs 2>&1)"
expect "git commit fails on a rule scoped by globs" "1" "$?"
expect "git commit failure names the rule and key" yes \
  "$(grep -qF ".claude/rules/globs.md:2: front matter key 'globs'" <<<"$err" && echo yes)"
git -C "$REPO" rm -q --cached .claude/rules/globs.md
rm "$REPO/.claude/rules/globs.md"

git -C "$REPO" mv src/a.cs src/a.txt
err="$(git -C "$REPO" commit -q -m rename 2>&1)"
expect "git commit fails when rename breaks a rule glob" "1" "$?"
expect "git commit failure names rule and pattern" yes \
  "$(grep -qF ".claude/rules/csharp.md:1: paths glob 'src/**/*.cs' became zero-match" <<<"$err" && echo yes)"

printf -- '---\npaths:\n  - "src/**/*.txt"\n---\n\n# Text rule\n' >"$REPO/.claude/rules/csharp.md"
git -C "$REPO" add .claude/rules/csharp.md
git -C "$REPO" commit -q -m "rename and update rule" >/dev/null 2>&1
expect "updating the rule glob lets the commit through" "0" "$?"
expect "verify reports ok for both entries after install" $'ok\tindex-check\nok\tglob-check' \
  "$(node "$INSTALL" verify --repo "$REPO")"

echo "glob-check: $PASS passed, $FAIL failed"
((FAIL == 0))
