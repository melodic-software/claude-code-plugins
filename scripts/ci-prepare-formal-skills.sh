#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="${BASE_DIR:?BASE_DIR is required}"
TARGET_DIR="${TARGET_DIR:?TARGET_DIR is required}"
TARGET_SHA="${TARGET_SHA:?TARGET_SHA is required}"
DEFAULT_BRANCH="${DEFAULT_BRANCH:?DEFAULT_BRANCH is required}"
GH_TOKEN="${GH_TOKEN:-}"
GITHUB_SERVER_URL="${GITHUB_SERVER_URL:-https://github.com}"

if [[ ! -e "$BASE_DIR/.git" ]]; then
  echo "::error::formal-skills preparation requires an existing git checkout at $BASE_DIR." >&2
  exit 1
fi
if [[ ! "$TARGET_SHA" =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::target commit '$TARGET_SHA' is not a 40-hex SHA." >&2
  exit 1
fi

git_fetch() {
  local -a auth=()
  if [[ -n "$GH_TOKEN" ]]; then
    local b64
    b64="$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\r\n')"
    auth=(-c "http.${GITHUB_SERVER_URL}/.extraheader=AUTHORIZATION: basic ${b64}")
  fi
  git -C "$BASE_DIR" "${auth[@]}" fetch "$@"
}

git -C "$BASE_DIR" worktree remove --force "$TARGET_DIR" 2>/dev/null || rm -rf "$TARGET_DIR"

if [[ "$(git -C "$BASE_DIR" rev-parse --is-shallow-repository 2>/dev/null || echo false)" == "true" ]]; then
  git_fetch --no-tags --filter=blob:none --unshallow origin \
    "refs/heads/$DEFAULT_BRANCH:refs/remotes/origin/$DEFAULT_BRANCH"
else
  git_fetch --no-tags --filter=blob:none origin \
    "refs/heads/$DEFAULT_BRANCH:refs/remotes/origin/$DEFAULT_BRANCH"
fi

if ! git -C "$BASE_DIR" cat-file -e "$TARGET_SHA^{commit}" 2>/dev/null; then
  git_fetch --no-tags --filter=blob:none origin "$TARGET_SHA"
fi

git -C "$BASE_DIR" worktree add --no-checkout --detach "$TARGET_DIR" "$TARGET_SHA"
git -C "$TARGET_DIR" sparse-checkout init --no-cone
git -C "$TARGET_DIR" sparse-checkout set --no-cone '/.claude/skills/'
git -C "$TARGET_DIR" checkout --quiet --detach "$TARGET_SHA"
