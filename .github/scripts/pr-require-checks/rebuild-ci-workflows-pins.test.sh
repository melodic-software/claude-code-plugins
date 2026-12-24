#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/rebuild-ci-workflows-pins.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/rebuild-ci-workflows-pins.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

mkdir -p "$TMP/pins" "$TMP/rt" "$TMP/src"
git -C "$TMP/src" init -q
git -C "$TMP/src" config user.email test@example.invalid
git -C "$TMP/src" config user.name Test
printf 'ok\n' >"$TMP/src/file.txt"
git -C "$TMP/src" add file.txt
git -C "$TMP/src" commit -q -m "seed"
valid_sha="$(git -C "$TMP/src" rev-parse HEAD)"

cp -R "$TMP/src" "$TMP/pins/$valid_sha"
touch "$TMP/pins/$valid_sha/ready"
mkdir -p "$TMP/pins/$valid_sha/extra-junk"

missing_ready="1111111111111111111111111111111111111111"
cp -R "$TMP/src" "$TMP/pins/$missing_ready"

mkdir -p "$TMP/pins/not-a-sha"
touch "$TMP/pins/not-a-sha/ready"

out="$(RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" "$TMP/pins" 2>&1)"
rc=$?
restored="$(cat "$TMP/rt/pins-restored.txt")"
if [[ "$rc" -eq 0 && "$restored" == "$valid_sha" ]] &&
  [[ -f "$TMP/pins/$valid_sha/ready" && ! -e "$TMP/pins/$valid_sha/extra-junk" ]] &&
  [[ ! -e "$TMP/pins/$missing_ready" && ! -e "$TMP/pins/not-a-sha" ]] &&
  grep -qF "::notice::dropped restored pin $missing_ready:" <<<"$out" &&
  grep -qF "::notice::dropped restored pin not-a-sha:" <<<"$out"; then
  ok "rebuilds valid pin from checked objects, drops invalid entries, and lists restored pins"
else
  bad "rebuilds valid pin from checked objects, drops invalid entries, and lists restored pins" "rc=$rc restored=$restored out=$out"
fi

test_harness::report
