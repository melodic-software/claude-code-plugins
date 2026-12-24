# shellcheck shell=sh

destination=""
destination_name=""
destination_commits=""
destination_problem=""

remote_fetched_from() {
  {
    printf '%s\n' "$1"
    git remote 2>/dev/null
  } | while IFS= read -r remote; do
    if [ "$(git remote get-url "$remote" 2>/dev/null)" = "$2" ]; then
      printf '%s' "$remote"
      break
    fi
  done
}

find_push_destination() {
  destination="${2:-$(git remote get-url --push "$1" 2>/dev/null || printf '%s' "$1")}"
  destination_name="$(remote_fetched_from "$1" "$destination")"
}

list_destination_commits() {
  if ! destination_refs="$(git ls-remote --heads --tags -- "$destination" 2>/dev/null)"; then
    destination_problem='git ls-remote could not read the push destination'
    destination_fix='make git ls-remote work with the URL that you push to'
    return 0
  fi
  [ -n "$destination_refs" ] || return 0
  destination_objects="$(printf '%s\n' "$destination_refs" | cut -f1 | GIT_NO_LAZY_FETCH=1 git cat-file --batch-check='%(objectname) %(objecttype)')"
  destination_commits="$(printf '%s\n' "$destination_objects" | sed -n 's/^\([0-9a-f]*\) commit$/^\1/p')"
  case "$destination_objects" in
    *' missing'*)
      destination_problem='this clone lacks some commits of the push destination'
      destination_fix="git fetch ${destination_name:-<the URL that you push to>} '+refs/heads/*:refs/destination/heads/*' '+refs/tags/*:refs/destination/tags/*'"
      ;;
    *) ;;
  esac
}

list_new_commits() {
  pushed_revisions="$1"
  shift
  printf '%s\n%s\n' "$pushed_revisions" "$destination_commits" | git rev-list --reverse --stdin "$@" 2>/dev/null
}

destination_notice() {
  [ -n "$destination_problem" ] || return 0
  printf 'guardrails: %s, so a commit named below may already be there. Fix for such a commit: %s, then push again. Not a fix: skipping the hook.\n' \
    "$destination_problem" "$destination_fix" >&2
}
