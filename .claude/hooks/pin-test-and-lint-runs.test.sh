#!/usr/bin/env bash
# test-scope: .claude/hooks/pin-test-and-lint-runs.sh .claude/settings.json
# shellcheck disable=SC2016 # fixtures are literal command text the hook must parse
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hook="$here/pin-test-and-lint-runs.sh"
failed=0

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
proj="$tmp/proj" other="$tmp/other"
git -c init.defaultBranch=main init -q "$proj"
git -c init.defaultBranch=main init -q "$other"
git -C "$proj" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
git -C "$proj" worktree add -q --detach "$tmp/proj-wt"
mkdir -p "$proj/scripts" "$other/sub"
touch "$proj/scripts/a.py" "$other/a.py" "$other/sub/b.py"

# check WANT COMMAND [CWD]: the fixture repo $proj stands in for this repository.
check() {
  local want="$1" cmd="$2" cwd="${3-}" rc
  jq -n --arg c "$cmd" --arg d "$cwd" '{tool_name: "Bash", tool_input: {command: $c}} + if $d == "" then {} else {cwd: $d} end' |
    env HOME="$tmp" CLAUDE_PROJECT_DIR="$proj" bash "$hook" >/dev/null 2>&1
  rc=$?
  if [[ "$rc" == "$want" ]]; then
    printf 'PASS: exit %s: %s%s\n' "$rc" "$cmd" "${cwd:+ (cwd $cwd)}"
  else
    printf 'FAIL: expected exit %s, got %s: %s%s\n' "$want" "$rc" "$cmd" "${cwd:+ (cwd $cwd)}"
    failed=1
  fi
}

check 2 'node --test-coverage-functions=0 --test-concurrency=0 --test-isolation=process .github/scripts'
check 2 'node --test --test-concurrency 0 lib/'
check 2 'node --test --test-concurrency=12 .github/scripts/pr-verify/'
check 2 'node --test .github/scripts/pr-verify/'
check 2 'npm ci && node --test'
check 0 'node --test --test-concurrency=4 .github/scripts/pr-verify/'
check 0 'node --test --test-concurrency=1'
check 0 'node --test .github/scripts/pr-verify/workflow.test.mjs'
check 0 'node --test -- lib/write-snapshot.test.mjs'
check 0 'node scripts/check.mjs --tests'
check 0 'git -C /tmp/x log --oneline -3'
check 2 'node --test --test-concurrency=4 one.test.mjs && node --test .github/scripts/'
check 2 'node scripts/check.mjs && node --test .github/scripts/'
check 2 '(cd lib && node --test)'
check 0 "printf '%s\n' '--test-concurrency=0'"
check 0 'grep -rn -- --test-concurrency=12 .claude/hooks'
check 0 'npm test --prefix .github/scripts/pr-verify'
check 0 'node scripts/node-test.mjs .github/scripts/pr-verify/'
check 0 'node ../../../scripts/node-test.mjs --test-concurrency=4'
check 0 'node --test --test-concurrency=3 .github/scripts/pr-verify/'
check 0 'git commit -m "docs: run \`node --test lib/\` first"'
check 0 "echo 'x; node --test lib/'"
check 0 $'gh pr create --body "$(cat <<\'EOF\'\n## Verification\n- `node --test .github/scripts/pr-verify/`\nEOF\n)"'
check 0 $'gh pr create --body "$(cat <<\'EOF\'\nnode --test lib/\nEOF)"'
check 0 $'cat > notes.md <<\'EOF\'\nnode --test dir/\nEOF'
check 0 "node --test 'my dir/a.test.mjs'"
check 2 'echo "$(node --test lib/)"'
check 2 'out=`node --test lib/`'
check 2 $'cat > notes.md <<EOF\nnote\nEOF\nnode --test lib/'
check 2 $'jq -r .x <<<"$json"\nnode --test .github/scripts/'
check 2 $'cat <<<x\nnode --test lib/'

check 2 'ruff check scripts/'
check 2 'ruff format --check .'
check 2 '.work/venv/bin/ruff check x.py'
check 2 'uvx ruff==0.9.0 check .'
check 2 'uv run ruff check .'
check 2 'python3 -m ruff check .'
check 2 'cd plugins/x && ruff check .'
check 2 'echo "$(ruff check .)"'
check 0 'bash scripts/run-ruff.sh check scripts/'
check 0 'scripts/run-ruff.sh format --check .'
check 0 'grep -rn ruff .github/requirements-ci.txt'
check 0 'git commit -m "fix: ruff check findings"'
check 0 "echo 'x; ruff check .'"
check 0 'ruffle --help'

