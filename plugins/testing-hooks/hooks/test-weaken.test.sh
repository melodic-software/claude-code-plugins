#!/usr/bin/env bash
# test-scope: plugins/testing-hooks/skills/audit/adapters/*.yaml

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/test-weaken.sh"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"
assert_eq() {
  if [[ "$3" == "$2" ]]; then ok "$1"; else fail "$1 (expected: $2; got: ${3:0:400})"; fi
}
assert_no_decision() {
  if jq -e '.hookSpecificOutput.permissionDecision' <<<"$2" >/dev/null 2>&1; then
    fail "$1 (got a decision: ${2:0:400})"
  else
    ok "$1"
  fi
}
assert_deny() {
  if [[ "$(jq -r '.hookSpecificOutput.permissionDecision' <<<"$2" 2>/dev/null)" == deny ]]; then
    ok "$1"
  else
    fail "$1 (got: ${2:0:400})"
  fi
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
mkdir -p "$REPO/src" "$REPO/scratch" "$REPO/legacy"
git -C "$REPO" init -q
printf 'scratch/\n' >"$REPO/.gitignore"
export CLAUDE_PLUGIN_DATA="$TMP/data"
export CLAUDE_PROJECT_DIR="$REPO"
export HOME="$TMP/home"
export CLAUDE_PLUGIN_OPTION_TEST_GUARDS_ENABLED=true

cat >"$REPO/src/sum.test.ts" <<'EOF'
import { test, expect } from 'vitest';
import { sum } from './sum';

test('adds', () => {
  expect(sum(1, 2)).toBe(3);
  expect(sum(2, 2)).toBe(4);
});

test('adds zero', () => {
  expect(sum(0, 0)).toBe(0);
});
EOF
cp "$REPO/src/sum.test.ts" "$REPO/scratch/ignored.test.ts"
cp "$REPO/src/sum.test.ts" "$REPO/legacy/old.test.ts"

cat >"$REPO/src/test_calc.py" <<'EOF'
from calc import add


def test_add():
    assert add(1, 2) == 3
EOF

payload() {
  jq -cn --arg t "$1" --arg f "$2" --arg u "$3" --argjson i "$4" \
    '{hook_event_name: "PreToolUse", tool_name: $t, session_id: "s1", tool_use_id: $u,
      tool_input: ({file_path: $f} + $i)}'
}
edit_input() {
  jq -cn --arg o "$1" --arg n "$2" '{old_string: $o, new_string: $n, replace_all: false}'
}
N=0
run() {
  N=$((N + 1))
  local tool="$1" file="$2" input="$3" p
  shift 3
  p="$(payload "$tool" "$file" "call-$N" "$input")"
  out="$(env "$@" bash "$HOOK" <<<"$p" 2>/dev/null)"
  rc=$?
}
block_on() {
  mkdir -p "$REPO/docs/conventions"
  printf 'rules:\n  test-weaken-block: error\n' >"$REPO/docs/conventions/testing.yaml"
}
block_off() { rm -f "$REPO/docs/conventions/testing.yaml"; }

