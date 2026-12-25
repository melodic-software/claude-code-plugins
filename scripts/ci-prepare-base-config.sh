#!/usr/bin/env bash
set -euo pipefail

BASE_SHA="${BASE_SHA:?BASE_SHA is required}"
TARGET_DIR="${TARGET_DIR:?TARGET_DIR is required}"
BASE_DIR="${BASE_DIR:-}"
REPO_URL="${REPO_URL:-}"
GH_TOKEN="${GH_TOKEN:-}"
GITHUB_SERVER_URL="${GITHUB_SERVER_URL:-https://github.com}"

if [[ ! "$BASE_SHA" =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::base commit '$BASE_SHA' is not a 40-hex SHA." >&2
  exit 1
fi

PATHS=(
  config/work-items.yaml
  docs/conventions/work-items.yaml
  .github/scripts/pr-merge/merge-holds.mjs
  .github/scripts/pr-merge/hold-path-classes.json
  config/pr-pipeline.yaml
  docs/conventions/pr-pipeline.yaml
  config/source-control.yaml
  docs/conventions/source-control.yaml
)

tmp_repo=""
cleanup() {
  [[ -z "$tmp_repo" ]] || rm -rf "$tmp_repo"
}
trap cleanup EXIT

if [[ -n "$BASE_DIR" && -e "$BASE_DIR/.git" ]]; then
  repo="$BASE_DIR"
else
  if [[ -z "$REPO_URL" ]]; then
    echo "::error::no existing checkout at '${BASE_DIR:-<unset>}' and no REPO_URL to fetch $BASE_SHA." >&2
    exit 1
  fi
  tmp_repo="$(mktemp -d)"
  git init --quiet --bare "$tmp_repo"
  git -C "$tmp_repo" remote add origin "$REPO_URL"
  repo="$tmp_repo"
fi

if ! git -C "$repo" cat-file -e "$BASE_SHA^{commit}" 2>/dev/null; then
  auth=()
  if [[ -n "$GH_TOKEN" ]]; then
    b64="$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\r\n')"
    auth=(-c "http.${GITHUB_SERVER_URL}/.extraheader=AUTHORIZATION: basic ${b64}")
  fi
  git -C "$repo" "${auth[@]}" fetch --no-tags --depth=1 origin "$BASE_SHA"
fi

rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"

for rel in "${PATHS[@]}"; do
  if git -C "$repo" cat-file -e "$BASE_SHA:$rel" 2>/dev/null; then
    mkdir -p "$TARGET_DIR/$(dirname "$rel")"
    git -C "$repo" show "$BASE_SHA:$rel" >"$TARGET_DIR/$rel"
  fi
done
