#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-markdown.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-markdown.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

init_repo() {
  local dir="$1"
  rm -rf "$dir"
  mkdir -p "$dir"
  (
    cd "$dir" || exit 1
    git init -q -b main
    git config user.name test
    git config user.email test@example.com
    printf 'hi\n' >README.md
    git add README.md
    git commit -q -m init
  )
}

run_select() {
  local dir="$1" base="$2"
  : >"$TMP/out"
  (
    cd "$dir" || exit 1
    DIFF_BASE="$base" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
  )
}

init_repo "$TMP/r1"
(
  cd "$TMP/r1" || exit 1
  base=$(git rev-parse HEAD)
  mkdir -p docs
  printf 'a\n' >docs/guide.md
  printf 'b\n' >docs/notes.md
  git add docs/guide.md docs/notes.md
  git commit -q -m md
  printf '%s' "$base" >"$TMP/base"
)
run_select "$TMP/r1" "$(cat "$TMP/base")"
if grep -qxF 'globs=docs/guide.md docs/notes.md ' "$TMP/out"; then
  ok "narrows globs to changed markdown files when safe"
else
  bad "narrows globs to changed markdown files when safe" "out=$(cat "$TMP/out")"
fi

init_repo "$TMP/r2"
(
  cd "$TMP/r2" || exit 1
  base=$(git rev-parse HEAD)
  printf 'code\n' >app.py
  git add app.py
  git commit -q -m py
  printf '%s' "$base" >"$TMP/base"
)
run_select "$TMP/r2" "$(cat "$TMP/base")"
if grep -qxF 'globs=README.md' "$TMP/out"; then
  ok "selects README.md when diff changes no markdown"
else
  bad "selects README.md when diff changes no markdown" "out=$(cat "$TMP/out")"
fi

init_repo "$TMP/r3"
(
  cd "$TMP/r3" || exit 1
  base=$(git rev-parse HEAD)
  mkdir -p .github/workflows
  printf 'name: ci\n' >.github/workflows/pr-require-checks.yml
  printf 'a\n' >docs.md
  git add .github/workflows/pr-require-checks.yml docs.md
  git commit -q -m wf
  printf '%s' "$base" >"$TMP/base"
)
run_select "$TMP/r3" "$(cat "$TMP/base")"
if grep -qxF 'globs=**/*.md' "$TMP/out"; then
  ok "falls back to **/*.md when workflow changes"
else
  bad "falls back to **/*.md when workflow changes" "out=$(cat "$TMP/out")"
fi

init_repo "$TMP/r4"
(
  cd "$TMP/r4" || exit 1
  base=$(git rev-parse HEAD)
  mkdir -p .github/scripts/pr-require-checks
  printf '#!/usr/bin/env bash\n' >.github/scripts/pr-require-checks/select-changed-markdown.sh
  git add .github/scripts/pr-require-checks/select-changed-markdown.sh
  git commit -q -m selector
  printf '%s' "$base" >"$TMP/base"
)
run_select "$TMP/r4" "$(cat "$TMP/base")"
if grep -qxF 'globs=**/*.md' "$TMP/out"; then
  ok "falls back to **/*.md when select-changed-markdown.sh changes"
else
  bad "falls back to **/*.md when select-changed-markdown.sh changes" "out=$(cat "$TMP/out")"
fi

run_select "$TMP/r1" ""
if grep -qxF 'globs=**/*.md' "$TMP/out"; then
  ok "falls back to **/*.md when DIFF_BASE is empty"
else
  bad "falls back to **/*.md when DIFF_BASE is empty" "out=$(cat "$TMP/out")"
fi

test_harness::report