DROP_EXPECT="$(edit_input $'  expect(sum(1, 2)).toBe(3);\n  expect(sum(2, 2)).toBe(4);' '  expect(sum(1, 2)).toBe(3);')"
ADD_SKIP="$(edit_input "test('adds zero', () => {" "test.skip('adds zero', () => {")"
ADD_SKIP_MARKED="$(edit_input "test('adds zero', () => {" \
  $'// test-change: sum(0, 0) is flaky upstream, tracked in #12\ntest.skip(\'adds zero\', () => {')"

p="$(payload Edit "$REPO/src/sum.test.ts" call-gate "$DROP_EXPECT")"
out="$(CLAUDE_PLUGIN_OPTION_TEST_GUARDS_ENABLED='' node "$HOOK_DIR/exec-bash.mjs" \
  --require-true TEST_GUARDS_ENABLED "$HOOK" <<<"$p" 2>&1)"
assert_empty "option unset: no output" "$out"

run Edit "$REPO/src/sum.test.ts" "$DROP_EXPECT"
if [[ $rc -eq 0 ]]; then ok "(a) exits 0"; else fail "(a) exit $rc"; fi
assert_contains "(a) goes back through additionalContext" "$out" '"additionalContext"'
assert_contains "(a) names the removed assertion" "$out" "expect(sum(2, 2)).toBe(4);"
assert_not_contains "(a) uses no deny-style preamble" "$out" "Before you continue"
assert_contains "(a) an unmarked edit gets the next-step line" "$out" "otherwise restore the tests and fix the code, not the test."
assert_no_decision "(a) no permissionDecision field while advisory" "$out"
if jq -e . <<<"$out" >/dev/null 2>&1; then ok "(a) one JSON document"; else fail "(a) not JSON: $out"; fi

run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP"
assert_contains "advisory: an added skip is named" "$out" "test.skip('adds zero'"
assert_contains "advisory: named as a skip" "$out" "skip"
assert_not_contains "advisory: it -> it.skip is not also called a removed test block" "$out" "removed 1 test block"
assert_no_decision "advisory: an added skip carries no decision" "$out"

printf "import { describe, it, expect } from 'vitest';\n\ndescribe('sum', () => {\n  it('adds', () => {\n    expect(1 + 1).toBe(2);\n  });\n});\n" >"$REPO/src/suite.test.ts"
run Edit "$REPO/src/suite.test.ts" "$(edit_input "describe('sum', () => {" "describe.skip('sum', () => {")"
assert_contains "suite skip: describe.skip is named as an added skip" "$out" "added 1 skip marker(s)"
printf "import { test, expect } from '@playwright/test';\n\ntest.describe('home', () => {\n  test('loads', async ({ page }) => {\n    await expect(page).toHaveTitle('Home');\n  });\n});\n" >"$REPO/src/home.spec.ts"
run Edit "$REPO/src/home.spec.ts" "$(edit_input "test.describe('home', () => {" "test.describe.skip('home', () => {")"
assert_contains "suite skip: test.describe.skip is named as an added skip" "$out" "added 1 skip marker(s)"

block_on
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP"
assert_deny "(b) block rule on: an added skip is denied" "$out"
reason="$(jq -r '.hookSpecificOutput.permissionDecisionReason' <<<"$out")"
deny_tail="Denied: rules.test-weaken-block is error. If the change is deliberate, retry the edit with a test-change: <reason> comment naming why the test goes; otherwise fix the code, not the test."
if [[ "$reason" == "testing: sum.test.ts: this Edit weakens its tests:"$'\n'*$'\n'"$deny_tail" ]]; then
  ok "(b) the deny reason is the lead, the change, then the short directive"
else
  fail "(b) the deny reason is the lead, the change, then the short directive (got: $reason)"
fi
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP_MARKED"
assert_no_decision "(b) the marked edit has no decision" "$out"
assert_contains "(b) the marked edit still gets context" "$out" '"additionalContext"'
assert_not_contains "(b) the marked edit gets no next-step line" "$out" "otherwise restore the tests and fix the code, not the test."

run Edit "$REPO/src/sum.test.ts" "$DROP_EXPECT"
assert_no_decision "block rule on: a removed assertion is not denied" "$out"
assert_contains "block rule on: a removed assertion still gets context" "$out" "expect(sum(2, 2)).toBe(4);"
run Edit "$REPO/src/sum.test.ts" "$(edit_input '  expect(sum(1, 2)).toBe(3);' '  expect(sum(1, 2)).toBe(4);')"
assert_contains "a changed expected literal is named" "$out" "from 3 to 4"
assert_no_decision "block rule on: a changed literal is not denied" "$out"
printf 'package sum\n\nimport "testing"\n\nfunc TestSum(t *testing.T) {\n\tgot := Sum(1, 2)\n\tif got != 3 {\n\t\tt.Errorf("got %%d", got)\n\t}\n}\n' >"$REPO/src/sum_test.go"
run Edit "$REPO/src/sum_test.go" "$(edit_input $'\tif got != 3 {' $'\tif got != 4 {')"
assert_contains "go-testing: a changed literal in an if comparison is named" "$out" "of got from 3 to 4"
# shellcheck disable=SC2016 # bats text, not expansions
printf '#!/usr/bin/env bats\n\n@test "sum" {\n  run ./sum 1 2\n  [ "$output" = "3" ]\n}\n' >"$REPO/src/sum.bats"
# shellcheck disable=SC2016 # bats text, not expansions
run Edit "$REPO/src/sum.bats" "$(edit_input '  [ "$output" = "3" ]' '  [ "$output" = "4" ]')"
assert_contains "bash-bats: a changed literal in a [ ] comparison is named" "$out" 'from \"3\" to \"4\"'
run Edit "$REPO/src/sum_test.go" "$(edit_input $'\tif got != 3 {' $'\tif got != 3 && ok {')"
assert_not_contains "go-testing: a compound condition is not read as a changed literal" "$out" "changed the expected"
old7="" new7=""
for k in 1 2 3 4 5 6 7; do
  old7+="  expect(sum($k, 0)).toBe($k);"$'\n'
  new7+="  expect(sum($k, 0)).toBe($((k + 10)));"$'\n'
done
printf "import { test, expect } from 'vitest';\n\ntest('ids', () => {\n%s});\n" "$old7" >"$REPO/src/seven.test.ts"
run Edit "$REPO/src/seven.test.ts" "$(edit_input "$old7" "$new7")"
ctx7="$(jq -r '.hookSpecificOutput.additionalContext' <<<"$out")"
if [[ "$(grep -c '^- changed the expected value of ' <<<"$ctx7")" == 5 ]]; then ok "changed literals: five named"; else fail "changed literals: five named (got: $ctx7)"; fi
assert_contains "changed literals: the rest elided" "$ctx7" $'\n- ...'
assert_not_contains "changed literals: the sixth is not named" "$ctx7" "sum(6, 0)"

run Write "$REPO/src/sum.test.ts" "$(jq -cn --arg c "$(sed '/^test(.adds zero/,$d' "$REPO/src/sum.test.ts")" '{content: $c}')"
assert_deny "block rule on: a Write that drops a test block is denied" "$out"
assert_contains "the deny reason names the removed test block" "$out" "adds zero"

cat >"$TMP/broken.sh" <<'EOF'
#!/usr/bin/env bash
exit 3
EOF
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/broken.sh"
if [[ $rc -eq 0 ]]; then ok "(c) scanner error exits 0"; else fail "(c) exit $rc"; fi
assert_no_decision "(c) scanner error: no decision" "$out"
assert_contains "(c) logs the error" "$(cat "$CLAUDE_PLUGIN_DATA/test-weaken.log" 2>/dev/null)" "scanner exited 3"

mkdir -p "$TMP/shim"
cat >"$TMP/shim/awk" <<EOF
#!/usr/bin/env bash
[[ "\$*" == *test-weaken-report.awk* ]] && exit 2
exec "$(command -v awk)" "\$@"
EOF
chmod +x "$TMP/shim/awk"
run Edit "$REPO/src/sum.test.ts" "$DROP_EXPECT" PATH="$TMP/shim:$PATH"
assert_no_decision "(c) unreadable report: no decision" "$out"
assert_contains "(c) logs the unreadable report" "$(cat "$CLAUDE_PLUGIN_DATA/test-weaken.log" 2>/dev/null)" "cannot read the scanner's report"

cat >"$TMP/hang.sh" <<'EOF'
#!/usr/bin/env bash
sleep 30
EOF
began=$SECONDS
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/hang.sh" TEST_WEAKEN_TIMEOUT=1
if [[ $rc -eq 0 ]]; then ok "(d) timeout exits 0"; else fail "(d) exit $rc"; fi
if ((SECONDS - began < 5)); then ok "(d) returns before the hooks.json timeout"; else fail "(d) took $((SECONDS - began))s"; fi
assert_no_decision "(d) timeout: no decision" "$out"
assert_contains "(d) logs the timeout" "$(cat "$CLAUDE_PLUGIN_DATA/test-weaken.log" 2>/dev/null)" "timed out"
cat >"$TMP/spawn.sh" <<EOF
#!/usr/bin/env bash
sleep 30 &
echo \$! >"$TMP/child.pid"
wait
EOF
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/spawn.sh" TEST_WEAKEN_TIMEOUT=1
sleep 0.2
if kill -0 "$(cat "$TMP/child.pid")" 2>/dev/null; then
  kill "$(cat "$TMP/child.pid")"
  fail "(d) a child the scanner spawned outlives the timeout"
else
  ok "(d) the timeout kills the scanner's children"
fi
printf '#!/usr/bin/env bash\nsleep 30\nexit 0\n' >"$TMP/survive.sh"
: >"$CLAUDE_PLUGIN_DATA/test-weaken.log"
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/survive.sh" TEST_WEAKEN_TIMEOUT=1
assert_no_decision "(d) a scanner that exits 0 after the timeout: no decision" "$out"
assert_contains "(d) and it logs the timeout" "$(cat "$CLAUDE_PLUGIN_DATA/test-weaken.log" 2>/dev/null)" "timed out"

mkdir -p "$TMP/tmpdir"
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/broken.sh" \
  CLAUDE_PLUGIN_DATA= TMPDIR="$TMP/tmpdir" XDG_STATE_HOME="$TMP/state"
assert_empty "(d) no CLAUDE_PLUGIN_DATA writes nothing under TMPDIR" "$(ls -A "$TMP/tmpdir")"
assert_contains "(d) and logs under XDG_STATE_HOME" "$(cat "$TMP/state/claude-testing/test-weaken.log" 2>/dev/null)" "scanner exited 3"
CACHED="$HOME/.claude/plugins/cache/acme.co/testing-hooks/1.0.0"
mkdir -p "$CACHED/hooks"
cat >"$CACHED/hooks/data-dir.sh" <<EOF
HOOK_DIR="$CACHED/hooks"
source "$HOOK_DIR/scanner-run.sh"
testing::data_dir
printf '%s' "\$DATA"
EOF
data_dir="$(CLAUDE_PLUGIN_DATA='' bash "$CACHED/hooks/data-dir.sh")"
if [[ "$data_dir" == "$HOME/.claude/plugins/data/testing-hooks-acme-co" ]]; then
  ok "(d) a cached install without CLAUDE_PLUGIN_DATA uses its own data directory"
else
  fail "(d) a cached install without CLAUDE_PLUGIN_DATA uses its own data directory (got: $data_dir)"
fi
block_off

run Edit "$REPO/src/sum.test.ts" "$(edit_input '});' $'});\n\ntest(\'adds more\', () => {\n  expect(sum(3, 3)).toBe(6);\n});')"
assert_empty "a pure addition is silent" "$out"

run Write "$REPO/src/new.test.ts" '{"content":"test(\"x\", () => {});"}'
assert_empty "a Write that creates a file is silent" "$out"

printf '#!/usr/bin/env bash\nrm -f "%s"\nprintf "1\\ttest\\t1\\tgone\\n"\n' "$REPO/src/gone.test.ts" >"$TMP/report.sh"
printf '#!/usr/bin/env bash\nrm -f "%s"\nprintf "rule\\ttest-weaken-block\\terror\\n1\\ttest\\t1\\tgone\\n"\n' \
  "$REPO/src/gone.test.ts" >"$TMP/report-block.sh"
: >"$REPO/src/gone.test.ts"
run Write "$REPO/src/gone.test.ts" '{"content":"test(\"x\", () => {});"}' TEST_WEAKEN_SCANNER="$TMP/report.sh"
assert_contains "a Write whose old file is gone counts its markers as zero" "$out" "otherwise restore the tests and fix the code, not the test."
: >"$REPO/src/gone.test.ts"
run Write "$REPO/src/gone.test.ts" '{"content":"test(\"x\", () => {});"}' TEST_WEAKEN_SCANNER="$TMP/report-block.sh"
assert_deny "a blocking report on a Write whose old file is gone is denied" "$out"

run Edit "$REPO/scratch/ignored.test.ts" "$DROP_EXPECT"
assert_empty "a gitignored path is silent" "$out"
CONV="$REPO/docs/conventions"
mkdir -p "$CONV" "$REPO/.claude"
printf "paths:\n  exclude: ['legacy/**']\n" >"$CONV/testing.yaml"
run Edit "$REPO/legacy/old.test.ts" "$DROP_EXPECT"
assert_empty "a paths.exclude path is silent" "$out"
block_off

BLOCK=$'rules:\n  test-weaken-block: error'
WARN=$'rules:\n  test-weaken-block: warn'
for f in "$CONV/testing.yaml" "$CONV/testing.local.yaml"; do
  printf '%s\n' "$BLOCK" >"$f"
  run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP"
  assert_deny "block rule in ${f#"$REPO/"} alone: an added skip is denied" "$out"
  rm -f "$f"
done
for f in "$REPO/.claude/testing.yaml" "$REPO/.claude/testing.local.yaml"; do
  printf '%s\n' "$BLOCK" >"$f"
  run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP"
  assert_no_decision "retired ${f#"$REPO/"} alone is ignored" "$out"
  rm -f "$f"
done
for pair in testing.yaml testing.local.yaml; do
  printf '%s\n' "$WARN" >"$CONV/$pair"
  printf '%s\n' "$BLOCK" >"$REPO/.claude/$pair"
  run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP"
  assert_no_decision "$pair at warn in docs/conventions beside error in .claude: the new file wins" "$out"
  assert_contains "and the added skip is still named" "$out" "test.skip('adds zero'"
  rm -f "$CONV/$pair" "$REPO/.claude/$pair"
done
rm -rf "$REPO/docs" "$REPO/.claude"

run Edit "$REPO/src/sum.test.ts" "$(edit_input $'const s = `abc\n  expect(sum(2, 2)).toBe(4);' 'const s = `abc')"
assert_empty "an unjudgeable fragment is silent" "$out"

run Edit "$REPO/src/test_calc.py" "$(edit_input 'def test_add():' $'@pytest.mark.skip\ndef test_add():')"
assert_contains "pytest: an added skip decorator is named" "$out" "@pytest.mark.skip"

p="$(payload Edit "$REPO/src/sum.test.ts" dup-call "$DROP_EXPECT")"
first="$(bash "$HOOK" <<<"$p" 2>/dev/null)"
second="$(bash "$HOOK" <<<"$p" 2>/dev/null)"
assert_contains "dedup: the first run for a tool_use_id reports" "$first" "expect(sum(2, 2))"
assert_empty "dedup: a second run for the same tool_use_id is silent" "$second"

PRUNE_DATA="$TMP/data-prune"
mkdir -p "$PRUNE_DATA/marks"
: >"$PRUNE_DATA/marks/weaken-stale-call"
: >"$PRUNE_DATA/marks/weaken-recent-call"
touch -t 202001010000 "$PRUNE_DATA/marks/weaken-stale-call"
run Edit "$REPO/src/sum.test.ts" "$DROP_EXPECT" CLAUDE_PLUGIN_DATA="$PRUNE_DATA"
assert_eq "marks: the day's first run prunes a mark older than 7 days" "gone" \
  "$([[ -e "$PRUNE_DATA/marks/weaken-stale-call" ]] && echo kept || echo gone)"
assert_eq "marks: and keeps a recent mark" "kept" \
  "$([[ -e "$PRUNE_DATA/marks/weaken-recent-call" ]] && echo kept || echo gone)"
: >"$PRUNE_DATA/marks/weaken-late-call"
touch -t 202001010000 "$PRUNE_DATA/marks/weaken-late-call"
day_before="$(date +%Y%m%d)"
stamped_today=0
[[ -e "$PRUNE_DATA/marks/.pruned-$day_before" ]] && stamped_today=1
run Edit "$REPO/src/sum.test.ts" "$DROP_EXPECT" CLAUDE_PLUGIN_DATA="$PRUNE_DATA"
if ((stamped_today)) && [[ "$(date +%Y%m%d)" == "$day_before" ]]; then
  assert_eq "marks: a later run the same day does not scan the marks again" "kept" \
    "$([[ -e "$PRUNE_DATA/marks/weaken-late-call" ]] && echo kept || echo gone)"
else
  printf 'SKIP: marks: the second run crossed midnight, so it was a new day\n'
fi

ROTATE_DATA="$TMP/data-rotate"
mkdir -p "$ROTATE_DATA"
head -c 1048577 /dev/zero | tr '\0' 'x' >"$ROTATE_DATA/test-weaken.log"
printf 'previous generation\n' >"$ROTATE_DATA/test-weaken.log.1"
run Edit "$REPO/src/sum.test.ts" "$ADD_SKIP" TEST_WEAKEN_SCANNER="$TMP/broken.sh" CLAUDE_PLUGIN_DATA="$ROTATE_DATA"
assert_eq "log: a log over 1 MB moves to .1, replacing the older generation" "1048577" \
  "$(wc -c <"$ROTATE_DATA/test-weaken.log.1" | tr -d ' ')"
assert_contains "log: the new entry starts a fresh log" "$(cat "$ROTATE_DATA/test-weaken.log")" "scanner exited 3"
assert_not_contains "log: the fresh log holds none of the rotated content" "$(cat "$ROTATE_DATA/test-weaken.log")" "xxxxxxxx"

echo
echo "$PASS passed, $FAIL failed"
((FAIL == 0))
