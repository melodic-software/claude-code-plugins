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

RULE_BUNDLE_DIR=.github/scripts/pr-merge
RULE_BUNDLE_MANIFEST="$RULE_BUNDLE_DIR/rule-bundle.json"
PRE_MANIFEST_RULE_FILES=(merge-holds.mjs hold-path-classes.json)

CONFIG_PATHS=(
  config/work-items.yaml
  docs/conventions/work-items.yaml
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

copy_from_base() {
  mkdir -p "$TARGET_DIR/$(dirname "$1")"
  git -C "$repo" show "$BASE_SHA:$1" >"$TARGET_DIR/$1"
}

rule_files=("${PRE_MANIFEST_RULE_FILES[@]}")
if git -C "$repo" cat-file -e "$BASE_SHA:$RULE_BUNDLE_MANIFEST" 2>/dev/null; then
  listed="$(git -C "$repo" show "$BASE_SHA:$RULE_BUNDLE_MANIFEST" | jq -er '
    if type == "array" and length > 0
      and all(.[]; type == "string" and test("^[A-Za-z0-9_-][A-Za-z0-9_.-]*(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*$"))
    then .[] else error("not a list of relative file paths") end')" || {
    echo "::error::$RULE_BUNDLE_MANIFEST at $BASE_SHA does not list the merge-hold rule files." >&2
    exit 1
  }
  mapfile -t rule_files <<<"$listed"
fi

rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"

for rel in "${CONFIG_PATHS[@]}"; do
  if git -C "$repo" cat-file -e "$BASE_SHA:$rel" 2>/dev/null; then
    copy_from_base "$rel"
  fi
done

for file in "${rule_files[@]}"; do
  if ! git -C "$repo" cat-file -e "$BASE_SHA:$RULE_BUNDLE_DIR/$file" 2>/dev/null; then
    echo "::error::merge-hold rule file '$RULE_BUNDLE_DIR/$file' is missing at $BASE_SHA." >&2
    exit 1
  fi
  copy_from_base "$RULE_BUNDLE_DIR/$file"
done
