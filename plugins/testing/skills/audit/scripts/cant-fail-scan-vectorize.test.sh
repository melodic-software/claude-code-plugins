#!/usr/bin/env bash
# test-scope: plugins/testing/skills/audit/adapters/*.yaml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCAN="$SCRIPT_DIR/cant-fail-scan.sh"
TEST_TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/cant-fail-vec.XXXXXX")"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local label="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL: %s\n  want: %s\n  got:  %s\n' "$label" "$want" "$got" >&2
  fi
}

assert_contains() {
  local label="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL: %s\n  missing: %s\n  in:      %s\n' "$label" "$needle" "$hay" >&2
  fi
}

assert_not_contains() {
  local label="$1" hay="$2" needle="$3"
  if [[ "$hay" != *"$needle"* ]]; then
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL: %s\n  unexpected: %s\n' "$label" "$needle" >&2
  fi
}

init_repo() {
  local d="$1"
  mkdir -p "$d"
  git -C "$d" init -q
  git -C "$d" config user.email test@example.com
  git -C "$d" config user.name test
  git -C "$d" config commit.gpgsign false
}

commit_all() {
  local d="$1"
  git -C "$d" add -A
  git -C "$d" commit -q -m init
}

RD_REPO="$TEST_TMPDIR/rd-repo"
init_repo "$RD_REPO"
cat >"$RD_REPO/test_csv.py" <<'EOF'
import unittest

class CsvTest(unittest.TestCase):
    def test_prefix_wrapper_is_not_recomputed_derived(self):
        for cell in ("=cmd", "+1", "-2"):
            self.assertEqual(csv_safe(cell), "'" + cell)

    def test_suffix_wrapper_is_not_recomputed_derived(self):
        line = "hello"
        self.assertEqual(with_newline(line), line + "\n")

    def test_arithmetic_formula_still_fires(self):
        seconds = 45
        self.assertEqual(wait_ms(seconds), seconds * 1000)

    def test_multi_arg_concat_still_fires(self):
        a = "foo"
        b = "bar"
        self.assertEqual(join_pair(a, b), a + b)
EOF
commit_all "$RD_REPO"

rd_out="$(bash "$SCAN" --repo "$RD_REPO" --brief 2>&1)"
assert_not_contains "literal prefix concat does not fire rule-recomputed-derived" "$rd_out" "test_csv.py:6"
assert_not_contains "literal suffix concat does not fire rule-recomputed-derived" "$rd_out" "test_csv.py:10"
assert_contains "arithmetic recomputation still fires rule-recomputed-derived" "$rd_out" "[rule-recomputed-derived] test_csv.py:14"
assert_contains "two-argument concatenation still fires rule-recomputed-derived" "$rd_out" "[rule-recomputed-derived] test_csv.py:19"

ST_REPO="$TEST_TMPDIR/st-repo"
init_repo "$ST_REPO"
cat >"$ST_REPO/tool.sh" <<'EOF'
#!/usr/bin/env bash
TIMEOUT_S=35
slug=alpha-rule
EOF
cat >"$ST_REPO/tool.test.sh" <<'EOF'
#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_COPY="$(mktemp -d)"
trap 'rm -rf "$TMP_COPY"' EXIT

slugs="$(grep -ohE 'slug=[a-z-]+' "$SCRIPT_DIR/tool.sh")"
test -n "$slugs" || exit 1

sed 's/^TIMEOUT_S=35$/TIMEOUT_S=2/' "$SCRIPT_DIR/tool.sh" >"$TMP_COPY/tool.sh"
bash "$TMP_COPY/tool.sh" || exit 1

grep -q 'TIMEOUT_S=35' "$SCRIPT_DIR/tool.sh" || exit 1
grep -qo 'TIMEOUT_S=35' "$SCRIPT_DIR/tool.sh" || exit 1
sed -n 's/^TIMEOUT_S=//p' "$SCRIPT_DIR/tool.sh" >"$TMP_COPY/val.txt"
grep -q '^35$' "$TMP_COPY/val.txt" || exit 1
EOF
commit_all "$ST_REPO"