check 2 'pytest scripts/tests/test_x.py'
check 2 'pytest -k name scripts/tests'
check 2 'python3 -m pytest scripts/tests/test_x.py'
check 2 'python -m pytest -q'
check 2 'uv run pytest scripts/tests'
check 2 'uvx pytest scripts/tests'
check 2 'py.test scripts/tests'
check 2 'cd scripts && pytest tests/test_x.py'
check 0 'bash scripts/run-test-file.sh scripts/tests/test_x.py'
check 0 '.work/venv/bin/python -m pytest -k name scripts/tests/test_x.py'
check 0 '.work/venv/bin/pytest scripts/tests/test_x.py'
check 0 'grep -rn pytest scripts/lib/pytest-python.sh'
check 0 'git commit -m "test: run pytest via the wrapper"'
check 0 'pytest-watch --help'

check 2 'uvx ruff@0.9.0 check .'
check 2 'uv tool run ruff check .'
check 2 'pipx run ruff check .'
check 2 'if ruff check .; then echo ok; fi'
check 2 'uv run python -m pytest scripts/tests'
check 2 'python3 -I -m pytest scripts/tests'
check 2 'timeout 600 pytest scripts/tests'
check 2 'uv tool run pytest scripts/tests'
check 2 $'echo start\npytest scripts/tests  # a comment'
check 0 'bash scripts/run-test-file.sh x.py  # the wrapper; pytest alone misses the venv'
check 0 'echo "$#"; bash scripts/run-ruff.sh check .'
check 0 '# ruff check .'
check 2 '"node" --test --test-concurrency=12 .github/scripts/'
check 2 "'ruff' check ."
check 2 '"pytest" scripts/tests'
check 0 "gh pr create --body \"$(printf 'run pytest here; %.0s' {1..3000})\""

check 0 "ruff check $other/a.py" "$proj"
check 0 "ruff check ." "$other"
check 0 "ruff format --check sub/b.py" "$other"
check 0 "ruff check --select E501 $other/a.py $other/sub" "$proj"
check 0 "uvx ruff==0.9.0 check $other/*.py" "$proj"
check 0 "ruff check ~/other/a.py" "$proj"
check 0 "ruff check $other/a.py > $proj/out.txt" "$proj"
check 0 "ruff check --exclude=*.pyi $other" "$proj"
check 0 "pytest $other/sub" "$proj"
check 0 "python3 -m pytest -k name sub" "$other"
check 2 "ruff check $proj/scripts/a.py" "$other"
check 2 "ruff check" "$proj"
check 2 "ruff check --fix" "$proj/scripts"
check 2 "ruff check $other/a.py $proj/scripts/a.py" "$other"
check 2 "ruff check $other/a.py scripts/a.py" "$proj"
check 2 "ruff check $other/a.py *.py" "$proj/scripts"
check 2 "ruff check $tmp/proj-wt" "$other"
check 2 "ruff check scripts" "$tmp/proj-wt"
check 2 "ruff check $tmp" "$other"
check 2 "ruff check $tmp/*" "$other"
check 2 "ruff check $other/../proj/scripts/a.py" "$other"
check 2 "ruff check ~/proj" "$other"
check 2 "ruff check --config=$proj/ruff.toml $other/a.py" "$other"
check 2 "ruff check --config $proj/ruff.toml $other/a.py" "$other"
check 2 "cd $other && ruff check ." "$proj"
check 2 'ruff check "$TARGET"' "$other"
check 2 'ruff check $(git ls-files)' "$other"
check 2 'ruff check `git ls-files`' "$other"
check 2 "ruff check $other/a.py" "$tmp/missing"
check 2 "python3 -m pytest $proj/scripts" "$other"
check 2 "pytest -k name" "$proj"
check 2 "node --test sub/" "$other"

if jq -n --arg c "ruff check $other/a.py" --arg d "$proj" '{tool_name: "Bash", cwd: $d, tool_input: {command: $c}}' |
  env -u CLAUDE_PROJECT_DIR bash "$hook" >/dev/null 2>&1; then
  echo "FAIL: expected exit 2 with no CLAUDE_PROJECT_DIR: ruff check $other/a.py"
  failed=1
else
  echo "PASS: exit 2 with no CLAUDE_PROJECT_DIR: ruff check $other/a.py"
fi

if jq -e '[.hooks.PreToolUse[]? | select(.matcher == "Bash") | .hooks[].command] | any(test("pin-test-and-lint-runs.sh"))' \
  "$here/../settings.json" >/dev/null; then
  echo "PASS: settings.json runs the hook on Bash"
else
  echo "FAIL: settings.json does not run the hook on Bash"
  failed=1
fi

exit "$failed"
