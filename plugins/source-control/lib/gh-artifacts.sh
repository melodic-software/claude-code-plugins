# GENERATED from lib/gh-artifacts.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# Composable adapter for GitHub Pull Request Artifacts (preview) and Issue Artifacts (GA).
# Honors GH_ARTIFACTS_DISABLED=true (opt-out).

gh_artifacts_disabled() {
  [[ "${GH_ARTIFACTS_DISABLED:-}" == "true" ]]
}

gh_pr_artifact_available() {
  local gh_bin="${GHX_BIN:-gh}" list_out
  type -P "$gh_bin" >/dev/null 2>&1 || return 1
  list_out="$("$gh_bin" extension list 2>/dev/null || true)"
  grep -qE '(^|[[:space:]])github/gh-pr-artifact([[:space:]]|$)' <<<"$list_out"
}

gh_pr_artifact_publish() {
  local gh_bin="${GHX_BIN:-gh}" pr="" name="" commit="" body_file="" repo=""
  local -a attachments=() cmd=()
  gh_artifacts_disabled && return 0
  while (($#)); do
    case "$1" in
      --pr)
        (($# >= 2)) || return 2
        pr="$2"
        shift 2
        ;;
      --name)
        (($# >= 2)) || return 2
        name="$2"
        shift 2
        ;;
      --commit)
        (($# >= 2)) || return 2
        commit="$2"
        shift 2
        ;;
      --body-file)
        (($# >= 2)) || return 2
        body_file="$2"
        shift 2
        ;;
      --repo)
        (($# >= 2)) || return 2
        repo="$2"
        shift 2
        ;;
      --attach)
        (($# >= 2)) || return 2
        attachments+=("$2")
        shift 2
        ;;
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
      --issue)
        (($# >= 2)) || return 2
        issue="$2"
        shift 2
        ;;
      --name)
        (($# >= 2)) || return 2
        name="$2"
        shift 2
        ;;
      --body-file)
        (($# >= 2)) || return 2
        body_file="$2"
        shift 2
        ;;
      --repo)
        (($# >= 2)) || return 2
        repo="$2"
        shift 2
        ;;
      --attach)
        (($# >= 2)) || return 2
        attachments+=("$2")
        shift 2
        ;;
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