st_out="$(bash "$SCAN" --repo "$ST_REPO" --brief 2>&1)"
assert_not_contains "grep -ohE token extraction does not fire rule-source-text-read" "$st_out" "tool.test.sh:6"
assert_not_contains "sed staging redirect to temp copy does not fire rule-source-text-read" "$st_out" "tool.test.sh:9"
assert_contains "grep -q assertion on tracked source still fires rule-source-text-read" "$st_out" "[rule-source-text-read] tool.test.sh:12"
assert_contains "grep -qo assertion on tracked source still fires rule-source-text-read" "$st_out" "[rule-source-text-read] tool.test.sh:13"
assert_contains "sed -n extraction redirect to non-script file still fires rule-source-text-read" "$st_out" "[rule-source-text-read] tool.test.sh:14"

OUTSIDE="$TEST_TMPDIR/outside"
mkdir -p "$OUTSIDE"
out_repo="$(cd "$OUTSIDE" && CANT_FAIL_SCAN_ROOT="$ST_REPO" bash "$SCAN" --repo "$RD_REPO" --brief 2>&1)"
out_env="$(cd "$OUTSIDE" && CANT_FAIL_SCAN_ROOT="$RD_REPO" bash "$SCAN" --brief 2>&1)"
assert_contains "--repo takes precedence over CANT_FAIL_SCAN_ROOT" "$out_repo" "test_csv.py:14"
assert_not_contains "--repo does not scan CANT_FAIL_SCAN_ROOT" "$out_repo" "tool.test.sh"
assert_contains "--repo coverage notes --repo source" "$out_repo" "(resolved from --repo)"
assert_contains "env scan still finds same rule" "$out_env" "test_csv.py:14"

bad_rc=0
bad_err="$(bash "$SCAN" --repo "$TEST_TMPDIR/does-not-exist" 2>&1)" || bad_rc=$?
assert_eq "--repo missing dir exits 2" "2" "$bad_rc"
assert_contains "--repo missing dir names --repo" "$bad_err" "--repo does not exist"

MIX_REPO="$TEST_TMPDIR/mix-repo"
init_repo "$MIX_REPO"
cat >"$MIX_REPO/alpha.test.js" <<'EOF'
import { describe, it, expect, vi } from "vitest";

describe("mix", () => {
  it("has no assertion", () => {
    const x = 1 + 1;
  });

  it("mock only", () => {
    const fn = vi.fn();
    fn();
    expect(fn).toHaveBeenCalled();
  });

  it("clean", () => {
    expect(2 + 2).toBe(4);
  });
});
EOF
commit_all "$MIX_REPO"

json_rc=0
json_out="$(cd "$OUTSIDE" && bash "$SCAN" --repo "$MIX_REPO" --json 2>/dev/null)" || json_rc=$?
assert_eq "--json report mode exits 0" "0" "$json_rc"
json_valid_rc=0
json_valid_err="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert set(d.keys()) == {"root", "counts", "rules", "findings", "coverage"}, d.keys()
assert d["counts"] == {"gating": 1, "advisory": 1, "report-only": 0, "total": 2}, d["counts"]
assert d["coverage"]["examined"] == 1 and d["coverage"]["enumerated"] == 1 and d["coverage"]["blocks"] == 3, d["coverage"]
assert d["coverage"]["walk_errors"] == 0 and d["coverage"]["unreadable"] == 0, d["coverage"]
by_slug = {f["slug"]: f for f in d["findings"]}
assert set(by_slug.keys()) == {"zero-assertion", "mock-only-oracle"}, by_slug.keys()
assert by_slug["zero-assertion"]["severity"] == "gating" and by_slug["zero-assertion"]["rule"] == "testing/audit/rule-zero-assertion"
assert by_slug["mock-only-oracle"]["severity"] == "advisory" and by_slug["mock-only-oracle"]["tier"] == "IMPORTANT"
assert all(isinstance(f["line"], int) and f["path"] == "alpha.test.js" and f["action"] for f in d["findings"])
rules_by_slug = {r["slug"]: r for r in d["rules"]}
assert set(rules_by_slug.keys()) == {"zero-assertion", "mock-only-oracle"}, rules_by_slug
assert rules_by_slug["zero-assertion"] == {"rule": "testing/audit/rule-zero-assertion", "slug": "zero-assertion", "severity": "gating", "tier": "IMPORTANT", "count": 1}, rules_by_slug
assert rules_by_slug["mock-only-oracle"] == {"rule": "testing/audit/rule-mock-only-oracle", "slug": "mock-only-oracle", "severity": "advisory", "tier": "IMPORTANT", "count": 1}, rules_by_slug
' <<<"$json_out" 2>&1)" || json_valid_rc=$?
assert_eq "--json report schema and counts match findings" "0" "$json_valid_rc"
[[ "$json_valid_rc" -ne 0 ]] && printf '  json err: %s\n' "$json_valid_err" >&2

