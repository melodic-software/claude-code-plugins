# GENERATED from lib/merge-readiness-target.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: MG_OUT and MG_ERR are read by merge-readiness.sh

_mg_repo_ok() {
  [[ "$1" =~ ^(\{owner\}|[A-Za-z0-9._-]+)/(\{repo\}|[A-Za-z0-9._-]+)$ && "/$1/" != */./* && "/$1/" != */../* ]]
}
# gh sends GH_ENTERPRISE_TOKEN to any other host it is given, so only a host it is signed in to is read:
# https://cli.github.com/manual/gh_help_environment
_mg_host_known() {
  MG_OUT="" MG_ERR="gh is not signed in to $1"
  local h="${1,,}" e="${GH_HOST:-}" d l
  [[ -z "$h" || "$h" == github.com || "$h" == www.github.com || "$h" == "${e,,}" ]] && return 0
  d="${GH_CONFIG_DIR:-${XDG_CONFIG_HOME:+$XDG_CONFIG_HOME/gh}}"
  d="${d:-${APPDATA:+$APPDATA/GitHub CLI}}"
  d="${d:-${HOME:-}/.config/gh}"
  [[ -r "$d/hosts.yml" ]] || return 1
  while IFS= read -r l || [[ -n "$l" ]]; do
    [[ "$l" =~ ^[\"\']?([^[:space:]\"\'#]+)[\"\']?:[[:space:]]*$ ]] || continue
    l="${BASH_REMATCH[1]}"
    [[ "${l,,}" == "$h" ]] && return 0
  done <"$d/hosts.yml"
  return 1
}
