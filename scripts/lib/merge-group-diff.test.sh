#!/usr/bin/env bash
# test-scope: scripts/lib/merge-group-diff.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LIB="$ROOT/scripts/lib/merge-group-diff.sh"

# shellcheck source=../test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

# shellcheck source=test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

# shellcheck source=merge-group-diff.sh
. "$LIB"

slow_gate=vocabulary
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

gate_state() (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME="$1" DIFF_BASE="$2" mg_diff::load
  mg_diff::check_gate "${4:-$slow_gate}" "$3"
  printf '%s %s' "$MG_DIFF_ACTIVE" "$MG_DIFF_MATCHED"
)

expect_state() {
  local label="$1" want="$2" got
  shift 2
  got="$(gate_state "$@")"
  if [[ "$got" == "$want" ]]; then
    ok "$label"
  else
    bad "$label" "want active and matched '$want', got '$got'"
  fi
}

repo="$TMP/repo"
mkdir -p "$repo/plugins/alpha/skills/demo" "$repo/plugins/beta/hooks" "$repo/docs"
git_init_test_repo "$repo" || exit 2
printf 'alpha\n' >"$repo/plugins/alpha/skills/demo/SKILL.md"
printf 'beta\n' >"$repo/plugins/beta/hooks/hooks.json"
printf 'old\n' >"$repo/docs/removed.md"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "base"
base_sha="$(git -C "$repo" rev-parse HEAD)"

printf 'alpha updated\n' >"$repo/plugins/alpha/skills/demo/SKILL.md"
rm -f "$repo/docs/removed.md"
printf 'new doc\n' >"$repo/docs/added.md"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "change"

if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="$base_sha" mg_diff::load
  mg_diff::check_gate "$slow_gate" '^plugins/alpha/'
  alpha_match="$MG_DIFF_MATCHED"
  mg_diff::check_gate "$slow_gate" '^plugins/beta/'
  beta_match="$MG_DIFF_MATCHED"
  if [[ "$MG_DIFF_ACTIVE" -eq 1 && "$alpha_match" -eq 1 && "$beta_match" -eq 0 ]] &&
    [[ "$(mg_diff::changed_plugins)" == "plugins/alpha/" ]] &&
    [[ "$(mg_diff::existing_changed_files | tr '\0' '\n' | LC_ALL=C sort)" == $'docs/added.md\nplugins/alpha/skills/demo/SKILL.md' ]]; then
    exit 0
  fi
  echo "active=$MG_DIFF_ACTIVE alpha=$alpha_match beta=$beta_match plugins=$(mg_diff::changed_plugins)" >&2
  exit 1
); then
  ok "mg_diff activates on merge_group with valid DIFF_BASE and scopes matches, plugins, and existing files"
else
  bad "mg_diff activates on merge_group with valid DIFF_BASE and scopes matches, plugins, and existing files"
fi

no_commit=0000000000000000000000000000000000000000
while read -r want event base gate pattern label; do
  [[ "$base" == none ]] && base=""
  expect_state "$label" "${want/,/ }" "$event" "$base" "$pattern" "$gate"
done <<EOF
1,1 pull_request $base_sha $slow_gate ^plugins/alpha/ a slow gate runs on pull_request when its input changed
1,0 pull_request $base_sha $slow_gate ^plugins/beta/ a slow gate is skipped on pull_request when no input changed
1,1 pull_request $base_sha adr-numbers ^plugins/beta/ a fast gate runs on pull_request when no input changed
0,1 pull_request $no_commit $slow_gate ^plugins/beta/ a slow gate runs on pull_request when the diff cannot be read
0,1 pull_request none $slow_gate ^plugins/beta/ a slow gate runs on pull_request when the base is missing
0,1 schedule $base_sha $slow_gate ^plugins/beta/ a slow gate runs on schedule
0,1 workflow_dispatch $base_sha $slow_gate ^plugins/beta/ a slow gate runs on workflow_dispatch
1,0 merge_group $base_sha adr-numbers ^plugins/beta/ a fast gate is skipped on merge_group when no input changed
EOF

expect_state "mg_diff fails closed when DIFF_BASE is unresolvable on merge_group" '0 1' \
  merge_group "0000000000000000000000000000000000000000" '^plugins/beta/'

expect_state "mg_diff fails closed when DIFF_BASE is empty on merge_group" '0 1' \
  merge_group "" '^plugins/beta/'

mkdir -p "$repo/.github/actions/pr-require-checks/test-bash" "$repo/.github/actions/pr-require-checks/lint-repo"
printf 'name: Test Bash\n' >"$repo/.github/actions/pr-require-checks/test-bash/action.yml"
git_test_config "$repo" add .github/actions/pr-require-checks/test-bash/action.yml
git_test_config "$repo" commit -q -m "test-bash only"
tb_base="$(git -C "$repo" rev-parse HEAD~1)"
expect_state "non-hygiene pr-require-checks action change does not trip global MG_DIFF_GLOBAL_WORKFLOW_RE" '1 0' \
  merge_group "$tb_base" '^docs/adr/'

