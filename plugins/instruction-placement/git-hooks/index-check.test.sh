#!/usr/bin/env bash
# test-scope: plugins/instruction-placement/git-hooks/entries.json plugins/instruction-placement/git-hooks/glob-check.sh plugins/instruction-placement/scripts/render-index.sh plugins/instruction-placement/scripts/check-rule-globs.sh plugins/instruction-placement/scripts/glob-tools.sh plugins/instruction-placement/scripts/lib/discover.sh plugins/instruction-placement/lib/git-hooks/check-lib.sh plugins/instruction-placement/lib/git-hooks/install.mjs plugins/instruction-placement/.claude-plugin/plugin.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDECODE AI_AGENT

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/index-check.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
RENDER="$PLUGIN/scripts/render-index.sh"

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

BEGIN='<!-- BEGIN GENERATED: instruction-placement rules index -->'
END='<!-- END GENERATED: instruction-placement rules index -->'

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  mkdir -p "$REPO/src"
  printf 'class X {}\n' >"$REPO/src/a.cs"
  {
    printf '# Project\n\n'
    if [[ "${1:-}" != noblock ]]; then
      printf '%s\n\nNo path-scoped rules or nested instruction files are present in this repository.\n\n%s\n' "$BEGIN" "$END"
    fi
  } >"$REPO/AGENTS.md"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}

add_rule() {
  mkdir -p "$1/.claude/rules"
  printf -- '---\npaths:\n  - "**/*.cs"\n---\n\n# C# rule\n' >"$1/.claude/rules/${2:-csharp}.md"
}

check() {
  local repo="$1" out rc
  shift
  out="$(cd "$repo" && bash "$CHECK" "$@" 2>"$WORK/stderr")"
  rc=$?
  printf '%s|%s|%s' "$rc" "$out" "$(cat "$WORK/stderr")"
}

rc_of() { printf '%s' "${1%%|*}"; }
err_of() {
  local rest="${1#*|}"
  printf '%s' "${rest#*|}"
}

new_repo
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
got="$(check "$REPO")"
expect "a staged rule the index does not list fails" 1 "$(rc_of "$got")"
expect "the failure names the index file and line" yes \
  "$(grep -qF 'AGENTS.md:1: the rules index no longer matches .claude/rules/.' < <(err_of "$got") && echo yes)"
expect "the failure carries the regenerate command for this repository" yes \
  "$(grep -qF "write --file \"$REPO/AGENTS.md\" --root \"$REPO\"" < <(err_of "$got") && echo yes)"
# shellcheck disable=SC2016 # backticks are the row's markdown code spans
expect "the failure names the row to add" yes \
  "$(grep -qF 'ADD	| `.claude/rules/csharp.md` | `**/*.cs` | C# rule |' "$WORK/stderr" && echo yes)"
expect "and not the renderer's own fix line, which names the scratch tree" no \
  "$(grep -q '^FIX' "$WORK/stderr" && echo yes || echo no)"

bash "$RENDER" write --file "$REPO/AGENTS.md" --root "$REPO" >/dev/null
git -C "$REPO" add AGENTS.md
expect "after the index is regenerated and staged the check passes silently" "0||" "$(check "$REPO")"

new_repo
add_rule "$REPO"
printf 'x\n' >"$REPO/src/b.cs"
git -C "$REPO" add src/b.cs
expect "a commit touching neither a rules file nor the index does no work, even with a stale index" "0||" "$(check "$REPO")"
mkdir -p "$WORK/gitlog"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/git.log"\nexec "%s" "$@"\n' "$WORK" "$(command -v git)" >"$WORK/gitlog/git"
chmod +x "$WORK/gitlog/git"
: >"$WORK/git.log"
(cd "$REPO" && PATH="$WORK/gitlog:$PATH" bash "$CHECK" >/dev/null 2>&1)
expect "a commit touching neither a rules file nor the index copies no instruction file out of the index" no \
  "$(grep -q checkout-index "$WORK/git.log" && echo yes || echo no)"
git -C "$REPO" add .claude/rules/csharp.md
: >"$WORK/git.log"
(cd "$REPO" && PATH="$WORK/gitlog:$PATH" bash "$CHECK" >/dev/null 2>&1)
expect "a staged rule still copies the staged instruction files to render from" yes \
  "$(grep -q checkout-index "$WORK/git.log" && echo yes || echo no)"

new_repo
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
git -C "$REPO" commit -q -m rule --no-verify
printf 'more text\n' >>"$REPO/AGENTS.md"
git -C "$REPO" add AGENTS.md
expect "a staged edit to the index file runs the check and fails on drift" 1 "$(rc_of "$(check "$REPO")")"

new_repo
add_rule "$REPO"
bash "$RENDER" write --file "$REPO/AGENTS.md" --root "$REPO" >/dev/null
git -C "$REPO" add -A
git -C "$REPO" commit -q -m rule --no-verify
git -C "$REPO" rm -q .claude/rules/csharp.md
expect "a staged deletion of a rule the index lists fails" 1 "$(rc_of "$(check "$REPO")")"

