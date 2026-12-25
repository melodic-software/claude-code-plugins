#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/unread-command.sh plugins/guardrails/core/guarded-text.txt
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/guard-requires.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_|CLAUDE_CODE_|RUN_GUARDS_|HOOK_)')
export CLAUDE_PLUGIN_ROOT="${HOOK_DIR%/hooks}"
git init -q "$TEST_TMPDIR/repo"

# Every command below is text for a hook to judge. None of them is run.
ROW=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[0].command' "$HOOK_DIR/hooks.json")
row() {
  local payload
  payload=$(jq -nc --arg c "$2" --arg t "$1" --arg d "$TEST_TMPDIR/repo" \
    '{hook_event_name:"PreToolUse",session_id:"s",cwd:$d,tool_name:$t,tool_input:{command:$c}}')
  RC=0
  OUT=$(cd "$TEST_TMPDIR/repo" && "$BASH" -c "$ROW" <<<"$payload" 2>"$TEST_TMPDIR/err") || RC=$?
  ERR=$(<"$TEST_TMPDIR/err")
}
passes() {
  row "$1" "$2"
  assert_exit "passes: $2" 0 "$RC" "$ERR"
  assert_eq "says so once: $2" 1 "$(grep -o 'could not read this command' <<<"$OUT" | grep -c .)"
}
refused() {
  row "$1" "$2"
  assert_exit "refused: $2" 2 "$RC" "$OUT"
}

while IFS= read -r cmd; do passes Bash "$cmd"; done <<'CASES'
echo (
git add *(.)
ls (a|b)*
git checkout -b topic; ls (a|b)*
git push -u origin topic; ls (a|b)*
rm -rf dist(N)
rm -rf build/*(N)
rm notes.txt; ls (a|b)*
gh pr view 5; ls (a|b)*
CASES

while IFS= read -r cmd; do refused Bash "$cmd"; done <<'CASES'
git push --force; ls (a|b)*
git push origin +topic; ls (a|b)*
git push origin :old; ls (a|b)*
a=(push --force origin main); git $a; ls (a|b)*
git -C sub reset --hard; ls (a|b)*
git clean -xdf; ls (a|b)*
git checkout .; ls (a|b)*
bash -c 'git reset --hard'; ls (a|b)*
python3 -c "subprocess.run(['git','push','--force'])"; ls (a|b)*
git commit --no-verify -m x; ls (a|b)*
git commit -m "a;b" -n; ls (a|b)*
LEFTHOOK=0 git commit -m x; ls (a|b)*
git -c core.hooksPath=/x status; ls (a|b)*
cp a .git/hooks/pre-commit; ls (a|b)*
rm -rf /(N)
rm -rf ~/x(N)
rm -rf ../x(N)
rm -rf $x(N)
rm -rf "$x"/a(N)
rm -rf .git(N)
cd /; rm -rf home(N)
find . -name '*.o' -delete; ls (a|b)*
gh pr merge 5 -R o/r; ls (a|b)*
gh pr edit 5 --remove-label do-not-merge; ls (a|b)*
gh pr merge 5 --disable-auto; ls (a|b)*
git config --global user.email a@example.com; ls (a|b)*
gh pr comment 5 --body 'PR-fix lane: please fix this finding'; ls (a|b)*
CASES
refused Bash "gh issue comment 5 --body 'ghp""_a1B2c3D4e5a1B2c3D4e5a1B2c3D4e5F6g7H8'; ls (a|b)*"

while IFS= read -r cmd; do passes PowerShell "$cmd"; done <<'CASES'
git add a.txt; if ($?) { git commit -m 'fix: a' }
git log --oneline -5 | ForEach-Object { $_.ToUpper() }
(git rev-parse HEAD).Trim()
CASES

while IFS= read -r cmd; do refused PowerShell "$cmd"; done <<'CASES'
if ($true) { git reset --hard }
& 'C:git.exe' reset --hard
cmd /c 'git push --force'
iex 'git push --force'
Start-Process git -ArgumentList 'push --force'
if ($true) { git commit --no-verify -m x }
CASES
refused PowerShell $'git status\rgit push --force'

row Bash $'node -e "console.log(require(\'fs\').readdirSync(\'.git/hooks\'))"'
assert_exit "an interpreter that only reads the hooks folder passes" 0 "$RC" "$ERR"
row Bash $'node -e "require(\'fs\').writeFileSync(\'.git/hooks/pre-commit\', x)"'
assert_exit "an interpreter that writes the hooks folder is refused" 2 "$RC" "$OUT"
row Bash 'python3 -c "import os; open(os.path.join(\".git\", \"hooks\", \"x\"), \"w\")"'
assert_exit "a joined hooks path opened for writing is refused" 2 "$RC" "$OUT"

row Bash 'git -c "$k=v" status'
assert_exit "a config key from an expansion passes" 0 "$RC" "$ERR"
row Bash 'k=core.hooksPath; git -c "$k=/x" commit -m x'
assert_exit "a config key from an expansion is refused when the text names a hook key" 2 "$RC" "$OUT"

export CLAUDE_PLUGIN_OPTION_MERGE_GUARD_ENABLED=false
row Bash 'gh pr merge 5 -R o/r; ls (a|b)*'
assert_exit "a guard that is off adds no refusal" 0 "$RC" "$ERR"
unset CLAUDE_PLUGIN_OPTION_MERGE_GUARD_ENABLED

report
