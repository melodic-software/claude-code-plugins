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

LAST_FETCH_ERR=""

run_git_fetch() {
  local err
  if err="$(git fetch "$@" 2>&1 >/dev/null)"; then
    return 0
  fi
  LAST_FETCH_ERR="$err"
  return 1
}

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
  run_git_fetch --no-tags --depth=1 "$REMOTE" "$spec"
}

deepen_until_reachable() {
  local target_ref="$1"
  local fetch_spec="$2"
  local head_ref step

  LAST_FETCH_ERR=""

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
      run_git_fetch --no-tags --deepen="$step" "$REMOTE" "$head_ref" || true
    fi
    run_git_fetch --no-tags --deepen="$step" "$REMOTE" "$fetch_spec" || true
    if is_base_reachable "$target_ref"; then
      return 0
    fi
  done

  if [[ "$(git rev-parse --is-shallow-repository 2>/dev/null || echo false)" == "true" ]]; then
    run_git_fetch --prune --unshallow --no-tags "$REMOTE" || true
  fi
  run_git_fetch --no-tags "$REMOTE" "$fetch_spec" || true

  if ! is_base_reachable "$target_ref"; then
    echo "::error::fetch-diff-base: could not resolve base '${target_ref}' from '${REMOTE}': ${LAST_FETCH_ERR:-merge-base unreachable}" >&2
    return 1
  fi
}

ensure_parent_commit() {
  local head_ref
  if git rev-parse --verify HEAD^1 >/dev/null 2>&1; then
    return 0
  fi
  if [[ "$(git rev-parse --is-shallow-repository 2>/dev/null || echo false)" != "true" ]]; then
    return 0
  fi
  LAST_FETCH_ERR=""
  head_ref="${GITHUB_REF:-$(git rev-parse HEAD 2>/dev/null || true)}"
  if [[ -n "$head_ref" ]]; then
    run_git_fetch --no-tags --deepen=1 "$REMOTE" "$head_ref" || true
  fi
  if ! git rev-parse --verify HEAD^1 >/dev/null 2>&1; then
    run_git_fetch --no-tags --deepen=1 "$REMOTE" || true
  fi
  if ! git rev-parse --verify HEAD^1 >/dev/null 2>&1 && [[ -n "$LAST_FETCH_ERR" ]]; then
    echo "::error::fetch-diff-base: could not fetch parent commit HEAD^1 from '${REMOTE}': ${LAST_FETCH_ERR}" >&2
    return 1
  fi
}

case "$EVENT_NAME" in
  pull_request | pull_request_target)
    base_branch="${BASE_REF#refs/heads/}"
    if [[ -z "$base_branch" || "$base_branch" == -* ]]; then
      echo "::error::fetch-diff-base: invalid base ref '${BASE_REF}'" >&2
      exit 1
    fi
    deepen_until_reachable "${REMOTE}/${base_branch}" "${base_branch}:refs/remotes/${REMOTE}/${base_branch}" || exit 1
    ;;
  merge_group)
    sha="${MERGE_GROUP_BASE_SHA:-$LANE_BASE}"
    if [[ "$sha" =~ ^[0-9a-f]{40}$ ]]; then
      deepen_until_reachable "$sha" "$sha" || exit 1
    fi
    ;;
  *)
    if [[ -n "$LANE_BASE" ]]; then
      if [[ "$LANE_BASE" == "${REMOTE}/"* ]]; then
        branch="${LANE_BASE#"${REMOTE}/"}"
        deepen_until_reachable "$LANE_BASE" "${branch}:refs/remotes/${REMOTE}/${branch}" || exit 1
      elif [[ "$LANE_BASE" =~ ^[0-9a-f]{40}$ ]]; then
        deepen_until_reachable "$LANE_BASE" "$LANE_BASE" || exit 1
      fi
    else
      ensure_parent_commit || exit 1
    fi
    ;;
esac