new_repo
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
bash "$RENDER" write --file "$REPO/AGENTS.md" --root "$REPO" >/dev/null
expect "a staged rule with the index regenerated but left unstaged fails: the commit holds the stale index" \
  1 "$(rc_of "$(check "$REPO")")"

new_repo
add_rule "$REPO"
bash "$RENDER" write --file "$REPO/AGENTS.md" --root "$REPO" >/dev/null
git -C "$REPO" add AGENTS.md
expect "a staged index listing a rule that is not staged fails" 1 "$(rc_of "$(check "$REPO")")"

STUB="$WORK/stub"
mkdir -p "$STUB"
cp "$CHECK" "$STUB/index-check.sh"
cp "$PLUGIN/lib/git-hooks/check-lib.sh" "$STUB/check-lib.sh"
printf '#!/usr/bin/env bash\necho "render-index.sh: boom" >&2\nexit 2\n' >"$STUB/render-index.sh"
new_repo
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
got="$(CHECK="$STUB/index-check.sh" check "$REPO")"
expect "a renderer that exits without a verdict blocks instead of passing" 1 "$(rc_of "$got")"
expect "the renderer's own error is shown" yes \
  "$(grep -qF 'render-index.sh: boom' < <(err_of "$got") && echo yes)"

new_repo noblock
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
expect "a repository with no index block is never failed" "0||" "$(check "$REPO")"

new_repo noblock
printf '@AGENTS.md\n\n%s\n\nNo path-scoped rules or nested instruction files are present in this repository.\n\n%s\n' \
  "$BEGIN" "$END" >"$REPO/CLAUDE.md"
git -C "$REPO" add CLAUDE.md
git -C "$REPO" commit -q -m claude --no-verify
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
got="$(check "$REPO")"
expect "with the block in CLAUDE.md and not AGENTS.md, a staged rule fails" 1 "$(rc_of "$got")"
expect "and the failure names CLAUDE.md, where the block lives" yes \
  "$(grep -qF 'CLAUDE.md:1: the rules index no longer matches .claude/rules/.' < <(err_of "$got") && echo yes)"
expect "--worktree also follows the block to CLAUDE.md" yes \
  "$(grep -qF 'CLAUDE.md:1:' < <(err_of "$(check "$REPO" --worktree)") && echo yes)"
bash "$RENDER" write --file "$REPO/CLAUDE.md" --root "$REPO" >/dev/null
git -C "$REPO" add CLAUDE.md
expect "after CLAUDE.md is regenerated and staged the check passes and AGENTS.md gains no block" "0||no" \
  "$(check "$REPO")$(grep -qF "$BEGIN" "$REPO/AGENTS.md" && echo yes || echo no)"

n=$((n + 1))
REPO="$WORK/r$n"
git init -q -b main "$REPO"
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
expect "a repository with no AGENTS.md or CLAUDE.md is never failed" "0||" "$(check "$REPO")"

new_repo
add_rule "$REPO"
expect "--worktree reports drift for an uncommitted, unstaged rule" 1 "$(rc_of "$(check "$REPO" --worktree)")"

new_repo
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"
status="$(node "$INSTALL" copy --scope local --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"index-check","status":"installed"},{"entry":"glob-check","status":"installed"}]' "$status"
expect "the installed copy carries the stamp on line 2" yes \
  "$(grep -qE '^# instruction-placement index-check sha256:[0-9a-f]{64}$' < <(sed -n 2p "$REPO/.git/hooks/instruction-placement/index-check.sh") && echo yes)"
expect "the renderer and its helper sit beside the installed copy" yes \
  "$([[ -f "$REPO/.git/hooks/instruction-placement/render-index.sh" && -f "$REPO/.git/hooks/instruction-placement/discover.sh" ]] && echo yes)"
add_rule "$REPO"
git -C "$REPO" add .claude/rules/csharp.md
err="$(git -C "$REPO" commit -q -m rule 2>&1)"
expect "git commit fails on a stale index" "1" "$?"
expect "the commit failure names the index file" "AGENTS.md:1:" "$(printf '%s\n' "$err" | head -1 | cut -c1-12)"
expect "the regenerate command in the failure points at the installed renderer" yes \
  "$(grep -qF "bash \"$REPO/.git/hooks/instruction-placement/render-index.sh\" write" < <(printf '%s\n' "$err") && echo yes)"
cmd="$(printf '%s\n' "$err" | sed -n 's/^.*Regenerate it: \(bash .*\), then stage.*$/\1/p' | head -1)"
(cd "$REPO" && eval "$cmd" >/dev/null 2>&1)
git -C "$REPO" add AGENTS.md
git -C "$REPO" commit -q -m rule >/dev/null 2>&1
expect "running the printed command and staging the index lets the commit through" "0" "$?"
expect "verify reports ok after the install" $'ok\tindex-check\nok\tglob-check' "$(node "$INSTALL" verify --repo "$REPO")"

echo "index-check: $PASS passed, $FAIL failed"
((FAIL == 0))
