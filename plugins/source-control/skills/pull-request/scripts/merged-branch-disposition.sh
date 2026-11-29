# shellcheck shell=bash
set -uo pipefail

usage() {
  echo "merged-branch-disposition: usage: merged-branch-disposition.sh --branch <name> [--leave-for-reaper <true|false>] [--repo <dir>]" >&2
  exit 2
}

notice() { printf 'merged-branch-disposition: %s\n' "${1//[[:cntrl:]]/ }" >&2; }

branch="" leave="" repo="."
while (($#)); do
  case "$1" in
    --branch | --leave-for-reaper | --repo)
      (($# >= 2)) || usage
      case "$1" in
        --branch) branch="$2" ;;
        --leave-for-reaper) leave="$2" ;;
        *) repo="$2" ;;
      esac
      shift
      ;;
    *) usage ;;
  esac
  shift
done
[[ -n "$branch" ]] || usage

# shellcheck disable=SC2016 # the literal, unsubstituted placeholder
[[ "$leave" == *'${user_config'* ]] && leave=""
case "$leave" in
  true) ;;
  "" | false)
    printf 'delete\tleave_merged_worktree_to_reaper is off\n'
    exit 0
    ;;
  *)
    notice "leave_merged_worktree_to_reaper '$leave' is not true or false; treating it as off"
    printf 'delete\tleave_merged_worktree_to_reaper is off\n'
    exit 0
    ;;
esac

if ! list="$(git -C "$repo" worktree list --porcelain 2>/dev/null)"; then
  notice "cannot list worktrees in $repo; deleting the branch as usual"
  printf 'delete\tworktree list unreadable\n'
  exit 0
fi

path="" in_main_worktree=1
while IFS= read -r line; do
  case "$line" in
    "worktree "*) path="${line#worktree }" ;;
    "branch refs/heads/$branch")
      ((in_main_worktree)) || {
        printf 'leave\t%s\n' "$path"
        exit 0
      }
      ;;
    "") in_main_worktree=0 ;;
    *) ;;
  esac
done <<<"$list"
printf 'delete\tnot checked out in a linked worktree\n'
