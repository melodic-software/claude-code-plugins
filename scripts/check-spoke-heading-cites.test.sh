#!/usr/bin/env bash
# test-scope: scripts/check-spoke-heading-cites.sh scripts/check-spoke-heading-cites.py scripts/spoke-heading-cites-baselines/*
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
  if (($# == 0)); then
    CHECK_DATA_ROOT="$dir" bash "$ROOT/scripts/check-spoke-heading-cites.sh" --check 2>&1
  else
    CHECK_DATA_ROOT="$dir" bash "$ROOT/scripts/check-spoke-heading-cites.sh" "$@" 2>&1
  fi
}

r1="$TMP_ROOT/r1"
make_repo "$r1"
cat >"$r1/plugins/demo/skills/alpha/context/ok.md" <<'EOF'
See [sub](../SKILL.md#sub-anchor) and `../SKILL.md` "Real heading".
EOF
out="$(run_check "$r1")" && rc=0 || rc=$?
if ((rc == 0)); then ok "valid anchor and heading cites pass"; else bad "valid cites" "rc=$rc out=$out"; fi

r2="$TMP_ROOT/r2"
make_repo "$r2"
cat >"$r2/plugins/demo/skills/alpha/context/bad-anchor.md" <<'EOF'
See [gone](../SKILL.md#missing-anchor).
EOF
out="$(run_check "$r2")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"#missing-anchor"* ]]; then ok "broken ../SKILL.md#anchor cite fails"; else bad "broken anchor" "rc=$rc out=$out"; fi

r3="$TMP_ROOT/r3"
make_repo "$r3"
cat >"$r3/plugins/demo/skills/alpha/context/bad-heading.md" <<'EOF'
Per SKILL.md "Renamed section".
EOF
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *'"Renamed section"'* ]]; then ok "broken SKILL.md heading cite fails"; else bad "broken heading" "rc=$rc out=$out"; fi

printf 'plugins/demo/skills/alpha/context/bad-heading.md 1\n' >"$r3/scripts/spoke-heading-cites-baselines/demo.txt"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 0)); then ok "exact baseline match passes"; else bad "baseline match" "rc=$rc out=$out"; fi

printf '\nAlso SKILL.md "Another missing".\n' >>"$r3/plugins/demo/skills/alpha/context/bad-heading.md"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"baseline allows 1"* ]]; then ok "count above baseline fails"; else bad "above baseline" "rc=$rc out=$out"; fi

printf 'plugins/demo/skills/alpha/context/bad-heading.md 3\n' >"$r3/scripts/spoke-heading-cites-baselines/demo.txt"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* ]] && [[ "$out" == *"lower the baseline count to 2"* ]]; then
  ok "stale higher baseline warns without failing default --check"
else
  bad "stale higher baseline warning" "rc=$rc out=$out"
fi
out="$(run_check "$r3" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"lower the baseline count to 2"* ]]; then
  ok "stale higher baseline fails under --strict-stale"
else
  bad "stale higher baseline strict" "rc=$rc out=$out"
fi

printf 'plugins/demo/skills/alpha/context/ok.md 1\n' >"$r1/scripts/spoke-heading-cites-baselines/demo.txt"
out="$(run_check "$r1")" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* ]] && [[ "$out" == *"remove the stale entry"* ]]; then
  ok "stale 0-miss baseline entry warns without failing default --check"
else
  bad "stale 0-miss warning" "rc=$rc out=$out"
fi
out="$(run_check "$r1" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"remove the stale entry"* ]]; then
  ok "stale 0-miss baseline entry fails under --strict-stale"
else
  bad "stale 0-miss strict" "rc=$rc out=$out"
fi

cat >"$r1/plugins/demo/skills/alpha/context/new-broken.md" <<'EOF'
Per SKILL.md "Brand new broken cite".
EOF
out="$(run_check "$r1")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *'"Brand new broken cite"'* ]]; then
  ok "new regression still fails strictly even when stale warning is also present"
else
  bad "regression alongside stale" "rc=$rc out=$out"
fi
rm -f "$r1/plugins/demo/skills/alpha/context/new-broken.md"

