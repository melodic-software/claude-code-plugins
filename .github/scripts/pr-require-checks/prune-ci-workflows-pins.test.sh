#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/prune-ci-workflows-pins.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/prune-ci-workflows-pins.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/rt"
: >"$TMP/out"
RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" "$TMP/missing"
rc=$?
if [[ "$rc" -eq 0 && ! -s "$TMP/out" ]]; then
  ok "exits 0 with no output when pin cache directory is absent"
else
  bad "exits 0 with no output when pin cache directory is absent" "rc=$rc"
fi

mkdir -p "$TMP/pins/sha1" "$TMP/pins/sha2"
printf 'sha1\nsha2\n' >"$TMP/rt/pins-restored.txt"
: >"$TMP/out"
RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" "$TMP/pins"
rc=$?
if [[ "$rc" -eq 0 && ! -s "$TMP/out" ]]; then
  ok "exits 0 without marking new=true when all pins were already restored"
else
  bad "exits 0 without marking new=true when all pins were already restored" "rc=$rc out=$(cat "$TMP/out")"
fi

rm -rf "$TMP/pins"
mkdir -p "$TMP/pins"
: >"$TMP/rt/pins-restored.txt"
for i in $(seq -w 1 22); do
  mkdir -p "$TMP/pins/pin-$i"
  touch -t "2026010100$i" "$TMP/pins/pin-$i"
done
: >"$TMP/out"
RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" "$TMP/pins"
rc=$?
remaining="$(find "$TMP/pins" -mindepth 1 -maxdepth 1 | wc -l)"
if [[ "$rc" -eq 0 && "$remaining" -eq 20 ]] &&
  [[ ! -e "$TMP/pins/pin-01" && ! -e "$TMP/pins/pin-02" && -d "$TMP/pins/pin-22" ]] &&
  grep -qxF 'new=true' "$TMP/out"; then
  ok "prunes oldest pins down to 20 newest and sets new=true when new pins exist"
else
  bad "prunes oldest pins down to 20 newest and sets new=true when new pins exist" "rc=$rc remaining=$remaining"
fi

test_harness::report
