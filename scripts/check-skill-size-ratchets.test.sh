#!/usr/bin/env bash
# test-scope: scripts/check-skill-size-ratchets.sh scripts/check-skill-size-ratchets.py scripts/lib/sharded_baseline.py scripts/skill-size-ratchet-baselines/* scripts/spoke-size-exemptions.txt scripts/lib/python-probe.sh pyproject.toml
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
  mkdir -p "$dir/plugins/demo/skills/alpha/reference" "$dir/plugins/demo/reference" "$dir/scripts/skill-size-ratchet-baselines"
  : >"$dir/scripts/spoke-size-exemptions.txt"
}

write_chars() {
  local file="$1" count="$2"
  python3 -c 'import pathlib, sys; pathlib.Path(sys.argv[1]).write_text("a" * int(sys.argv[2]), encoding="utf-8")' "$file" "$count"
}

run_check() {
  local dir="$1"
  shift
  CHECK_DATA_ROOT="$dir" bash "$ROOT/scripts/check-skill-size-ratchets.sh" "$@" 2>&1
}

r1="$TMP_ROOT/r1"
make_repo "$r1"
write_chars "$r1/plugins/demo/skills/alpha/SKILL.md" 20000
write_chars "$r1/plugins/demo/skills/alpha/reference/exact.md" 52800
test_harness::expect_run 0 "router at 5000 tokens (20000 chars) and spoke at 20000 est tokens (52800 B) pass" -- run_check "$r1" --check

r2="$TMP_ROOT/r2"
make_repo "$r2"
write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 20001
test_harness::expect_run 1 "router just over 5000-token cap (20001 chars) fails" \
  "plugins/demo/skills/alpha/SKILL.md" "5001" -- run_check "$r2" --check

r3="$TMP_ROOT/r3"
make_repo "$r3"
write_chars "$r3/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r3/plugins/demo/skills/alpha/reference/over.md" 52801
test_harness::expect_run 1 "spoke just over 20000 est-token cap (52801 B) fails" \
  "plugins/demo/skills/alpha/reference/over.md" "20001" -- run_check "$r3" --check

r4="$TMP_ROOT/r4"
make_repo "$r4"
write_chars "$r4/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r4/plugins/demo/reference/shared.md" 52801
test_harness::expect_run 1 "plugin-level reference/*.md over spoke cap fails" \
  "plugins/demo/reference/shared.md" -- run_check "$r4" --check

printf 'router plugins/demo/skills/alpha/SKILL.md 5001\n' >"$r2/scripts/skill-size-ratchet-baselines/demo.txt"
test_harness::expect_run 0 "baselined router at ceiling passes" -- run_check "$r2" --check
write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 20005
test_harness::expect_run 1 "baselined router growing past ceiling fails" \
  "baseline allows 5001" -- run_check "$r2" --check

printf 'spoke plugins/demo/skills/alpha/reference/over.md 20001\n' >"$r3/scripts/skill-size-ratchet-baselines/demo.txt"
test_harness::expect_run 0 "baselined spoke at ceiling passes" -- run_check "$r3" --check
write_chars "$r3/plugins/demo/skills/alpha/reference/over.md" 52804
test_harness::expect_run 1 "baselined spoke growing past ceiling fails" \
  "baseline allows 20001" -- run_check "$r3" --check

write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 19000
test_harness::expect_run 0 "baselined router brought under cap warns and passes default --check" \
  "warning:" "stale" -- run_check "$r2" --check
test_harness::expect_run 1 "baselined router brought under cap fails --check --strict-stale" \
  "remove stale" -- run_check "$r2" --check --strict-stale

rm -f "$r3/plugins/demo/skills/alpha/reference/over.md"
test_harness::expect_run 0 "deleted baselined spoke warns and passes default --check" \
  "warning:" "stale" -- run_check "$r3" --check
test_harness::expect_run 1 "deleted baselined spoke fails --check --strict-stale" \
  "remove stale" -- run_check "$r3" --check --strict-stale

r5="$TMP_ROOT/r5"
make_repo "$r5"
write_chars "$r5/plugins/demo/skills/alpha/SKILL.md" 24000
write_chars "$r5/plugins/demo/skills/alpha/reference/shrunk.md" 60000
printf 'router plugins/demo/skills/alpha/SKILL.md 7000\nspoke plugins/demo/skills/alpha/reference/shrunk.md 25000\n' \
  >"$r5/scripts/skill-size-ratchet-baselines/demo.txt"
