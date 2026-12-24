#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKFILL="$SCRIPT_DIR/backfill-capability-tier-labels.sh"
# shellcheck source=../lib/gh-seam-test-helpers.sh
source "$SCRIPT_DIR/../lib/gh-seam-test-helpers.sh"

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

out="$(bash "$BACKFILL" check --repo 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == "ERROR: --repo needs a value" ]]; then
  pass "--repo without a value is named"
else
  fail "--repo without a value: rc=$rc out=$out"
fi

STUB_BIN="$(mktemp -d)"
trap 'rm -rf "$STUB_BIN"' EXIT
cat >"$STUB_BIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "issue" && "$2" == "list" ]]; then
  printf '%s\n' '[]'
  exit 0
fi
if [[ "$1" == "label" && "$2" == "list" ]]; then
  printf '%s\n' '[{"name":"capability-tier: frontier"}]'
  exit 0
fi
echo "unexpected gh invocation: $*" >&2
exit 1
EOF
chmod +x "$STUB_BIN/gh"

mkdir "$STUB_BIN/nogh"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v dirname)" >"$STUB_BIN/nogh/dirname"
chmod +x "$STUB_BIN/nogh/dirname"
out="$(PATH="$STUB_BIN/nogh" "$BASH" "$BACKFILL" apply --dry-run 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == "ERROR: gh required for backfill" ]]; then
  pass "apply without gh on PATH exits 1 and names gh"
else
  fail "apply without gh on PATH: rc=$rc out=$out"
fi

out="$(PATH="$STUB_BIN:$PATH" bash "$BACKFILL" check 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" != *"unbound variable"* ]]; then
  pass "check without --repo expands empty repo_args without aborting"
else
  fail "check without --repo must not abort on empty repo_args: rc=$rc out=$out"
fi

out="$(PATH="$STUB_BIN:$PATH" bash "$BACKFILL" apply --dry-run --yes 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" != *"unbound variable"* && "$out" == *"No legacy frontier-tier body stamps need backfill."* ]]; then
  pass "apply without --repo expands empty repo_args without aborting"
else
  fail "apply without --repo must not abort on empty repo_args: rc=$rc out=$out"
fi

out="$(PATH="$STUB_BIN:$PATH" bash "$BACKFILL" check --repo owner/repo 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" != *"unbound variable"* ]]; then
  pass "check with --repo still expands a populated repo_args"
else
  fail "check with --repo must still succeed: rc=$rc out=$out"
fi

for mode in check apply; do
  out="$(run_under_gh_cool_down "$STUB_BIN/cool" bash "$BACKFILL" "$mode" --repo owner/repo 2>/dev/null)"
  rc=$?
  if [[ $rc -eq 75 && -z "$out" && ! -e "$STUB_BIN/cool/gh-called" ]]; then
    pass "a live GitHub cool-down: $mode exits 75 and gh goes through lib/gh.sh, not called"
  else
    fail "a live GitHub cool-down: $mode: want rc=75, no output and no gh call: rc=$rc out=$out calls=$(cat "$STUB_BIN/cool/gh-called" 2>/dev/null)"
  fi
done

mkdir "$STUB_BIN/nolist"
sed 's/^  printf .*\[\].*$/  exit 1/' "$STUB_BIN/gh" >"$STUB_BIN/nolist/gh"
chmod +x "$STUB_BIN/nolist/gh"
for mode in check apply; do
  out="$(PATH="$STUB_BIN/nolist:$PATH" bash "$BACKFILL" "$mode" --yes 2>/dev/null)"
  rc=$?
  if [[ $rc -ne 0 && -z "$out" ]]; then
    pass "$mode: a failed issue list exits non-zero instead of reporting no candidates"
  else
    fail "$mode: a failed issue list must not read as no candidates: rc=$rc out=$out"
  fi
done

if [[ "$FAILED" -eq 0 ]]; then
  exit 0
fi
exit 1
