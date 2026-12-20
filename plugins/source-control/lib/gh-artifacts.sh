# GENERATED from lib/gh-artifacts.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

gh_artifacts_disabled() {
  [[ "${GH_ARTIFACTS_DISABLED:-}" == "true" ]]
}

gh_pr_artifact_available() {
  local gh_bin="${GHX_BIN:-gh}" list_out
  type -P "$gh_bin" >/dev/null 2>&1 || return 1
  list_out="$("$gh_bin" extension list 2>/dev/null || true)"
  grep -qE '(^|[[:space:]])github/gh-pr-artifact([[:space:]]|$)' <<<"$list_out"
}

_gh_find_existing_issue_artifact() {
  local gh_bin="$1" issue="$2" name="$3" repo="${4:-}" list_out
  local -a list_cmd=("$gh_bin" issue artifact list "$issue" --json "number,name")
  [[ -n "$repo" ]] && list_cmd+=(-R "$repo")
  if ! command -v jq >/dev/null 2>&1; then
    printf 'gh-artifacts: warning: jq not on PATH; skipping upsert lookup for issue artifact %s\n' "$name" >&2
    return 0
  fi
  if ! list_out="$("${list_cmd[@]}" 2>/dev/null)"; then
    printf 'gh-artifacts: warning: issue artifact list failed; skipping upsert lookup for %s\n' "$name" >&2
    return 0
  fi
  [[ -n "$list_out" ]] || return 0
  jq -r --arg name "$name" \
    '[.[] | select(.name == $name)] | sort_by(.number) | last | .number // empty' \
    <<<"$list_out" 2>/dev/null || true
}

gh_pr_artifact_publish() {
  local gh_bin="${GHX_BIN:-gh}" pr="" name="" commit="" body_file="" repo="" artifact_type=""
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
      --type)
        (($# >= 2)) || return 2
        artifact_type="$2"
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
  if [[ -n "$artifact_type" && "$artifact_type" != "generic" && "$artifact_type" != "embedded_html" ]]; then
    return 2
  fi
  if ! gh_pr_artifact_available; then
    printf 'gh-artifacts: gh-pr-artifact extension not installed; skipping PR artifact %s\n' "$name" >&2
    return 0
  fi
  cmd=("$gh_bin" pr-artifact publish "$pr" --name "$name" --body-file "$body_file")
  [[ -n "$artifact_type" ]] && cmd+=(--type "$artifact_type")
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
  local gh_bin="${GHX_BIN:-gh}" issue="" name="" body_file="" repo="" artifact_type="" existing_num=""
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
      --type)
        (($# >= 2)) || return 2
        artifact_type="$2"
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
  if [[ -n "$artifact_type" && "$artifact_type" != "generic" && "$artifact_type" != "plan" && "$artifact_type" != "embedded_html" ]]; then
    return 2
  fi
  if ! type -P "$gh_bin" >/dev/null 2>&1; then
    printf 'gh-artifacts: gh CLI not on PATH; skipping issue artifact %s\n' "$name" >&2
    return 0
  fi
  existing_num="$(_gh_find_existing_issue_artifact "$gh_bin" "$issue" "$name" "$repo")"
  if [[ "$existing_num" =~ ^[0-9]+$ ]]; then
    if [[ -n "$artifact_type" ]]; then
      printf 'gh-artifacts: note: editing existing issue artifact #%s (%s); preserving existing type (ignoring --type %s)\n' \
        "$existing_num" "$name" "$artifact_type" >&2
    fi
    cmd=("$gh_bin" issue artifact edit "$issue" "$existing_num" --body-file "$body_file")
  else
    cmd=("$gh_bin" issue artifact create "$issue" --name "$name" --body-file "$body_file")
    [[ -n "$artifact_type" ]] && cmd+=(--type "$artifact_type")
  fi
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