chk_rc=0
chk_json="$(cd "$OUTSIDE" && bash "$SCAN" --repo "$MIX_REPO" --check --json 2>/dev/null)" || chk_rc=$?
assert_eq "--check --json exits 1 on gating finding" "1" "$chk_rc"
chk_ok=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["counts"]["gating"] == 1 and d["counts"]["advisory"] == 1, d["counts"]
' <<<"$chk_json" 2>/dev/null || chk_ok=$?
assert_eq "--check --json emits gating=1 advisory=1" "0" "$chk_ok"
chk_strict_rc=0
chk_strict_json="$(cd "$OUTSIDE" && bash "$SCAN" --repo "$MIX_REPO" --check --strict --json 2>/dev/null)" || chk_strict_rc=$?
assert_eq "--check --strict --json exits 1" "1" "$chk_strict_rc"
strict_ok=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["counts"]["gating"] == 2 and d["counts"]["advisory"] == 0, d["counts"]
' <<<"$chk_strict_json" 2>/dev/null || strict_ok=$?
assert_eq "--strict --json promotes mock-only-oracle to gating" "0" "$strict_ok"

CLEAN_REPO="$TEST_TMPDIR/clean-repo"
init_repo "$CLEAN_REPO"
cat >"$CLEAN_REPO/ok.test.js" <<'EOF'
import { test, expect } from "vitest";
test("adds", () => {
  expect(1 + 2).toBe(3);
});
EOF
commit_all "$CLEAN_REPO"
clean_rc=0
clean_json="$(cd "$OUTSIDE" && bash "$SCAN" --repo "$CLEAN_REPO" --check --json 2>/dev/null)" || clean_rc=$?
assert_eq "--check --json exits 0 on clean repo" "0" "$clean_rc"
clean_ok=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["counts"]["total"] == 0 and d["findings"] == [] and d["rules"] == [] and d["coverage"]["examined"] == 1, d
' <<<"$clean_json" 2>/dev/null || clean_ok=$?
assert_eq "--check --json on clean repo emits empty arrays" "0" "$clean_ok"

BATCH_REPO="$TEST_TMPDIR/batch-repo"
init_repo "$BATCH_REPO"
for n in 1 2 3 4 5 6; do
  cat >"$BATCH_REPO/sh_${n}.test.sh" <<EOF
#!/usr/bin/env bash
cat <<'HD' >/dev/null
heredoc body $n
HD
test "$n" -eq "$n" || exit 1
EOF
  cat >"$BATCH_REPO/js_${n}.test.js" <<EOF
