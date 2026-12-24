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
out="$(run_check "$r1" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "router at 5000 tokens (20000 chars) and spoke at 20000 est tokens (52800 B) pass"
else
  bad "boundary pass" "rc=$rc out=$out"
fi

r2="$TMP_ROOT/r2"
make_repo "$r2"
write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 20001
out="$(run_check "$r2" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"plugins/demo/skills/alpha/SKILL.md"* && "$out" == *"5001"* ]]; then
  ok "router just over 5000-token cap (20001 chars) fails"
else
  bad "router over cap" "rc=$rc out=$out"
fi

r3="$TMP_ROOT/r3"
make_repo "$r3"
write_chars "$r3/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r3/plugins/demo/skills/alpha/reference/over.md" 52801
out="$(run_check "$r3" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"plugins/demo/skills/alpha/reference/over.md"* && "$out" == *"20001"* ]]; then
  ok "spoke just over 20000 est-token cap (52801 B) fails"
else
  bad "spoke over cap" "rc=$rc out=$out"
fi

r4="$TMP_ROOT/r4"
make_repo "$r4"
write_chars "$r4/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r4/plugins/demo/reference/shared.md" 52801
out="$(run_check "$r4" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"plugins/demo/reference/shared.md"* ]]; then
  ok "plugin-level reference/*.md over spoke cap fails"
else
  bad "plugin reference over cap" "rc=$rc out=$out"
fi

printf 'router plugins/demo/skills/alpha/SKILL.md 5001\n' >"$r2/scripts/skill-size-ratchet-baselines/demo.txt"
out="$(run_check "$r2" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "baselined router at ceiling passes"
else
  bad "baselined router pass" "rc=$rc out=$out"
fi
write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 20005
out="$(run_check "$r2" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"baseline allows 5001"* ]]; then
  ok "baselined router growing past ceiling fails"
else
  bad "baselined router growth" "rc=$rc out=$out"
fi

printf 'spoke plugins/demo/skills/alpha/reference/over.md 20001\n' >"$r3/scripts/skill-size-ratchet-baselines/demo.txt"
out="$(run_check "$r3" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "baselined spoke at ceiling passes"
else
  bad "baselined spoke pass" "rc=$rc out=$out"
fi
write_chars "$r3/plugins/demo/skills/alpha/reference/over.md" 52804
out="$(run_check "$r3" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"baseline allows 20001"* ]]; then
  ok "baselined spoke growing past ceiling fails"
else
  bad "baselined spoke growth" "rc=$rc out=$out"
fi

write_chars "$r2/plugins/demo/skills/alpha/SKILL.md" 19000
out="$(run_check "$r2" --check)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* && "$out" == *"stale"* ]]; then
  ok "baselined router brought under cap warns and passes default --check"
else
  bad "stale compliant router default" "rc=$rc out=$out"
fi
out="$(run_check "$r2" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"remove stale"* ]]; then
  ok "baselined router brought under cap fails --check --strict-stale"
else
  bad "stale compliant router strict" "rc=$rc out=$out"
fi

rm -f "$r3/plugins/demo/skills/alpha/reference/over.md"
out="$(run_check "$r3" --check)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* && "$out" == *"stale"* ]]; then
  ok "deleted baselined spoke warns and passes default --check"
else
  bad "stale deleted spoke default" "rc=$rc out=$out"
fi
out="$(run_check "$r3" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"remove stale"* ]]; then
  ok "deleted baselined spoke fails --check --strict-stale"
else
  bad "stale deleted spoke strict" "rc=$rc out=$out"
fi

r5="$TMP_ROOT/r5"
make_repo "$r5"
write_chars "$r5/plugins/demo/skills/alpha/SKILL.md" 24000
write_chars "$r5/plugins/demo/skills/alpha/reference/shrunk.md" 60000
printf 'router plugins/demo/skills/alpha/SKILL.md 7000\nspoke plugins/demo/skills/alpha/reference/shrunk.md 25000\n' \
  >"$r5/scripts/skill-size-ratchet-baselines/demo.txt"
