#!/usr/bin/env bash
# test-scope: plugins/mcp-tools/skills/audit-posture/scripts/inventory.sh plugins/mcp-tools/skills/audit-posture/scripts/*.jq
set -uo pipefail

unset CLAUDE_PROJECT_DIR CLAUDE_CONFIG_DIR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

FAILED=0
for missing in "$SCRIPT_DIR"/*.jq; do
  name="${missing##*/}"
  copy="$TMP/without-$name"
  mkdir "$copy"
  cp "$SCRIPT_DIR/inventory.sh" "$copy/"
  for program in "$SCRIPT_DIR"/*.jq; do
    [[ "$program" == "$missing" ]] || cp "$program" "$copy/"
  done
  out="$(bash "$copy/inventory.sh" 2>&1)"
  got="$?|$out"
  if [[ "$got" == "2|inventory.sh: cannot read $copy/$name" ]]; then
    printf 'PASS: a copy without %s refuses to run and names it\n' "$name"
  else
    printf 'FAIL: a copy without %s refuses to run and names it (got: %s)\n' "$name" "$got" >&2
    FAILED=$((FAILED + 1))
  fi
done

[[ "$FAILED" -eq 0 ]]
