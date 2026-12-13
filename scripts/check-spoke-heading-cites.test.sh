#!/usr/bin/env bash
# test-scope: scripts/check-spoke-heading-cites.sh scripts/check-spoke-heading-cites.py scripts/spoke-heading-cites-baseline.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

make_repo() {
  local dir="$1"
  mkdir -p "$dir/plugins/demo/skills/alpha/context" "$dir/scripts"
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
  : >"$dir/scripts/spoke-heading-cites-baseline.txt"
}

run_check() {
  local dir="$1"
  CHECK_DATA_ROOT="$dir" bash "$ROOT/scripts/check-spoke-heading-cites.sh" --check 2>&1
}

# 1. Valid cites pass
r1="$TMP_ROOT/r1"
make_repo "$r1"
cat >"$r1/plugins/demo/skills/alpha/context/ok.md" <<'EOF'
See [sub](../SKILL.md#sub-anchor) and `../SKILL.md` "Real heading".
EOF
out="$(run_check "$r1")" && rc=0 || rc=$?
if ((rc == 0)); then ok "valid anchor and heading cites pass"; else bad "valid cites" "rc=$rc out=$out"; fi

# 2. Broken anchor fails
r2="$TMP_ROOT/r2"
make_repo "$r2"
cat >"$r2/plugins/demo/skills/alpha/context/bad-anchor.md" <<'EOF'
See [gone](../SKILL.md#missing-anchor).
EOF
out="$(run_check "$r2")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"#missing-anchor"* ]]; then ok "broken ../SKILL.md#anchor cite fails"; else bad "broken anchor" "rc=$rc out=$out"; fi

# 3. Broken heading cite fails
r3="$TMP_ROOT/r3"
make_repo "$r3"
cat >"$r3/plugins/demo/skills/alpha/context/bad-heading.md" <<'EOF'
Per SKILL.md "Renamed section".
EOF
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *'"Renamed section"'* ]]; then ok "broken SKILL.md heading cite fails"; else bad "broken heading" "rc=$rc out=$out"; fi

# 4. Exact baseline match passes, excess fails, lower count demands shrink
printf 'plugins/demo/skills/alpha/context/bad-heading.md 1\n' >"$r3/scripts/spoke-heading-cites-baseline.txt"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 0)); then ok "exact baseline match passes"; else bad "baseline match" "rc=$rc out=$out"; fi

printf '\nAlso SKILL.md "Another missing".\n' >>"$r3/plugins/demo/skills/alpha/context/bad-heading.md"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"baseline allows 1"* ]]; then ok "count above baseline fails"; else bad "above baseline" "rc=$rc out=$out"; fi

printf 'plugins/demo/skills/alpha/context/bad-heading.md 3\n' >"$r3/scripts/spoke-heading-cites-baseline.txt"
out="$(run_check "$r3")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"lower the baseline count to 2"* ]]; then ok "stale higher baseline demands shrink"; else bad "shrink baseline" "rc=$rc out=$out"; fi

# 5. Stale baseline with 0 misses demands removal
printf 'plugins/demo/skills/alpha/context/ok.md 1\n' >"$r1/scripts/spoke-heading-cites-baseline.txt"
out="$(run_check "$r1")" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"remove the stale entry"* ]]; then ok "stale 0-miss baseline entry demands removal"; else bad "stale removal" "rc=$rc out=$out"; fi

# 6. Underscore and GitHub double-hyphen anchors validate completely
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

test_harness::report