r4="$TMP_ROOT/r4"
make_repo "$r4"
cat >"$r4/plugins/demo/skills/alpha/context/anchors.md" <<'EOF'
See [dir](../SKILL.md#output_dir), [ab](../SKILL.md#a--b), and cross-skill `skills/other/SKILL.md` "Other heading".
EOF
out="$(run_check "$r4")" && rc=0 || rc=$?
if ((rc == 0)); then ok "underscore, double-hyphen, and cross-skill cites pass"; else bad "underscore/double-hyphen/cross-skill" "rc=$rc out=$out"; fi

cat >"$r4/plugins/demo/skills/alpha/context/typo.md" <<'EOF'
See [typo](../SKILL.md#real-heading_typo) and SKILL.md "Fenced comment not a heading".
EOF
out="$(run_check "$r4")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"#real-heading_typo"* ]] && [[ "$out" == *'"Fenced comment not a heading"'* ]]; then ok "underscore typo and fenced code comment cites fail"; else bad "typo/fenced" "rc=$rc out=$out"; fi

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
out="$(run_check "$r5" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *'"Unbaselined miss"'* ]] && [[ "$out" == *"baseline allows 1"* ]]; then
  ok "--check still fails strictly on regressions after --tighten-baseline"
else
  bad "check after no-add no-raise" "rc=$rc out=$out"
fi

r6="$TMP_ROOT/r6"
make_repo "$r6"
printf 'plugins/demo/skills/alpha/context/bad.md 1\n' >"$r6/scripts/spoke-heading-cites-baselines/wrong-plugin.txt"
out="$(run_check "$r6")" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"demo.txt"* ]]; then
  ok "row placed in mismatched plugin baseline file exits 2"
else
  bad "misplaced plugin row" "rc=$rc out=$out"
fi

r6b="$TMP_ROOT/r6b"
make_repo "$r6b"
printf '# empty\n' >"$r6b/scripts/spoke-heading-cites-baselines/demo.txt"
out="$(run_check "$r6b")" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* ]] && [[ "$out" == *"empty baseline file"* ]]; then
  ok "empty plugin baseline file warns without failing default --check"
else
  bad "empty plugin baseline warning" "rc=$rc out=$out"
fi
out="$(run_check "$r6b" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"empty baseline file"* ]]; then
  ok "empty plugin baseline file fails under --strict-stale"
else
  bad "empty plugin baseline strict" "rc=$rc out=$out"
fi
out="$(run_check "$r6b" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r6b/scripts/spoke-heading-cites-baselines/demo.txt" ]]; then
  ok "--tighten-baseline removes empty plugin baseline file"
else
  bad "empty plugin baseline tighten" "rc=$rc out=$out"
fi

r7="$TMP_ROOT/r7"
make_repo "$r7"
: >"$r7/scripts/spoke-heading-cites-baseline.txt"
out="$(run_check "$r7")" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"spoke-heading-cites-baseline.txt"* ]]; then
  ok "coexisting legacy flat baseline file and baseline directory exits 2"
else
  bad "legacy flat file coexistence" "rc=$rc out=$out"
fi

r8="$TMP_ROOT/r8"
make_repo "$r8"
cat >"$r8/plugins/demo/skills/alpha/context/bad-heading.md" <<'EOF'
Per SKILL.md "Renamed section".
EOF
printf 'plugins/demo/skills/alpha/context/bad-heading.md 1\n' >"$r8/custom-baseline.txt"
out="$(SPOKE_HEADING_CITES_BASELINE="$r8/custom-baseline.txt" run_check "$r8")" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "explicit single-file SPOKE_HEADING_CITES_BASELINE env override stays supported"
else
  bad "single-file env override" "rc=$rc out=$out"
fi

r9="$TMP_ROOT/r9"
make_repo "$r9"
A9="$r9/plugins/demo/skills/alpha/context"
# shellcheck disable=SC2016  # literal backticks
printf '# Hub\n\n## 2. Survey first\n\n**Hold rule.** Keep it.\n\n```markdown\n## Template part\n```\n' >"$A9/hub.md"
cat >"$A9/ok.md" <<'EOF'
See [`hub.md`](hub.md) "Survey first", hub.md "Hold rule", `context/hub.md`
"Template part", hub.md "a lowercase quotation", and other.md "Not a spoke".
EOF
out="$(run_check "$r9")" && rc=0 || rc=$?
if ((rc == 0)); then ok "spoke cites resolve to a heading, a bold lead-in or a template heading"; else bad "valid spoke cites" "rc=$rc out=$out"; fi

# shellcheck disable=SC2016  # literal backticks
printf 'See [`hub.md`](hub.md) "Moved away".\n' >"$A9/bad.md"
# shellcheck disable=SC2016  # literal backticks
printf '\nRead `context/hub.md` "Gone too".\n' >>"$r9/plugins/demo/skills/alpha/SKILL.md"
out="$(run_check "$r9")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *'hub.md "Moved away"'* && "$out" == *'hub.md "Gone too"'* ]]; then
  ok "a cite of a section its spoke does not hold fails, from a spoke and from SKILL.md"
else
  bad "broken spoke cite" "rc=$rc out=$out"
fi

test_harness::report
