#!/usr/bin/env bash
# test-scope: plugins/github/*
set -uo pipefail
unset RUNNER_TEMP GITHUB_ACTIONS

[[ "${BASH_VERSINFO[0]}" -ge 4 ]] || {
  echo "SKIP: bash 4+ required (mapfile)" >&2
  exit 0
}

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AREAS="$PLUGIN_DIR/reference/areas.md"
RECIPES_DIR="$PLUGIN_DIR/reference/recipes"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

sweep() {
  local ok_msg="$1" fail_msg="$2" hits rc=0
  shift 2
  hits=$("$@" 2>&1) || rc=$?
  if ((rc == 1)); then
    ok "$ok_msg"
  else
    fail "$fail_msg"$'\n'"$hits"
  fi
}

expect_same_lines() {
  local ok_msg="$1" fail_msg="$2" diff_out
  diff_out=$(diff "$3" "$4" || true)
  if [[ -z "$diff_out" ]]; then
    ok "$ok_msg"
  else
    fail "$fail_msg"$'\n'"$diff_out"
  fi
}

SELF_EXCLUDE=(--exclude="$(basename "${BASH_SOURCE[0]}")")
sweep "D4: no baked API endpoints" "D4 endpoint pattern found:" \
  grep -rEn "${SELF_EXCLUDE[@]}" "api\.github\.com|/orgs/\{|/repos/\{|/enterprises/" "$PLUGIN_DIR"

sweep "D4: no shipped prices" "D4 price pattern found:" \
  grep -rEn "${SELF_EXCLUDE[@]}" '\$[0-9]' "$PLUGIN_DIR"

sweep "D4: no scope names in shipped prose" "scope token in shipped prose:" \
  grep -r -E -i -n "admin:(org|enterprise)|read:(org|user|packages)|write:(org|packages)|manage_billing|repo:status" \
  "$PLUGIN_DIR" --include='*.md'

sweep "agnosticism: no publisher/org/tool assumptions in prose" "agnosticism violation:" \
  grep -riEn "melodic|medley|github-iac|pulumi" "$PLUGIN_DIR" --include='*.md'

mapfile -t disk_recipes < <(find "$RECIPES_DIR" -maxdepth 1 -type f -name '*.md' -printf '%f\n' | sort)
mapfile -t linked_recipes < <(grep -oE 'recipes/[a-z0-9-]+\.md' "$AREAS" | sed 's|^recipes/||' | sort -u)
expect_same_lines "recipe links: areas.md links every recipe under reference/recipes/" \
  "recipe links mismatch (disk vs areas.md):" \
  <(printf '%s\n' "${disk_recipes[@]}") <(printf '%s\n' "${linked_recipes[@]}")

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
