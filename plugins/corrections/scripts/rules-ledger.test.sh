#!/usr/bin/env bash
# test-scope: plugins/corrections/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDE_PROJECT_DIR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LEDGER_SCRIPT="$SCRIPT_DIR/rules-ledger.mjs"
LADDER="$SCRIPT_DIR/../skills/codify/reference/enforcement-ladder.md"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

for tool in node jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "1..0 # SKIP $tool not available"
    exit 0
  fi
done

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
R="$TEST_TMPDIR/repo"
mkdir -p "$R/.claude/rules"
cat >"$R/AGENTS.md" <<'EOF'
# Project

Never import from `src/internal/` outside that folder.
Write names a reader understands without the
surrounding code.
Run tests with `npm test`.
See `.claude/rules/api.md` for the API rules.
EOF
cat >"$R/.claude/rules/api.md" <<'EOF'
Every handler returns a typed result.
EOF

cat >"$TEST_TMPDIR/good.json" <<'EOF'
{
  "inputs": [
    { "file": "AGENTS.md", "rules": 3 },
    { "file": ".claude/rules/api.md", "rules": 1 }
  ],
  "rows": [
    { "source": "AGENTS.md:3", "rule": "Never import from `src/internal/` outside that folder.",
      "disposition": "check", "rung": "architecture-test", "check": "npm run lint:boundaries",
      "old_ref": "abc123", "proof_exit": 0, "covers": ["src/app.ts importing src/internal/db"],
      "prose": "flag-delete" },
    { "source": "AGENTS.md:4", "rule": "Write names a reader understands without the surrounding code.",
      "disposition": "prose", "reason": "needs judgment" },
    { "source": "AGENTS.md:6", "rule": "Run tests with `npm test`.",
      "disposition": "delete", "reason": "package.json scripts.test states it" },
    { "source": ".claude/rules/api.md:1", "rule": "Every handler returns a typed result.",
      "disposition": "held", "reason": "unproven: no commit ever broke it, so no old ref" }
  ]
}
EOF

run() { capture_in "$R" node "$LEDGER_SCRIPT" "$@"; }
run_variant() {
  jq "$1" "$TEST_TMPDIR/good.json" >"$TEST_TMPDIR/variant.json"
  run "$TEST_TMPDIR/variant.json"
}
fails_with() {
  DETAIL="exit $RC; stderr: $ERR"
  check "$1: exits 1" test "$RC" -eq 1
  DETAIL="stderr: $ERR"
  check "$1: stderr names it" grep -qE "$2" <<<"$ERR"
}
rejects() {
  run_variant "$2"
  fails_with "$1" "$3"
}
accepts() {
  run_variant "$2"
  DETAIL="exit $RC; stderr: $ERR"
  check "$1: exits 0" test "$RC" -eq 0
}

run "$TEST_TMPDIR/good.json"
check "complete ledger: exits 0" test "$RC" -eq 0
DETAIL="out: $OUT"
check "complete ledger: tallies each file" grep -qx 'AGENTS.md: 3 rules: 1 check, 1 prose, 1 delete, 0 held' <<<"$OUT"
DETAIL="out: $OUT"
check "complete ledger: says every rule is accounted for" grep -qx 'ledger complete: 4 rules from 2 files accounted for' <<<"$OUT"

rejects "dropped rule" 'del(.rows[1])' \
  'AGENTS\.md: declares 3 rules, ledger has 2 rows'

rejects "no rule count" 'del(.inputs[1].rules)' \
  '\.claude/rules/api\.md: no rule count'
rejects "zero rules, no reason" '.inputs[1].rules = 0 | del(.rows[3])' \
  '\.claude/rules/api\.md: declares 0 rules with no reason'
accepts "zero rules with a reason" '.inputs[1].rules = 0 | .inputs[1].reason = "only a pointer" | del(.rows[3])'

rejects "row from a file not read" '.rows[1].source = "README.md:1"' \
  'README\.md:1: not one of the input files'
rejects "source without a line" '.rows[1].source = "AGENTS.md"' \
  'AGENTS\.md: source is not <file>:<line>'