out="$(run_check "$r5" --check)" && rc=0 || rc=$?
if ((rc == 0)) &&
  [[ "$out" == *"warning:"* ]] &&
  [[ "$out" == *"plugins/demo/skills/alpha/SKILL.md"* && "$out" == *"shrank from 7000 to 6000"* ]] &&
  [[ "$out" == *"plugins/demo/skills/alpha/reference/shrunk.md"* && "$out" == *"shrank from 25000 to 22728"* ]] &&
  [[ "$out" == *"--tighten-baseline"* ]]; then
  ok "shrunk over-cap baselined files warn and pass default --check without forcing a baseline edit"
else
  bad "shrunk baselined files default check" "rc=$rc out=$out"
fi
out="$(run_check "$r5" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) &&
  [[ "$out" == *"plugins/demo/skills/alpha/SKILL.md"* && "$out" == *"shrank from 7000 to 6000"* ]] &&
  [[ "$out" == *"plugins/demo/skills/alpha/reference/shrunk.md"* && "$out" == *"shrank from 25000 to 22728"* ]]; then
  ok "shrunk over-cap baselined files fail --check --strict-stale until baseline is tightened"
else
  bad "shrunk baselined files strict check" "rc=$rc out=$out"
fi
out="$(run_check "$r5" --tighten-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && grep -qx 'router plugins/demo/skills/alpha/SKILL.md 6000' "$r5/scripts/skill-size-ratchet-baselines/demo.txt" &&
  grep -qx 'spoke plugins/demo/skills/alpha/reference/shrunk.md 22728' "$r5/scripts/skill-size-ratchet-baselines/demo.txt"; then
  ok "--tighten-baseline lowers ceilings to current sizes"
else
  bad "tighten baseline" "rc=$rc out=$out file=$(cat "$r5/scripts/skill-size-ratchet-baselines/demo.txt" 2>/dev/null)"
fi
out="$(run_check "$r5" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "--check passes after --tighten-baseline locks in reduced ceilings"
else
  bad "post-tighten check" "rc=$rc out=$out"
fi
write_chars "$r5/plugins/demo/skills/alpha/SKILL.md" 26000
out="$(run_check "$r5" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"baseline allows 6000"* ]]; then
  ok "regrowing past a tightened ceiling fails --check"
else
  bad "regrow after tighten" "rc=$rc out=$out"
fi

r6="$TMP_ROOT/r6"
make_repo "$r6"
write_chars "$r6/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r6/plugins/demo/reference/catalog.md" 70000
printf 'plugins/demo/reference/catalog.md # pure lookup catalog searched by section\n' >"$r6/scripts/spoke-size-exemptions.txt"
out="$(run_check "$r6" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "exempted lookup catalog over spoke cap passes"
else
  bad "exempted catalog" "rc=$rc out=$out"
fi

printf 'plugins/demo/reference/catalog.md\n' >"$r6/scripts/spoke-size-exemptions.txt"
out="$(run_check "$r6" --check)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"reason"* ]]; then
  ok "exemption without a reason exits 2"
else
  bad "exemption missing reason" "rc=$rc out=$out"
fi

write_chars "$r6/plugins/demo/reference/catalog.md" 1000
printf 'plugins/demo/reference/catalog.md # pure lookup catalog\n' >"$r6/scripts/spoke-size-exemptions.txt"
out="$(run_check "$r6" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"stale exemption"* ]]; then
  ok "stale exemption for now-compliant file fails"
else
  bad "stale exemption" "rc=$rc out=$out"
fi

r7="$TMP_ROOT/r7"
make_repo "$r7"
printf 'bogus row\n' >"$r7/scripts/skill-size-ratchet-baselines/demo.txt"
out="$(run_check "$r7" --check)" && rc=0 || rc=$?
if ((rc == 2)); then
  ok "malformed baseline row exits 2"
else
  bad "malformed baseline" "rc=$rc out=$out"
fi

r8="$TMP_ROOT/r8"
make_repo "$r8"
git_init_test_repo "$r8"
write_chars "$r8/plugins/demo/skills/alpha/SKILL.md" 100
write_chars "$r8/plugins/demo/skills/alpha/reference/tracked.md" 100
git_test_config "$r8" add plugins/demo/skills/alpha/SKILL.md plugins/demo/skills/alpha/reference/tracked.md
write_chars "$r8/plugins/demo/skills/alpha/reference/untracked-draft.md" 60000
out="$(run_check "$r8" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "untracked over-cap markdown is ignored in a git work tree"
else
  bad "untracked ignored in git tree" "rc=$rc out=$out"
