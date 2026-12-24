#!/usr/bin/env bash
# test-scope: scripts/check-spoke-heading-cites.sh scripts/check-spoke-heading-cites.py scripts/lib/sharded_baseline.py scripts/spoke-heading-cites-baselines/* scripts/lib/python-probe.sh pyproject.toml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

make_repo() {
  local dir="$1"
  mkdir -p "$dir/plugins/demo/skills/alpha/context" "$dir/scripts/spoke-heading-cites-baselines"
  cat >"$dir/plugins/demo/skills/alpha/SKILL.md" <<'EOF'
---
description: "demo"
---

# Alpha

## Real heading

### Sub anchor

## `output_dir`

## A & B

```bash
# Fenced comment not a heading
```
EOF
}

run_check() {
  local dir="$1"
  shift
  (($#)) || set -- --check
  CHECK_DATA_ROOT="$dir" bash "$ROOT/scripts/check-spoke-heading-cites.sh" "$@" 2>&1
}

r1="$TMP_ROOT/r1"
make_repo "$r1"
cat >"$r1/plugins/demo/skills/alpha/context/ok.md" <<'EOF'
See [sub](../SKILL.md#sub-anchor) and `../SKILL.md` "Real heading".
EOF
test_harness::expect_run 0 "valid anchor and heading cites pass" -- run_check "$r1"

r2="$TMP_ROOT/r2"
make_repo "$r2"
cat >"$r2/plugins/demo/skills/alpha/context/bad-anchor.md" <<'EOF'
See [gone](../SKILL.md#missing-anchor).
EOF
test_harness::expect_run 1 "broken ../SKILL.md#anchor cite fails" \
  "#missing-anchor" -- run_check "$r2"

r3="$TMP_ROOT/r3"
make_repo "$r3"
cat >"$r3/plugins/demo/skills/alpha/context/bad-heading.md" <<'EOF'
Per SKILL.md "Renamed section".
EOF
test_harness::expect_run 1 "broken SKILL.md heading cite fails" \
  '"Renamed section"' -- run_check "$r3"

printf 'plugins/demo/skills/alpha/context/bad-heading.md 1\n' >"$r3/scripts/spoke-heading-cites-baselines/demo.txt"
test_harness::expect_run 0 "exact baseline match passes" -- run_check "$r3"

printf '\nAlso SKILL.md "Another missing".\n' >>"$r3/plugins/demo/skills/alpha/context/bad-heading.md"
test_harness::expect_run 1 "count above baseline fails" \
  "baseline allows 1" -- run_check "$r3"

printf 'plugins/demo/skills/alpha/context/bad-heading.md 3\n' >"$r3/scripts/spoke-heading-cites-baselines/demo.txt"
test_harness::expect_run 0 "stale higher baseline warns without failing default --check" \
  "warning:" "lower the baseline count to 2" -- run_check "$r3"
test_harness::expect_run 1 "stale higher baseline fails under --strict-stale" \
  "lower the baseline count to 2" -- run_check "$r3" --check --strict-stale

printf 'plugins/demo/skills/alpha/context/ok.md 1\n' >"$r1/scripts/spoke-heading-cites-baselines/demo.txt"
test_harness::expect_run 0 "stale 0-miss baseline entry warns without failing default --check" \
  "warning:" "remove the stale entry" -- run_check "$r1"
test_harness::expect_run 1 "stale 0-miss baseline entry fails under --strict-stale" \
  "remove the stale entry" -- run_check "$r1" --check --strict-stale

cat >"$r1/plugins/demo/skills/alpha/context/new-broken.md" <<'EOF'
Per SKILL.md "Brand new broken cite".
EOF
test_harness::expect_run 1 "new regression still fails strictly even when stale warning is also present" \
  '"Brand new broken cite"' -- run_check "$r1"
rm -f "$r1/plugins/demo/skills/alpha/context/new-broken.md"

r4="$TMP_ROOT/r4"
make_repo "$r4"
cat >"$r4/plugins/demo/skills/alpha/context/anchors.md" <<'EOF'
See [dir](../SKILL.md#output_dir), [ab](../SKILL.md#a--b), and cross-skill `skills/other/SKILL.md` "Other heading".
EOF
test_harness::expect_run 0 "underscore, double-hyphen, and cross-skill cites pass" -- run_check "$r4"

cat >"$r4/plugins/demo/skills/alpha/context/typo.md" <<'EOF'
See [typo](../SKILL.md#real-heading_typo) and SKILL.md "Fenced comment not a heading".
EOF
test_harness::expect_run 1 "underscore typo and fenced code comment cites fail" \
  "#real-heading_typo" '"Fenced comment not a heading"' -- run_check "$r4"

r5="$TMP_ROOT/r5"
make_repo "$r5"
mkdir -p "$r5/plugins/other/skills/beta/context"
cat >"$r5/plugins/other/skills/beta/SKILL.md" <<'EOF'
# Beta
## Keep
EOF
cat >"$r5/plugins/demo/skills/alpha/context/bad.md" <<'EOF'
Per SKILL.md "Missing one" and SKILL.md "Missing two".
EOF
cat >"$r5/plugins/other/skills/beta/context/bad.md" <<'EOF'
Per SKILL.md "Missing beta".
EOF
out="$(run_check "$r5" --write-baseline)" && rc=0 || rc=$?
if ((rc == 0)) &&
  [[ -f "$r5/scripts/spoke-heading-cites-baselines/demo.txt" ]] &&
  [[ -f "$r5/scripts/spoke-heading-cites-baselines/other.txt" ]] &&
  grep -qx 'plugins/demo/skills/alpha/context/bad.md 2' "$r5/scripts/spoke-heading-cites-baselines/demo.txt" &&
  grep -qx 'plugins/other/skills/beta/context/bad.md 1' "$r5/scripts/spoke-heading-cites-baselines/other.txt"; then
  ok "--write-baseline partitions entries into disjoint per-plugin files"
else
  bad "write-baseline per-plugin" "rc=$rc out=$out"
fi

git_init_test_repo "$r5"
git_test_config "$r5" add plugins scripts
git_test_config "$r5" commit -qm "seed two plugins"
cat >"$r5/plugins/demo/skills/alpha/context/bad.md" <<'EOF'
Per SKILL.md "Missing one".
EOF
out="$(run_check "$r5" --tighten-baseline)" && rc=0 || rc=$?
diff_files="$(git -C "$r5" status --porcelain scripts/spoke-heading-cites-baselines)"
if ((rc == 0)) &&
  grep -qx 'plugins/demo/skills/alpha/context/bad.md 1' "$r5/scripts/spoke-heading-cites-baselines/demo.txt" &&
  [[ "$diff_files" == *"demo.txt"* ]] && [[ "$diff_files" != *"other.txt"* ]]; then
  ok "--tighten-baseline lowers count in demo.txt without touching sibling plugin baseline"
else
  bad "tighten lower disjoint" "rc=$rc out=$out diff=$diff_files"
fi

cat >"$r5/plugins/demo/skills/alpha/context/bad.md" <<'EOF'
Per SKILL.md "Real heading".
EOF
out="$(run_check "$r5" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r5/scripts/spoke-heading-cites-baselines/demo.txt" ]] &&
  [[ -f "$r5/scripts/spoke-heading-cites-baselines/other.txt" ]]; then
  ok "--tighten-baseline removes cleared plugin file while keeping other plugins intact"
else
  bad "tighten delete cleared plugin" "rc=$rc out=$out"
fi

cat >"$r5/plugins/demo/skills/alpha/context/regression.md" <<'EOF'
Per SKILL.md "Unbaselined miss".
EOF
cat >"$r5/plugins/other/skills/beta/context/bad.md" <<'EOF'
Per SKILL.md "Missing beta" and SKILL.md "Second miss".
EOF
out="$(run_check "$r5" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r5/scripts/spoke-heading-cites-baselines/demo.txt" ]] &&
  grep -qx 'plugins/other/skills/beta/context/bad.md 1' "$r5/scripts/spoke-heading-cites-baselines/other.txt"; then
  ok "--tighten-baseline never adds new broken files or raises ceilings"
else
  bad "tighten no-add no-raise" "rc=$rc out=$out"
fi
test_harness::expect_run 1 "--check still fails strictly on regressions after --tighten-baseline" \
  '"Unbaselined miss"' "baseline allows 1" -- run_check "$r5" --check

r6="$TMP_ROOT/r6"
make_repo "$r6"
printf 'plugins/demo/skills/alpha/context/bad.md 1\n' >"$r6/scripts/spoke-heading-cites-baselines/wrong-plugin.txt"
test_harness::expect_run 2 "row placed in mismatched plugin baseline file exits 2" \
  "demo.txt" -- run_check "$r6"

r6b="$TMP_ROOT/r6b"
make_repo "$r6b"
printf '# empty\n' >"$r6b/scripts/spoke-heading-cites-baselines/demo.txt"
test_harness::expect_run 0 "empty plugin baseline file warns without failing default --check" \
  "warning:" "empty baseline file" -- run_check "$r6b"
test_harness::expect_run 1 "empty plugin baseline file fails under --strict-stale" \
  "empty baseline file" -- run_check "$r6b" --check --strict-stale
out="$(run_check "$r6b" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r6b/scripts/spoke-heading-cites-baselines/demo.txt" ]]; then
  ok "--tighten-baseline removes empty plugin baseline file"
else
  bad "empty plugin baseline tighten" "rc=$rc out=$out"
fi

r7="$TMP_ROOT/r7"
make_repo "$r7"
: >"$r7/scripts/spoke-heading-cites-baseline.txt"
test_harness::expect_run 2 "coexisting legacy flat baseline file and baseline directory exits 2" \
  "spoke-heading-cites-baseline.txt" -- run_check "$r7"

r8="$TMP_ROOT/r8"
make_repo "$r8"
cat >"$r8/plugins/demo/skills/alpha/context/bad-heading.md" <<'EOF'
Per SKILL.md "Renamed section".
EOF
printf 'plugins/demo/skills/alpha/context/bad-heading.md 1\n' >"$r8/custom-baseline.txt"
SPOKE_HEADING_CITES_BASELINE="$r8/custom-baseline.txt" test_harness::expect_run 0 "explicit single-file SPOKE_HEADING_CITES_BASELINE env override stays supported" -- run_check "$r8"

test_harness::report