test_harness::expect_run 0 "shrunk over-cap baselined files warn and pass default --check without forcing a baseline edit" \
  "warning:" "plugins/demo/skills/alpha/SKILL.md" "shrank from 7000 to 6000" "plugins/demo/skills/alpha/reference/shrunk.md" "shrank from 25000 to 22728" "--tighten-baseline" -- run_check "$r5" --check
test_harness::expect_run 1 "shrunk over-cap baselined files fail --check --strict-stale until baseline is tightened" \
  "plugins/demo/skills/alpha/SKILL.md" "shrank from 7000 to 6000" "plugins/demo/skills/alpha/reference/shrunk.md" "shrank from 25000 to 22728" -- run_check "$r5" --check --strict-stale
out="$(run_check "$r5" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && grep -qx 'router plugins/demo/skills/alpha/SKILL.md 6000' "$r5/scripts/skill-size-ratchet-baselines/demo.txt" &&
  grep -qx 'spoke plugins/demo/skills/alpha/reference/shrunk.md 22728' "$r5/scripts/skill-size-ratchet-baselines/demo.txt"; then
  ok "--tighten-baseline lowers ceilings to current sizes"
else
  bad "tighten baseline" "rc=$rc out=$out file=$(cat "$r5/scripts/skill-size-ratchet-baselines/demo.txt" 2>/dev/null)"
fi
test_harness::expect_run 0 "--check passes after --tighten-baseline locks in reduced ceilings" -- run_check "$r5" --check
write_chars "$r5/plugins/demo/skills/alpha/SKILL.md" 26000
test_harness::expect_run 1 "regrowing past a tightened ceiling fails --check" \
  "baseline allows 6000" -- run_check "$r5" --check

r6="$TMP_ROOT/r6"
make_repo "$r6"
write_chars "$r6/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r6/plugins/demo/reference/catalog.md" 70000
printf 'plugins/demo/reference/catalog.md # pure lookup catalog searched by section\n' >"$r6/scripts/spoke-size-exemptions.txt"
test_harness::expect_run 0 "exempted lookup catalog over spoke cap passes" -- run_check "$r6" --check

printf 'plugins/demo/reference/catalog.md\n' >"$r6/scripts/spoke-size-exemptions.txt"
test_harness::expect_run 2 "exemption without a reason exits 2" \
  "reason" -- run_check "$r6" --check

write_chars "$r6/plugins/demo/reference/catalog.md" 1000
printf 'plugins/demo/reference/catalog.md # pure lookup catalog\n' >"$r6/scripts/spoke-size-exemptions.txt"
test_harness::expect_run 1 "stale exemption for now-compliant file fails" \
  "stale exemption" -- run_check "$r6" --check

r7="$TMP_ROOT/r7"
make_repo "$r7"
printf 'bogus row\n' >"$r7/scripts/skill-size-ratchet-baselines/demo.txt"
test_harness::expect_run 2 "malformed baseline row exits 2" -- run_check "$r7" --check

r8="$TMP_ROOT/r8"
make_repo "$r8"
git_init_test_repo "$r8"
write_chars "$r8/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r8/plugins/demo/skills/alpha/reference/tracked.md" 100
git_test_config "$r8" add plugins/demo/skills/alpha/SKILL.md plugins/demo/skills/alpha/reference/tracked.md
write_chars "$r8/plugins/demo/skills/alpha/reference/untracked-draft.md" 60000
test_harness::expect_run 0 "untracked over-cap markdown is ignored in a git work tree" -- run_check "$r8" --check
out="$(run_check "$r8" --write-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r8/scripts/skill-size-ratchet-baselines/demo.txt" ]]; then
  ok "--write-baseline excludes untracked markdown in a git work tree"
else
  bad "write-baseline excludes untracked" "rc=$rc out=$out"
fi
write_chars "$r8/plugins/demo/skills/alpha/reference/tracked.md" 52801
test_harness::expect_run 1 "tracked over-cap spoke still fails in a git work tree" \
  "plugins/demo/skills/alpha/reference/tracked.md" -- run_check "$r8" --check

r9="$TMP_ROOT/r9"
make_repo "$r9"
python3 -c 'import pathlib, sys; pathlib.Path(sys.argv[1]).write_bytes(b"a" * 19999 + b"\r\n")' \
  "$r9/plugins/demo/skills/alpha/SKILL.md"
test_harness::expect_run 1 "router counts raw CRLF code points to match check-skill.sh" \
  "5001" -- run_check "$r9" --check