fi
out="$(run_check "$r8" --write-baseline)" && rc=0 || rc=$?
if ((rc == 0)) && [[ ! -e "$r8/scripts/skill-size-ratchet-baselines/demo.txt" ]]; then
  ok "--write-baseline excludes untracked markdown in a git work tree"
else
  bad "write-baseline excludes untracked" "rc=$rc out=$out"
fi
write_chars "$r8/plugins/demo/skills/alpha/reference/tracked.md" 52801
out="$(run_check "$r8" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"plugins/demo/skills/alpha/reference/tracked.md"* ]]; then
  ok "tracked over-cap spoke still fails in a git work tree"
else
  bad "tracked over-cap in git tree" "rc=$rc out=$out"
fi

r9="$TMP_ROOT/r9"
make_repo "$r9"
python3 -c 'import pathlib, sys; pathlib.Path(sys.argv[1]).write_bytes(b"a" * 19999 + b"\r\n")' \
  "$r9/plugins/demo/skills/alpha/SKILL.md"
out="$(run_check "$r9" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"5001"* ]]; then
  ok "router counts raw CRLF code points to match check-skill.sh"
else
  bad "router CRLF code points" "rc=$rc out=$out"
fi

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
out="$(run_check "$r10" --check)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"plugins/gamma/skills/new/SKILL.md"* ]] && [[ "$out" == *"baseline allows 7000"* ]]; then
  ok "--check still fails strictly on new regression and grown ceiling after --tighten-baseline"
else
  bad "check after no-add no-raise" "rc=$rc out=$out"
fi

r11="$TMP_ROOT/r11"
make_repo "$r11"
write_chars "$r11/plugins/demo/skills/alpha/SKILL.md" 24000
printf 'router plugins/demo/skills/alpha/SKILL.md 6000\n' >"$r11/scripts/skill-size-ratchet-baselines/wrong-plugin.txt"
out="$(run_check "$r11" --check)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"demo.txt"* ]]; then
  ok "row placed in mismatched plugin baseline file exits 2"
else
  bad "misplaced plugin row" "rc=$rc out=$out"
fi

r12="$TMP_ROOT/r12"
make_repo "$r12"
write_chars "$r12/plugins/demo/skills/alpha/SKILL.md" 100
printf '# empty\n' >"$r12/scripts/skill-size-ratchet-baselines/demo.txt"
out="$(run_check "$r12" --check)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"warning:"* && "$out" == *"empty baseline file"* ]]; then
  ok "empty plugin baseline file warns and passes default --check"
else
  bad "empty plugin baseline file default" "rc=$rc out=$out"
fi
out="$(run_check "$r12" --check --strict-stale)" && rc=0 || rc=$?
if ((rc == 1)) && [[ "$out" == *"empty baseline file"* ]]; then
  ok "empty plugin baseline file fails --check --strict-stale"
else
  bad "empty plugin baseline file strict" "rc=$rc out=$out"
fi

r13="$TMP_ROOT/r13"
make_repo "$r13"
write_chars "$r13/plugins/demo/skills/alpha/SKILL.md" 100
: >"$r13/scripts/skill-size-ratchet-baseline.txt"
out="$(run_check "$r13" --check)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"skill-size-ratchet-baseline.txt"* ]]; then
  ok "coexisting legacy flat baseline file and baseline directory exits 2"
else
  bad "legacy flat file coexistence" "rc=$rc out=$out"
fi

r14="$TMP_ROOT/r14"
make_repo "$r14"
write_chars "$r14/plugins/demo/skills/alpha/SKILL.md" 20001
printf 'router plugins/demo/skills/alpha/SKILL.md 5001\n' >"$r14/custom-baseline.txt"
out="$(SKILL_SIZE_BASELINE="$r14/custom-baseline.txt" run_check "$r14" --check)" && rc=0 || rc=$?
if ((rc == 0)); then
  ok "explicit single-file SKILL_SIZE_BASELINE env override stays supported"
else
  bad "single-file env override" "rc=$rc out=$out"
fi

test_harness::report
