#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/resolve-hook-times-scope.sh scripts/lib/plugin-hook-assets.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/pr-require-checks/resolve-hook-times-scope.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
repo="$TMP/repo"
g() { git -C "$repo" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }

mkdir -p "$repo/scripts/lib" "$repo/plugins/demo/git-hooks"
cp "$ROOT/scripts/lib/plugin-hook-assets.sh" "$repo/scripts/lib/"
printf '{"entries":[{"assets":["scripts/used.sh"]}]}\n' >"$repo/plugins/demo/git-hooks/entries.json"
git init -q "$repo"
g add -A && g commit -q -m base || exit 2

expect() {
  local want="$1" event="$2" path="$3" got
  mkdir -p "$(dirname "$repo/$path")"
  echo change >>"$repo/$path"
  g add -A && g commit -q -m change || exit 2
  : >"$TMP/out"
  (cd "$repo" && GITHUB_EVENT_NAME="$event" DIFF_BASE='' GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT")
  got="$(cat "$TMP/out")"
  if [[ "$got" == "applies=$want" ]]; then
    ok "$event that changes $path: applies=$want"
  else
    fail "$event that changes $path: expected applies=$want, got $got"
  fi
}

expect true pull_request lefthook.yml
expect true merge_group .lefthook/pre-commit/x.sh
expect true pull_request plugins/demo/git-hooks/x.sh
expect true pull_request plugins/demo/scripts/used.sh
expect true pull_request lib/x.sh
expect false pull_request plugins/demo/scripts/unused.sh
expect false pull_request lib/references/x.md
expect false pull_request lib/x.test.sh
expect true schedule README.md

test_harness::report
