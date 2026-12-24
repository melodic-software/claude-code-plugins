#!/usr/bin/env bash
# test-scope: plugins/attribution/skills/audit/scripts/emit-findings.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

cp "$SCRIPT_DIR/emit-findings.sh" "$SCRIPT_DIR/lib.sh" "$TMP/"
out="$(bash "$TMP/emit-findings.sh" --help 2>&1)"
got="$?|$out"
if [[ "$got" == *"2|emit-findings.sh: cannot read $TMP/declared-tier.jq"* ]]; then
  echo "PASS: a copy without its programs refuses to run and names the missing one"
else
  printf 'FAIL: a copy without its programs refuses to run and names the missing one (got: %s)\n' "$got" >&2
  exit 1
fi
