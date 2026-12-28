#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/check-performance-ceilings.sh lib/ratchet.py .github/actions/pr-require-checks/check-plugins/action.yml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/check-performance-ceilings.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=scripts/test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh" || exit 2

unset DIFF_BASE
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts" "$TMP/repo/lib" "$TMP/repo/.performance" "$TMP/bin"
printf '#!/usr/bin/env bash\n' >"$TMP/repo/scripts/hook-census.test.sh"
printf '#!/usr/bin/env bash\n' >"$TMP/repo/scripts/hook-census.sh"
cat >"$TMP/bin/lizard" <<'EOF'
#!/usr/bin/env bash
echo "1.17.10"
EOF
chmod +x "$TMP/bin/lizard"

cp "$ROOT/lib/ratchet.py" "$TMP/repo/lib/ratchet.py"
write_ceiling() {
  printf '{"reasons": {%s}, "counters": [{"name": "spawns", "command": "echo spawns=1", "field": "spawns", "ceiling": %s, "goal": "g"}]}\n' \
    "${2-}" "$1" >"$TMP/repo/.performance/ratchets.json"
}
check_against() {
  rc=0
  out="$(cd "$TMP/repo" && PATH="$TMP/bin:$PATH" DIFF_BASE="$1" bash "$SCRIPT" 2>&1)" || rc=$?
}
write_ceiling 1
git_init_test_repo "$TMP/repo" || exit 2
git_test_config "$TMP/repo" add -A
git_test_config "$TMP/repo" commit -q -m base
base="$(git -C "$TMP/repo" rev-parse HEAD)"

check_against "$base"
if [[ "$rc" -eq 0 ]]; then
  ok "passes when no ceiling moved since the lane base"
else
  bad "passes when no ceiling moved since the lane base" "rc=$rc out=$out"
fi

write_ceiling 5
check_against "$base"
if [[ "$rc" -eq 1 && "$out" == *"LOOSER spawns: ceiling 1 -> 5"* && "$out" == *"FIX    spawns:"* ]]; then
  ok "fails on a ceiling raised since the lane base without a reason"
else
  bad "fails on a ceiling raised since the lane base without a reason" "rc=$rc out=$out"
fi

write_ceiling 5 '"spawns": "one more probe"'
check_against "$base"
if [[ "$rc" -eq 0 && "$out" == *"REASON spawns: one more probe"* ]]; then
  ok "passes on a raised ceiling that gives its reason"
else
  bad "passes on a raised ceiling that gives its reason" "rc=$rc out=$out"
fi

write_ceiling 5
check_against ""
if [[ "$rc" -eq 0 && "$out" == *"::notice::No lane base"* ]]; then
  ok "says that raises are not checked when the lane has no base"
else
  bad "says that raises are not checked when the lane has no base" "rc=$rc out=$out"
fi

ceilings_step="$(awk '
  /^  - / { step = "" }
  { step = step $0 "\n" }
  /check-performance-ceilings\.sh/ { printf "%s", step }
' "$ROOT/.github/actions/pr-require-checks/check-plugins/action.yml")"
if [[ "$ceilings_step" == *"DIFF_BASE: \${{ inputs.lane-base }}"* ]]; then
  ok "the Check Plugins step passes the lane base"
else
  bad "the Check Plugins step passes the lane base" "step=$ceilings_step"
fi

test_harness::report
