# shellcheck shell=bash

[[ -n "${_WI_GITHUB_ADAPTER_LOADED:-}" ]] && return 0
readonly _WI_GITHUB_ADAPTER_LOADED=1

_wi_gh_adapter_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_wi_gh_adapter_plugin_root="${_wi_gh_adapter_dir%/lib}"
# shellcheck source=plugins/work-items/lib/gh.sh
source "$_wi_gh_adapter_plugin_root/lib/gh.sh"

wi_gh_present() {
  gh_present
}

wi_gh_run() {
  gh "$@"
}

wi_gh_list_repo_labels() {
  local repo="" limit=200
  local -a repo_args=()
  while (($#)); do
    case "$1" in
      --repo)
        repo="${2:-}"
        shift 2
        ;;
      --limit)
        limit="${2:-200}"
        shift 2
        ;;
      *)
        printf 'github-adapter: wi_gh_list_repo_labels: unknown argument: %s\n' "$1" >&2
        return 2
        ;;
    esac
  done
  [[ -n "$repo" ]] && repo_args=(-R "$repo")
  gh label list ${repo_args[@]+"${repo_args[@]}"} --limit "$limit" --json name
}

wi_gh_list_open_issues() {
  local repo="" limit=1000
  local -a repo_args=()
  while (($#)); do
    case "$1" in
      --repo)
        repo="${2:-}"
        shift 2
        ;;
      --limit)
        limit="${2:-1000}"
        shift 2
        ;;
      *)
        printf 'github-adapter: wi_gh_list_open_issues: unknown argument: %s\n' "$1" >&2
        return 2
        ;;
    esac
  done
  [[ -n "$repo" ]] && repo_args=(-R "$repo")
  local raw rc=0
  raw="$(gh issue list ${repo_args[@]+"${repo_args[@]}"} --state open \
    --json number,title,body,labels --limit "$limit")" || rc=$?
  ((rc == 0)) || return "$rc"
  printf '%s\n' "$raw" | tr -d '\r'
}

wi_gh_add_issue_label() {
  local number="$1" label="$2" repo=""
  shift 2
  local -a repo_args=()
  while (($#)); do
    case "$1" in
      --repo)
        repo="${2:-}"
        shift 2
        ;;
      *)
        printf 'github-adapter: wi_gh_add_issue_label: unknown argument: %s\n' "$1" >&2
        return 2
        ;;
    esac
  done
  [[ -n "$repo" ]] && repo_args=(-R "$repo")
  gh issue edit "$number" ${repo_args[@]+"${repo_args[@]}"} --add-label "$label"
}

wi_gh_viewer_identity() {
  gh api user --jq '.login + " " + .type'
}

wi_gh_list_issue_comments() {
  local repo="$1" issue="$2" jq_expr=""
  shift 2
  if [[ "${1:-}" == "--jq" ]]; then
    jq_expr="${2:-}"
    shift 2
  fi
  if [[ -n "$jq_expr" ]]; then
    gh api --paginate "repos/$repo/issues/$issue/comments?per_page=100" --jq "$jq_expr"
  else
    gh api --paginate "repos/$repo/issues/$issue/comments?per_page=100"
  fi
}

wi_gh_create_issue_comment() {
  local repo="$1" issue="$2" body_file="$3" jq_expr=""
  shift 3
  if [[ "${1:-}" == "--jq" ]]; then
    jq_expr="${2:-}"
    shift 2
  fi
  if [[ -n "$jq_expr" ]]; then
    gh api --method POST "repos/$repo/issues/$issue/comments" -F "body=@$body_file" --jq "$jq_expr"
  else
    gh api --method POST "repos/$repo/issues/$issue/comments" -F "body=@$body_file"
  fi
}

wi_gh_update_issue_comment() {
  local repo="$1" comment_id="$2" mode="$3" value="$4"
  case "$mode" in
    --body-file)
      gh api --method PATCH "repos/$repo/issues/comments/$comment_id" -F "body=@$value"
      ;;
    --body)
      gh api --method PATCH "repos/$repo/issues/comments/$comment_id" -f "body=$value"
      ;;
    *)
      printf 'github-adapter: wi_gh_update_issue_comment: expected --body-file or --body (got: %s)\n' "$mode" >&2
      return 2
      ;;
  esac
}

wi_gh_get_issue_comment_body() {
  local repo="$1" comment_id="$2" raw rc=0
  raw="$(gh api "repos/$repo/issues/comments/$comment_id")" || rc=$?
  ((rc == 0)) || return "$rc"
  printf '%s' "$raw" | jq -r '.body // empty' | tr -d '\r'
}

wi_gh_collaborator_permission() {
  local repo="$1" login="$2"
  gh api "repos/$repo/collaborators/$login/permission" --jq '.permission // ""'
}