rejects "rule not at its line" '.rows[1].rule = "Use tabs."' \
  'AGENTS\.md:4: rule text not found at that line'
rejects "rule at the wrong line" '.rows[1].source = "AGENTS.md:6"' \
  'AGENTS\.md:6: rule text not found at that line'

rejects "unknown disposition" '.rows[1].disposition = "maybe"' \
  'AGENTS\.md:4: disposition "maybe" is not check, prose, delete or held'
rejects "missing disposition" 'del(.rows[1].disposition)' \
  'AGENTS\.md:4: disposition (missing|"undefined")'

rejects "check without rung" 'del(.rows[0].rung)' \
  'AGENTS\.md:3: check row has no rung'
rejects "check on a guidance rung" '.rows[0].rung = "instruction"' \
  'AGENTS\.md:3: rung "instruction" is not a checking rung'
rejects "check under an old rung id" '.rows[0].rung = "semgrep-rule"' \
  'rung "semgrep-rule" is an old id: write "syntax-pattern-rule"'
rejects "check whose proof did not hold" '.rows[0].proof_exit = 1' \
  'AGENTS\.md:3: proof exit 1, not 0: an unproven check is held'
rejects "check with no proof" 'del(.rows[0].proof_exit) | del(.rows[0].old_ref)' \
  'AGENTS\.md:3: check row has no old_ref'
rejects "check with no known cases" '.rows[0].covers = []' \
  'AGENTS\.md:3: check row lists no known cases it covers'
rejects "check with prose left beside it" 'del(.rows[0].prose)' \
  'AGENTS\.md:3: check row does not flag its prose for deletion'

accepts "check proven by a plant" 'del(.rows[0].old_ref) | .rows[0].plant = ".work/codify/x/plant-1.patch"'
rejects "check with an old ref and a plant" '.rows[0].plant = ".work/codify/x/plant-1.patch"' \
  'AGENTS\.md:3: check row has both old_ref and plant'

accepts "formatter and lint labels" '.rows[0].rung = "formatter" | .rows[0].style = "formatter" | .rows[1].style = "lint"'
rejects "formatter rung without its label" '.rows[0].rung = "formatter"' \
  'AGENTS\.md:3: formatter rung row needs style "formatter"'
rejects "formatter label on a lint rung" '.rows[0].style = "formatter"' \
  'AGENTS\.md:3: style "formatter" needs the formatter rung'
rejects "unknown style label" '.rows[3].style = "pretty"' \
  'api\.md:1: style "pretty" is not formatter or lint'

for i in 1 2 3; do
  rejects "row $i without a reason" "del(.rows[$i].reason)" 'row has no reason'
done

rejects "rule listed twice" '.rows += [.rows[1]] | .inputs[0].rules = 4' \
  'AGENTS\.md:4: listed twice'

printf 'Use descriptive names.\nNever log secrets.\n' >"$R/TWO.md"
cat >"$TEST_TMPDIR/standin.json" <<'EOF'
{
  "inputs": [{ "file": "TWO.md", "rules": 2 }],
  "rows": [
    { "source": "TWO.md:1", "rule": "Never log secrets.", "disposition": "prose", "reason": "x" },
    { "source": "TWO.md:2", "rule": "Never log secrets.", "disposition": "prose", "reason": "x" }
  ]
}
EOF
run "$TEST_TMPDIR/standin.json"
fails_with "quote from the next line" 'TWO\.md:1: rule text not found at that line'

run
DETAIL="exit $RC; stderr: $ERR"
check "no argument: exits 2" test "$RC" -eq 2
run "$TEST_TMPDIR/missing.json"
DETAIL="exit $RC; stderr: $ERR"
check "missing ledger: exits 2" test "$RC" -eq 2
printf 'not json' >"$TEST_TMPDIR/bad.json"
run "$TEST_TMPDIR/bad.json"
DETAIL="exit $RC; stderr: $ERR"
check "ledger that is not JSON: exits 2" test "$RC" -eq 2

for id in $(node "$LEDGER_SCRIPT" --list-rungs); do
  DETAIL="rung $id"
  check "rung $id is in the ladder" grep -q "\`$id\`" "$LADDER"
done

finish_tap
