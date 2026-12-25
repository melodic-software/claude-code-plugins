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
cat >"$TMP/repo/scripts/hook-census.test.sh" <<EOF
#!/usr/bin/env bash
printf 'census-test\n' >>"$TMP/calls.log"
exit "\${FAIL_TEST:-0}"
EOF
cat >"$TMP/repo/scripts/hook-census.sh" <<EOF
#!/usr/bin/env bash
printf 'census %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/lizard" <<'EOF'
#!/usr/bin/env bash
echo "1.17.10"
EOF
cat >"$TMP/bin/python3" <<EOF
#!/usr/bin/env bash
printf 'python3 %s\n' "\$*" >>"$TMP/calls.log"
exit "\${FAIL_RATCHET:-0}"
EOF
chmod +x "$TMP/repo/scripts/hook-census.test.sh" "$TMP/repo/scripts/hook-census.sh" "$TMP/bin/lizard" "$TMP/bin/python3"

: >"$TMP/calls.log"
out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'census-test' "$TMP/calls.log" &&
  grep -qxF 'census --versions' "$TMP/calls.log" &&
  grep -qxF 'python3 lib/ratchet.py check --file .performance/ratchets.json' "$TMP/calls.log" &&
  grep -qF 'lizard 1.17.10' <<<"$out"; then
  ok "runs hook-census test/versions, logs lizard version, and checks performance ratchets"
else
  bad "runs hook-census test/versions, logs lizard version, and checks performance ratchets" "rc=$rc out=$out"
fi

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" FAIL_RATCHET=1 bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 0 ]]; then
  bad "fails when ratchet check fails" "rc=$rc"
else
  ok "fails when ratchet check fails"
fi

rm "$TMP/bin/python3"
mkdir -p "$TMP/repo/lib"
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
