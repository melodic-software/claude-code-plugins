#!/usr/bin/env bash
set -uo pipefail

EVENT_NAME="${EVENT_NAME:-${GITHUB_EVENT_NAME:-}}"
BASE_REF="${BASE_REF:-${GITHUB_BASE_REF:-}}"
MERGE_GROUP_BASE_SHA="${MERGE_GROUP_BASE_SHA:-}"
LANE_BASE="${LANE_BASE:-}"
FETCH_TOKEN="${FETCH_TOKEN:-}"
REMOTE="${REMOTE:-origin}"

if [[ -n "$FETCH_TOKEN" ]]; then
  header="$(printf 'x-access-token:%s' "$FETCH_TOKEN" | base64 | tr -d '\n')"
  echo "::add-mask::$header"
  unset FETCH_TOKEN
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0="http.https://github.com/.extraheader"
  export GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $header"
fi

if [[ ! "$REMOTE" =~ ^[A-Za-z0-9._-]+$ || "$REMOTE" == -* ]]; then
  echo "::error::fetch-diff-base: invalid remote name '${REMOTE}'" >&2
  exit 1
fi

is_base_reachable() {
  local ref="$1"
  if [[ "$EVENT_NAME" == "merge_group" ]]; then
    git merge-base --is-ancestor "$ref" HEAD >/dev/null 2>&1
  else
    git merge-base "$ref" HEAD >/dev/null 2>&1
  fi
}

fetch_shallow_target() {
  local spec="$1"
  git fetch --no-tags --filter=blob:none --depth=1 "$REMOTE" "$spec" >/dev/null 2>&1 ||
    git fetch --no-tags --depth=1 "$REMOTE" "$spec" >/dev/null 2>&1
}

deepen_until_reachable() {
  local target_ref="$1"
  local fetch_spec="$2"
  local head_ref step

  if is_base_reachable "$target_ref"; then
    return 0
  fi

  fetch_shallow_target "$fetch_spec" || true
  if is_base_reachable "$target_ref"; then
    return 0
  fi

  head_ref="${GITHUB_REF:-$(git rev-parse HEAD 2>/dev/null || true)}"
  for step in 16 64 256 1024; do
    if [[ "$(git rev-parse --is-shallow-repository 2>/dev/null || echo false)" != "true" ]]; then
      break
    fi
    if [[ -n "$head_ref" ]]; then
      git fetch --no-tags --filter=blob:none --deepen="$step" "$REMOTE" "$head_ref" >/dev/null 2>&1 ||
        git fetch --no-tags --deepen="$step" "$REMOTE" "$head_ref" >/dev/null 2>&1 || true
    fi
    git fetch --no-tags --filter=blob:none --deepen="$step" "$REMOTE" "$fetch_spec" >/dev/null 2>&1 ||
      git fetch --no-tags --deepen="$step" "$REMOTE" "$fetch_spec" >/dev/null 2>&1 || true
    if is_base_reachable "$target_ref"; then
      return 0
    fi
  done

  if [[ "$(git rev-parse --is-shallow-repository 2>/dev/null || echo false)" == "true" ]]; then
    git fetch --prune --unshallow --no-tags --filter=blob:none "$REMOTE" >/dev/null 2>&1 ||
      git fetch --prune --unshallow --no-tags "$REMOTE" >/dev/null 2>&1 || true
  fi
  git fetch --no-tags --filter=blob:none "$REMOTE" "$fetch_spec" >/dev/null 2>&1 ||
    git fetch --no-tags "$REMOTE" "$fetch_spec" >/dev/null 2>&1 || true
}

case "$EVENT_NAME" in
  pull_request | pull_request_target)
    base_branch="${BASE_REF#refs/heads/}"
    if [[ -z "$base_branch" || "$base_branch" == -* ]]; then
      echo "::error::fetch-diff-base: invalid base ref '${BASE_REF}'" >&2
      exit 1
    fi
    deepen_until_reachable "${REMOTE}/${base_branch}" "${base_branch}:refs/remotes/${REMOTE}/${base_branch}"
    ;;
  merge_group)
    sha="${MERGE_GROUP_BASE_SHA:-$LANE_BASE}"
    if [[ "$sha" =~ ^[0-9a-f]{40}$ ]]; then
      deepen_until_reachable "$sha" "$sha"
    fi
    ;;
  *)
    if [[ -n "$LANE_BASE" ]]; then
      if [[ "$LANE_BASE" == "${REMOTE}/"* ]]; then
        branch="${LANE_BASE#"${REMOTE}/"}"
        deepen_until_reachable "$LANE_BASE" "${branch}:refs/remotes/${REMOTE}/${branch}"
      elif [[ "$LANE_BASE" =~ ^[0-9a-f]{40}$ ]]; then
        deepen_until_reachable "$LANE_BASE" "$LANE_BASE"
      fi
    fi
    ;;
esac