import { test, expect } from "vitest";
test("case $n", () => {
  const s = \`template $n\`;
  expect(formatLabel(s)).toBe("template $n");
});
EOF
done
cat >"$BATCH_REPO/js_fail.test.js" <<'EOF'
import { test } from "vitest";
test("late line zero assert", () => {
  const a = 1;
  const b = 2;
  const c = a + b;
});
EOF
commit_all "$BATCH_REPO"

batch_out="$(LINES=2 bash "$SCAN" --repo "$BATCH_REPO" --json 2>/dev/null)"
batch_ok=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["coverage"]["examined"] == 13, d["coverage"]
assert d["coverage"]["walk_errors"] == 0, d["coverage"]
assert d["counts"]["gating"] == 1, d["counts"]
assert d["findings"][0]["path"] == "js_fail.test.js", d["findings"]
' <<<"$batch_out" 2>/dev/null || batch_ok=$?
assert_eq "batched multi-file scan has zero cross-file state leaks and ignores ambient LINES" "0" "$batch_ok"

UNCL_REPO="$TEST_TMPDIR/unclaimed-repo"
init_repo "$UNCL_REPO"
mkdir -p "$UNCL_REPO/docs/conventions" "$UNCL_REPO/extra"
cat >"$UNCL_REPO/docs/conventions/testing.yaml" <<'EOF'
paths:
  include:
    - extra/unclaimed.txt
EOF
printf 'not a test\n' >"$UNCL_REPO/extra/unclaimed.txt"
cat >"$UNCL_REPO/ok.test.js" <<'EOF'
import { test, expect } from "vitest";
test("ok", () => {
  expect(1 + 1).toBe(2);
});
EOF
commit_all "$UNCL_REPO"
uncl_rc=0
uncl_out="$(bash "$SCAN" --repo "$UNCL_REPO" 2>&1)" || uncl_rc=$?
assert_eq "paths.include unclaimed file does not error on empty adapter sentinel" "0" "$uncl_rc"
assert_contains "paths.include unclaimed file is counted in coverage" "$uncl_out" "included but claimed by no adapter: 1"
assert_not_contains "paths.include unclaimed file causes no bad array subscript" "$uncl_out" "bad array subscript"

GATE_REPO="$TEST_TMPDIR/gate-repo"
init_repo "$GATE_REPO"
mkdir -p "$GATE_REPO/docs/conventions"
cat >"$GATE_REPO/all.test.js" <<'EOF'
import { test, expect, vi } from "vitest";
test("no assertion", () => { run(); });
test("weak", () => { expect(run()).toBeDefined(); });
test("mock only", () => { const f = vi.fn(); run(f); expect(f).toHaveBeenCalled(); });
EOF
cat >"$GATE_REPO/playwright.config.ts" <<'EOF'
export default defineConfig({
  retries: process.env.CI ? [2, 3][0] : pick({ a: 1 }, 2),
});
EOF
cat >"$GATE_REPO/vitest.config.ts" <<'EOF'
export default defineConfig({
  test: { retry: pick(1, 2) },
});
EOF
GATE_CFG="$GATE_REPO/docs/conventions/testing.yaml"
GATE_RULES=(zero-assertion weak-oracle mock-only-oracle flaky-passes-suite only-not-forbidden)
for case in "default::1" "warn::0" "error::6" "off::0" "default:--strict:5" "warn:--strict:0"; do
  level="${case%%:*}" rest="${case#*:}"
  flag="${rest%%:*}" want="${rest#*:}"
  rm -f "$GATE_CFG"
  [[ "$level" == default ]] || {
    printf 'rules:\n'
    for rule in "${GATE_RULES[@]}"; do printf '  rule-%s: %s\n' "$rule" "$level"; done
  } >"$GATE_CFG"
  json_rc=0
  json="$(bash "$SCAN" --repo "$GATE_REPO" --json --check ${flag:+"$flag"} 2>&1)" || json_rc=$?
  assert_contains "rules at $level ${flag:-without --strict}: --json counts the gating findings" "$json" "\"gating\":$want,"
  assert_eq "rules at $level ${flag:-without --strict}: the exit code agrees with the gating count" "$((want > 0))" "$json_rc"
done
rm -f "$GATE_CFG"
gate_out="$(bash "$SCAN" --repo "$GATE_REPO" --brief 2>&1)"
assert_contains "a Playwright value keeps the commas inside its brackets and calls" "$gate_out" "retries: process.env.CI ? [2, 3][0] : pick({ a: 1 }, 2) at line 2"
mkdir -p "$GATE_REPO/conf"
printf "<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in \`conf\`.\n<!-- END GENERATED: convention-home -->\n" >"$GATE_REPO/AGENTS.md"
printf 'rules:\n  rule-zero-assertion: off\n' >"$GATE_REPO/conf/testing.yaml"
assert_contains "a testing config in a bound convention home applies" "$(bash "$SCAN" --repo "$GATE_REPO")" "testing config: 1 layer(s)"
assert_contains "a Vitest value keeps the commas inside its call" "$gate_out" "retry: pick(1, 2) at line 2"

if [[ "$FAIL" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$PASS"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAIL" "$((PASS + FAIL))" >&2
exit 1