printf 'name: Lint Repo\n' >"$repo/.github/actions/pr-require-checks/lint-repo/action.yml"
git_test_config "$repo" add .github/actions/pr-require-checks/lint-repo/action.yml
git_test_config "$repo" commit -q -m "lint-repo action"
lr_base="$(git -C "$repo" rev-parse HEAD~1)"
expect_state "lint-repo action change still trips global MG_DIFF_GLOBAL_WORKFLOW_RE" '1 1' \
  merge_group "$lr_base" '^docs/adr/'

if (
  cd "$repo" || exit 1
  export DIFF_BASE="$base_sha"
  mg_diff::unchanged_since_base plugins/beta/ && ! mg_diff::unchanged_since_base plugins/alpha/ || exit 1
  DIFF_BASE=0000000000000000000000000000000000000000
  ! mg_diff::unchanged_since_base plugins/beta/ 2>/dev/null || exit 1
  DIFF_BASE=""
  ! mg_diff::unchanged_since_base plugins/beta/
); then
  ok "unchanged_since_base is true only when the diff succeeds and lists nothing"
else
  bad "unchanged_since_base is true only when the diff succeeds and lists nothing"
fi

mkdir -p "$repo/scripts/lib"
printf 'awk -f scripts/lib/scan.awk\n. scripts/lib/rows.sh\n' >"$repo/scripts/check-demo.sh"
printf 'jq -f scripts/lib/rows.jq\n' >"$repo/scripts/lib/rows.sh"
printf '1\n' | tee "$repo/scripts/lib/scan.awk" "$repo/scripts/lib/rows.jq" >"$repo/scripts/lib/unread.awk"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "checker with helper files"

after_edit_of() (
  cd "$repo" || exit 1
  DIFF_BASE="$(git rev-parse HEAD)"
  export DIFF_BASE GITHUB_EVENT_NAME="$event"
  if [[ "${2:-}" == delete ]]; then rm "$1"; else printf '2\n' >>"$1"; fi
  git_test_config "$repo" commit -q -a -m "edit $1"
  mg_diff::load
  mg_diff::run_gate "$slow_gate" "demo input" '^docs/adr/' echo ran scripts/check-demo.sh
  if mg_diff::unchanged_since_base docs/adr scripts/check-demo.sh; then echo unchanged; else echo changed; fi
)
for event in merge_group pull_request; do
  for helper in scan.awk rows.sh rows.jq; do
    out="$(after_edit_of "scripts/lib/$helper")"
    if [[ "$out" == $'ran scripts/check-demo.sh\nchanged' ]]; then
      ok "a changed $helper runs the gate of the checker that reads it on $event"
    else
      bad "a changed $helper runs the gate of the checker that reads it on $event" "$out"
    fi
  done
  out="$(after_edit_of scripts/lib/unread.awk)"
  if [[ "$out" == *"skipping $slow_gate on $event."*$'\nunchanged' ]]; then
    ok "a changed file that the checker does not read leaves its gate skipped on $event"
  else
    bad "a changed file that the checker does not read leaves its gate skipped on $event" "$out"
  fi
done
out="$(after_edit_of scripts/lib/scan.awk delete)"
if [[ "$out" == $'ran scripts/check-demo.sh\nchanged' ]]; then
  ok "a deleted program runs the gate of the checker that still names it on $event"
else
  bad "a deleted program runs the gate of the checker that still names it on $event" "$out"
fi

git -C "$repo" mv plugins/beta/hooks/hooks.json docs/moved.json
printf 'accent\n' >"$repo/docs/café.md"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "move and accent"
moved_base="$(git -C "$repo" rev-parse HEAD~1)"
expect_state "a file moved out of a gate's inputs counts as a changed input" '1 1' \
  pull_request "$moved_base" '^plugins/beta/'
expect_state "a changed file with a non-ASCII name matches its directory" '1 1' \
  pull_request "$moved_base" '^docs/caf'

escaped_name=$'docs/quote" back\\end\nnew line.md'
printf 'escaped\n' >"$repo/$escaped_name"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "name that git escapes"
escaped_base="$(git -C "$repo" rev-parse HEAD~1)"
expect_state "a changed file whose name git escapes matches its directory" '1 1' \
  pull_request "$escaped_base" '^docs/quote'
expect_state "a changed file whose name git escapes matches its extension" '1 1' \
  pull_request "$escaped_base" '\.md$'
listed_name="$(
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=pull_request DIFF_BASE="$escaped_base" mg_diff::load
  mapfile -d '' -t listed < <(mg_diff::existing_changed_files)
  printf '%s' "${#listed[@]} ${listed[0]:-}"
)"
if [[ "$listed_name" == "1 $escaped_name" ]]; then
  ok "a changed file whose name git escapes is listed under its real name"
else
  bad "a changed file whose name git escapes is listed under its real name" "$listed_name"
fi

test_harness::report
