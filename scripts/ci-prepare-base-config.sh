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
RULE_MODULE_DIR="$RULE_BUNDLE_DIR/merge-holds"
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
tmp_manifest=""
cleanup() {
  [[ -z "$tmp_repo" ]] || rm -rf "$tmp_repo"
  [[ -z "$tmp_manifest" ]] || rm -f "$tmp_manifest"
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

reject() {
  echo "::error::$1" >&2
  exit 1
}

find_tree_entry() {
  tree_entry="$(git -C "$repo" ls-tree --full-tree "$BASE_SHA" -- "$1")" ||
    reject "'$1' could not be inspected at $BASE_SHA."
}

find_regular_file() {
  local mode
  find_tree_entry "$1"
  read -r mode _ blob _ <<<"$tree_entry"
  case "$mode" in
    '' | 100644 | 100755) ;;
    *) reject "'$1' at $BASE_SHA has Git mode $mode, not a regular file's." ;;
  esac
}

read_blob() {
  git -C "$repo" cat-file blob "$blob" >"$2" || reject "'$1' could not be read at $BASE_SHA."
}

copy_from_base() {
  mkdir -p "$TARGET_DIR/$(dirname "$1")"
  read_blob "$1" "$TARGET_DIR/$1"
}

find_regular_file "$RULE_BUNDLE_MANIFEST"
if [[ -n "$blob" ]]; then
  tmp_manifest="$(mktemp)"
  read_blob "$RULE_BUNDLE_MANIFEST" "$tmp_manifest"
  listed="$(jq -rs --rawfile text "$tmp_manifest" '
    ($text | startswith("\ufeff")) as $has_byte_order_mark
    | if length == 1 and ($has_byte_order_mark | not)
      and (.[0] | type == "array"
        and all(.[]; type == "string" and test("\\A[A-Za-z0-9_-][A-Za-z0-9_.-]*(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*\\z"))
        and any(.[]; . == "merge-holds.mjs")
        and (unique | length) == length)
    then .[0][] else error("not one list of distinct relative file paths with merge-holds.mjs") end' "$tmp_manifest")" ||
    reject "$RULE_BUNDLE_MANIFEST at $BASE_SHA does not list the merge-hold rule files."
  mapfile -t rule_files <<<"$listed"
else
  find_tree_entry "$RULE_MODULE_DIR"
  [[ -z "$tree_entry" ]] || reject "$RULE_MODULE_DIR exists at $BASE_SHA without $RULE_BUNDLE_MANIFEST."
  rule_files=("${PRE_MANIFEST_RULE_FILES[@]}")
fi

rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"

for rel in "${CONFIG_PATHS[@]}"; do
  find_regular_file "$rel"
  if [[ -n "$blob" ]]; then
    copy_from_base "$rel"
  fi
done

for file in "${rule_files[@]}"; do
  find_regular_file "$RULE_BUNDLE_DIR/$file"
  [[ -n "$blob" ]] || reject "merge-hold rule file '$RULE_BUNDLE_DIR/$file' is missing at $BASE_SHA."
  copy_from_base "$RULE_BUNDLE_DIR/$file"
done

(cd "$TARGET_DIR/$RULE_BUNDLE_DIR" && node --import ./merge-holds.mjs --eval '' >/dev/null) ||
  reject "the merge-hold rule files at $BASE_SHA do not load: list every file merge-holds.mjs needs in $RULE_BUNDLE_MANIFEST."