r10="$TMP_ROOT/r10"
make_repo "$r10"
mkdir -p "$r10/plugins/other/skills/beta"
write_chars "$r10/plugins/demo/skills/alpha/SKILL.md" 24000
write_chars "$r10/plugins/other/skills/beta/SKILL.md" 28000
out="$(run_check "$r10" --write-baseline)" && rc=0 || rc=$?
if ((rc == 0)) &&
  [[ -f "$r10/scripts/skill-size-ratchet-baselines/demo.txt" ]] &&
  [[ -f "$r10/scripts/skill-size-ratchet-baselines/other.txt" ]] &&
  grep -qx 'router plugins/demo/skills/alpha/SKILL.md 6000' "$r10/scripts/skill-size-ratchet-baselines/demo.txt" &&
  grep -qx 'router plugins/other/skills/beta/SKILL.md 7000' "$r10/scripts/skill-size-ratchet-baselines/other.txt"; then
  ok "--write-baseline partitions entries into disjoint per-plugin files"
else
  bad "write-baseline per-plugin partition" "rc=$rc out=$out"
fi

git_init_test_repo "$r10"
git_test_config "$r10" add plugins scripts
git_test_config "$r10" commit -qm "seed two plugins"
write_chars "$r10/plugins/demo/skills/alpha/SKILL.md" 19000
out="$(run_check "$r10" --tighten-baseline)" && rc=0 || rc=$?
diff_files="$(git -C "$r10" status --porcelain scripts/skill-size-ratchet-baselines)"
if ((rc == 0)) && [[ ! -e "$r10/scripts/skill-size-ratchet-baselines/demo.txt" ]] &&
  [[ -f "$r10/scripts/skill-size-ratchet-baselines/other.txt" ]] &&
  [[ "$diff_files" == *"demo.txt"* ]] && [[ "$diff_files" != *"other.txt"* ]]; then
  ok "--tighten-baseline deletes cleared plugin file without touching sibling plugin baseline"
else
  bad "cross-plugin disjoint tighten" "rc=$rc out=$out diff=$diff_files"
fi

mkdir -p "$r10/plugins/gamma/skills/new"
write_chars "$r10/plugins/gamma/skills/new/SKILL.md" 24000
write_chars "$r10/plugins/other/skills/beta/SKILL.md" 32000
git_test_config "$r10" add plugins/gamma/skills/new/SKILL.md
out="$(run_check "$r10" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r10/scripts/skill-size-ratchet-baselines/gamma.txt" ]] &&
  grep -qx 'router plugins/other/skills/beta/SKILL.md 7000' "$r10/scripts/skill-size-ratchet-baselines/other.txt"; then
  ok "--tighten-baseline never adds new over-cap files or raises ceilings"
else
  bad "tighten no-add no-raise" "rc=$rc out=$out"
fi
test_harness::expect_run 1 "--check still fails strictly on new regression and grown ceiling after --tighten-baseline" \
  "plugins/gamma/skills/new/SKILL.md" "baseline allows 7000" -- run_check "$r10" --check

r11="$TMP_ROOT/r11"
make_repo "$r11"
write_chars "$r11/plugins/demo/skills/alpha/SKILL.md" 24000
printf 'router plugins/demo/skills/alpha/SKILL.md 6000\n' >"$r11/scripts/skill-size-ratchet-baselines/wrong-plugin.txt"
test_harness::expect_run 2 "row placed in mismatched plugin baseline file exits 2" \
  "demo.txt" -- run_check "$r11" --check

r12="$TMP_ROOT/r12"
make_repo "$r12"
write_chars "$r12/plugins/demo/skills/alpha/SKILL.md" 100
printf '# empty\n' >"$r12/scripts/skill-size-ratchet-baselines/demo.txt"
test_harness::expect_run 0 "empty plugin baseline file warns and passes default --check" \
  "warning:" "empty baseline file" -- run_check "$r12" --check
test_harness::expect_run 1 "empty plugin baseline file fails --check --strict-stale" \
  "empty baseline file" -- run_check "$r12" --check --strict-stale

r13="$TMP_ROOT/r13"
make_repo "$r13"
write_chars "$r13/plugins/demo/skills/alpha/SKILL.md" 100
: >"$r13/scripts/skill-size-ratchet-baseline.txt"
test_harness::expect_run 2 "coexisting legacy flat baseline file and baseline directory exits 2" \
  "skill-size-ratchet-baseline.txt" -- run_check "$r13" --check

r14="$TMP_ROOT/r14"
make_repo "$r14"
write_chars "$r14/plugins/demo/skills/alpha/SKILL.md" 20001
printf 'router plugins/demo/skills/alpha/SKILL.md 5001\n' >"$r14/custom-baseline.txt"
SKILL_SIZE_BASELINE="$r14/custom-baseline.txt" test_harness::expect_run 0 "explicit single-file SKILL_SIZE_BASELINE env override stays supported" -- run_check "$r14" --check

test_harness::report
