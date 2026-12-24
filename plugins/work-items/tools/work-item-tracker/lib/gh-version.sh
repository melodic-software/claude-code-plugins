# shellcheck shell=bash
# GitHub CLI version helpers. gh 2.94.0 introduced issue types, sub-issues, and dependency flags
# and --json fields: https://github.blog/changelog/2026-06-10-manage-sub-issues-types-and-dependencies-from-github-cli/

[[ -n "${_WIT_GH_VERSION_LOADED:-}" ]] && return 0
readonly _WIT_GH_VERSION_LOADED=1

readonly WIT_GH_NATIVE_SURFACE_MAJOR=2
readonly WIT_GH_NATIVE_SURFACE_MINOR=94

wit_gh_version_raw() {
  local out
  out="$(gh --version 2>/dev/null)" || true
  out="${out%%$'\n'*}"
  if [[ "$out" =~ ^gh\ version\ ([0-9]+\.[0-9]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  fi
}

# Claude Code cloud sessions' GitHub proxy rejects every GraphQL request with a 403 starting with this prefix:
# https://code.claude.com/docs/en/cloud-environments#github-proxy
# shellcheck disable=SC2034 # outside-limit: only adapters/github/common.sh, which sources this file, reads it
readonly WIT_GH_GRAPHQL_REFUSAL_PREFIX='GitHub GraphQL is not available from Claude Code sessions'

wit_gh_session_refuses_graphql() {
  [[ "${CLAUDE_CODE_REMOTE:-}" == "true" ]]
}

wit_gh_has_native_surface() {
  local raw major minor
  command -v gh >/dev/null 2>&1 || return 1
  wit_gh_session_refuses_graphql && return 1
  raw="$(wit_gh_version_raw)"
  major="${raw%%.*}"
  minor="${raw#*.}"
  [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] || return 1
  ((major > WIT_GH_NATIVE_SURFACE_MAJOR || (\
  major == WIT_GH_NATIVE_SURFACE_MAJOR && minor >= WIT_GH_NATIVE_SURFACE_MINOR)))
}

wit_gh_has_issue_artifact() {
  local out
  command -v gh >/dev/null 2>&1 || return 1
  out="$(gh issue artifact --help 2>/dev/null)" || return 1
  [[ "$out" == *"gh issue artifact"* ]]
}
