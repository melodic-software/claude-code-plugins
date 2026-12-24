#!/usr/bin/env bash
# test-scope: scripts/lib/merge-group-diff.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LIB="$ROOT/scripts/lib/merge-group-diff.sh"

# shellcheck source=test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

# shellcheck source=merge-group-diff.sh
. "$LIB"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

repo="$TMP/repo"
mkdir -p "$repo/plugins/alpha/skills/demo" "$repo/plugins/beta/hooks" "$repo/docs"
git -C "$repo" init -q -b main
printf 'alpha\n' >"$repo/plugins/alpha/skills/demo/SKILL.md"
printf 'beta\n' >"$repo/plugins/beta/hooks/hooks.json"
printf 'old\n' >"$repo/docs/removed.md"
git -C "$repo" add -A
git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "base"
base_sha="$(git -C "$repo" rev-parse HEAD)"

printf 'alpha updated\n' >"$repo/plugins/alpha/skills/demo/SKILL.md"
rm -f "$repo/docs/removed.md"
printf 'new doc\n' >"$repo/docs/added.md"
git -C "$repo" add -A
git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "change"

if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="$base_sha" mg_diff::load
  mg_diff::check_gate '^plugins/alpha/'
  alpha_match="$MG_DIFF_MATCHED"
  mg_diff::check_gate '^plugins/beta/'
  beta_match="$MG_DIFF_MATCHED"
  if [[ "$MG_DIFF_ACTIVE" -eq 1 && "$alpha_match" -eq 1 && "$beta_match" -eq 0 ]] &&
    [[ "$(mg_diff::changed_plugins)" == "plugins/alpha/" ]] &&
    [[ "$(mg_diff::existing_changed_files | LC_ALL=C sort)" == $'docs/added.md\nplugins/alpha/skills/demo/SKILL.md' ]]; then
    exit 0
  fi
  echo "active=$MG_DIFF_ACTIVE alpha=$alpha_match beta=$beta_match plugins=$(mg_diff::changed_plugins)" >&2
  exit 1
); then
  ok "mg_diff activates on merge_group with valid DIFF_BASE and scopes matches, plugins, and existing files"
else
  bad "mg_diff activates on merge_group with valid DIFF_BASE and scopes matches, plugins, and existing files"
fi

if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=pull_request DIFF_BASE="$base_sha" mg_diff::load
  mg_diff::check_gate '^plugins/beta/'
  [[ "$MG_DIFF_ACTIVE" -eq 0 && "$MG_DIFF_MATCHED" -eq 1 ]]
); then
  ok "mg_diff stays inactive on pull_request and fails closed to matched"
else
  bad "mg_diff stays inactive on pull_request and fails closed to matched"
fi

if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="0000000000000000000000000000000000000000" mg_diff::load
  mg_diff::check_gate '^plugins/beta/'
  [[ "$MG_DIFF_ACTIVE" -eq 0 && "$MG_DIFF_MATCHED" -eq 1 ]]
); then
  ok "mg_diff fails closed when DIFF_BASE is unresolvable on merge_group"
else
  bad "mg_diff fails closed when DIFF_BASE is unresolvable on merge_group"
fi

if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="" mg_diff::load
  mg_diff::check_gate '^plugins/beta/'
  [[ "$MG_DIFF_ACTIVE" -eq 0 && "$MG_DIFF_MATCHED" -eq 1 ]]
); then
  ok "mg_diff fails closed when DIFF_BASE is empty on merge_group"
else
  bad "mg_diff fails closed when DIFF_BASE is empty on merge_group"
fi

mkdir -p "$repo/.github/actions/pr-require-checks/test-bash" "$repo/.github/actions/pr-require-checks/lint-repo"
printf 'name: Test Bash\n' >"$repo/.github/actions/pr-require-checks/test-bash/action.yml"
git -C "$repo" add .github/actions/pr-require-checks/test-bash/action.yml
git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "test-bash only"
tb_base="$(git -C "$repo" rev-parse HEAD~1)"
if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="$tb_base" mg_diff::load
  mg_diff::check_gate '^docs/adr/'
  [[ "$MG_DIFF_ACTIVE" -eq 1 && "$MG_DIFF_MATCHED" -eq 0 ]]
); then
  ok "non-hygiene pr-require-checks action change does not trip global MG_DIFF_GLOBAL_WORKFLOW_RE"
else
  bad "non-hygiene pr-require-checks action change does not trip global MG_DIFF_GLOBAL_WORKFLOW_RE"
fi

printf 'name: Lint Repo\n' >"$repo/.github/actions/pr-require-checks/lint-repo/action.yml"
git -C "$repo" add .github/actions/pr-require-checks/lint-repo/action.yml
git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "lint-repo action"
lr_base="$(git -C "$repo" rev-parse HEAD~1)"
if (
  cd "$repo" || exit 1
  GITHUB_EVENT_NAME=merge_group DIFF_BASE="$lr_base" mg_diff::load
  mg_diff::check_gate '^docs/adr/'
  [[ "$MG_DIFF_ACTIVE" -eq 1 && "$MG_DIFF_MATCHED" -eq 1 ]]
); then
  ok "lint-repo action change still trips global MG_DIFF_GLOBAL_WORKFLOW_RE"
else
  bad "lint-repo action change still trips global MG_DIFF_GLOBAL_WORKFLOW_RE"
fi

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

test_harness::report
