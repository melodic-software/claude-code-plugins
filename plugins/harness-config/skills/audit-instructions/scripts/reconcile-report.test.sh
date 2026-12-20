#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit-instructions/scripts/reconcile-report.py
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$DIR/reconcile-report.py"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

CASE_NUM=0
FAILED=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2"
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], actual [$3]"; fi
}

cat >"$TMP/lane1.jsonl" <<'EOF'
{"finding_id":"fid-001","check":"I6","surface":"CLAUDE.md:10","verdict":"keep","tier":"mechanical","section":"findings"}
{"finding_id":"fid-002","check":"I10","surface":"CLAUDE.md:20","verdict":"demote","tier":"mechanical","section":"findings"}
{"finding_id":"fid-003","check":"I8","surface":"CLAUDE.md:30","verdict":"drop","tier":"behavioral","section":"findings"}
EOF

cat >"$TMP/lane2.jsonl" <<'EOF'
{"finding_id":"fid-004","check":"I15","surface":"CLAUDE.md:5","verdict":"keep","tier":"behavioral","section":"conflicts"}
EOF

cat >"$TMP/good-report.md" <<'EOF'
# Audit report

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | bare prohibition | positive rule |
| 2 | `fid-002` | I10 | CLAUDE.md:20 | info | mechanical | ANTHROPIC-DOCS | reasoning echo | remove |

## Cross-surface conflicts

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-004` | I15 | CLAUDE.md:5 | warning | behavioral | ANTHROPIC-DOCS | conflict | reconcile |
EOF

cat >"$TMP/dropped-report.md" <<'EOF'
# Audit report

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | bare prohibition | positive rule |
| 2 | `fid-004` | I15 | CLAUDE.md:5 | warning | behavioral | ANTHROPIC-DOCS | conflict | reconcile |
EOF

out="$(python3 "$SCRIPT" --extracted "$TMP/lane1.jsonl" --extracted "$TMP/lane2.jsonl" --report "$TMP/good-report.md" --json)"
rc=$?
assert_eq "complete report reconciles with exit 0" "0" "$rc"
assert_eq "script computes expected_rows=3" "3" "$(printf '%s' "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["expected_rows"])')"
assert_eq "script counts dropped_by_verifier=1" "1" "$(printf '%s' "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["dropped_by_verifier"])')"

bad_out="$(python3 "$SCRIPT" --extracted "$TMP/lane1.jsonl" --extracted "$TMP/lane2.jsonl" --report "$TMP/dropped-report.md" --json)"
bad_rc=$?
assert_eq "dropped row fails reconciliation with exit 1" "1" "$bad_rc"
assert_eq "dropped row fid-002 is named in missing_from_report" "fid-002" \
  "$(printf '%s' "$bad_out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["missing_from_report"]))')"

glob_out="$(python3 "$SCRIPT" --extracted "$TMP"/lane*.jsonl --report "$TMP/good-report.md" --json)"
glob_rc=$?
assert_eq "multi-lane glob after single --extracted reconciles with exit 0" "0" "$glob_rc"
assert_eq "multi-lane glob counts expected_rows=3" "3" "$(printf '%s' "$glob_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["expected_rows"])')"

empty_rc=0
python3 "$SCRIPT" --extracted --report "$TMP/good-report.md" >/dev/null 2>&1 || empty_rc=$?
assert_eq "--extracted followed by flag exits 2" "2" "$empty_rc"

stdin_out="$(python3 "$SCRIPT" --extracted "$TMP"/lane*.jsonl --report - --json <"$TMP/good-report.md")"
stdin_rc=$?
assert_eq "--report - reconciles complete report from stdin with exit 0" "0" "$stdin_rc"
assert_eq "--report - reports report_row_count=3" "3" "$(printf '%s' "$stdin_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["report_row_count"])')"

stdin_bad_rc=0
python3 "$SCRIPT" --extracted "$TMP"/lane*.jsonl --report - --json <"$TMP/dropped-report.md" >/dev/null || stdin_bad_rc=$?
assert_eq "--report - fails dropped report from stdin with exit 1" "1" "$stdin_bad_rc"

cat >"$TMP/unidentified.jsonl" <<'EOF'
{"finding_id":"fid-001","check":"I6","surface":"CLAUDE.md:10","verdict":"keep","tier":"mechanical","section":"findings"}
{"finding_id":"unidentified: missing line range","check":"I8","surface":"CLAUDE.md","verdict":"keep","tier":"behavioral","section":"findings"}
{"finding_id":"unidentified: missing line range","check":"I10","surface":"AGENTS.md","verdict":"keep","tier":"behavioral","section":"findings"}
EOF

cat >"$TMP/unidentified-good.md" <<'EOF'
# Audit report

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | bare prohibition | positive rule |
| 2 | `unidentified: missing line range` | I8 | CLAUDE.md | warning | behavioral | ANTHROPIC-DOCS | unanchored rule | rewrite |
| 3 | `unidentified: missing line range` | I10 | AGENTS.md | warning | behavioral | ANTHROPIC-DOCS | unanchored echo | remove |
EOF

cat >"$TMP/unidentified-one-dropped.md" <<'EOF'
# Audit report

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | bare prohibition | positive rule |
| 2 | `unidentified: missing line range` | I8 | CLAUDE.md | warning | behavioral | ANTHROPIC-DOCS | unanchored rule | rewrite |
EOF

cat >"$TMP/unidentified-swapped-dup.md" <<'EOF'
# Audit report

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|
| 1 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | bare prohibition | positive rule |
| 2 | `fid-001` | I6 | CLAUDE.md:10 | warning | mechanical | ANTHROPIC-DOCS | duplicated row | positive rule |
| 3 | `unidentified: missing line range` | I8 | CLAUDE.md | warning | behavioral | ANTHROPIC-DOCS | unanchored rule | rewrite |
EOF

unid_out="$(python3 "$SCRIPT" --extracted "$TMP/unidentified.jsonl" --report "$TMP/unidentified-good.md" --json)"
unid_rc=$?
assert_eq "repeated unidentified: <reason> rows reconcile with exit 0" "0" "$unid_rc"
assert_eq "repeated unidentified: <reason> rows count report_row_count=3" "3" \
  "$(printf '%s' "$unid_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["report_row_count"])')"

unid_drop_out="$(python3 "$SCRIPT" --extracted "$TMP/unidentified.jsonl" --report "$TMP/unidentified-one-dropped.md" --json)"
unid_drop_rc=$?
assert_eq "dropping one of two repeated unidentified rows fails with exit 1" "1" "$unid_drop_rc"
assert_eq "dropped repeated unidentified row is named in missing_from_report" "unidentified: missing line range" \
  "$(printf '%s' "$unid_drop_out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["missing_from_report"]))')"

unid_swap_out="$(python3 "$SCRIPT" --extracted "$TMP/unidentified.jsonl" --report "$TMP/unidentified-swapped-dup.md" --json)"
unid_swap_rc=$?
assert_eq "duplicated fid-001 cannot mask dropped repeated unidentified row" "1" "$unid_swap_rc"
assert_eq "swapped duplicate reports missing unidentified row" "unidentified: missing line range" \
  "$(printf '%s' "$unid_swap_out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["missing_from_report"]))')"
assert_eq "swapped duplicate reports extra fid-001" "fid-001" \
  "$(printf '%s' "$unid_swap_out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["extra_in_report"]))')"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
