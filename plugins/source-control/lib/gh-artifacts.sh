# GENERATED from lib/gh-artifacts.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# Composable adapter for GitHub Pull Request Artifacts (preview) and Issue Artifacts (GA).
# Honors GH_ARTIFACTS_DISABLED=true (opt-out) and GH_ARTIFACTS_MODE=additive|artifact-only.

gh_artifacts_disabled() {
  [[ "${GH_ARTIFACTS_DISABLED:-}" == "true" ]]
}

gh_artifacts_mode() {
  case "${GH_ARTIFACTS_MODE:-additive}" in
    additive | artifact-only) printf '%s\n' "${GH_ARTIFACTS_MODE:-additive}" ;;
    *) printf 'additive\n' ;;
  esac
}

gh_pr_artifact_available() {
  local gh_bin="${GHX_BIN:-gh}"
  type -P "$gh_bin" >/dev/null 2>&1 || return 1
  "$gh_bin" extension list 2>/dev/null | grep -qE '(^|[[:space:]])github/gh-pr-artifact([[:space:]]|$)'
}

gh_pr_artifact_publish() {
  local gh_bin="${GHX_BIN:-gh}" pr="" name="" commit="" body_file="" repo=""
  local -a attachments=() cmd=()
  gh_artifacts_disabled && return 0
  while (($#)); do
    case "$1" in
      --pr) pr="${2-}" && shift 2 ;;
      --name) name="${2-}" && shift 2 ;;
      --commit) commit="${2-}" && shift 2 ;;
      --body-file) body_file="${2-}" && shift 2 ;;
      --repo) repo="${2-}" && shift 2 ;;
      --attach) attachments+=("${2-}") && shift 2 ;;
      *) return 2 ;;
    esac
  done
  [[ -n "$pr" && -n "$name" && -n "$body_file" ]] || return 2
  if ! gh_pr_artifact_available; then
    printf 'gh-artifacts: gh-pr-artifact extension not installed; skipping PR artifact %s\n' "$name" >&2
    return 0
  fi
  cmd=("$gh_bin" pr-artifact publish "$pr" --name "$name" --body-file "$body_file")
  [[ -n "$commit" ]] && cmd+=(--commit "$commit")
  [[ -n "$repo" ]] && cmd+=(-R "$repo")
  local att
  for att in ${attachments[@]+"${attachments[@]}"}; do
    cmd+=(--attach "$att")
  done
  if ! "${cmd[@]}"; then
    printf 'gh-artifacts: warning: PR artifact publish failed for %s (preview or permission may be unavailable)\n' "$name" >&2
    return 0
  fi
}

gh_issue_artifact_publish() {
  local gh_bin="${GHX_BIN:-gh}" issue="" name="" body_file="" repo=""
  local -a attachments=() cmd=()
  gh_artifacts_disabled && return 0
  while (($#)); do
    case "$1" in
      --issue) issue="${2-}" && shift 2 ;;
      --name) name="${2-}" && shift 2 ;;
      --body-file) body_file="${2-}" && shift 2 ;;
      --repo) repo="${2-}" && shift 2 ;;
      --attach) attachments+=("${2-}") && shift 2 ;;
      *) return 2 ;;
    esac
  done
  [[ -n "$issue" && -n "$name" && -n "$body_file" ]] || return 2
  if ! type -P "$gh_bin" >/dev/null 2>&1; then
    printf 'gh-artifacts: gh CLI not on PATH; skipping issue artifact %s\n' "$name" >&2
    return 0
  fi
  cmd=("$gh_bin" issue artifact create "$issue" --name "$name" --body-file "$body_file")
  [[ -n "$repo" ]] && cmd+=(-R "$repo")
  local att
  for att in ${attachments[@]+"${attachments[@]}"}; do
    cmd+=(--attach "$att")
  done
  if ! "${cmd[@]}"; then
    printf 'gh-artifacts: warning: issue artifact publish failed for %s\n' "$name" >&2
    return 0
  fi
}
