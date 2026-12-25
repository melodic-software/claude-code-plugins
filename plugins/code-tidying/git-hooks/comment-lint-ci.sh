#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Run the code-tidying comment lint over a change's whole diff, for any CI system.

Usage: comment-lint-ci.sh [--level] <head> <base>

  <head>  the change's head commit (a commit id or any revision that names a commit)
  <base>  the ref the change merges into, such as origin/main or a commit id

Run it from inside the repository's clone, with both commits and their merge
base fetched. It first clears the repository-local GIT_* variables (GIT_DIR,
GIT_WORK_TREE, GIT_INDEX_FILE and the rest git rev-parse --local-env-vars
lists, keeping the git -c settings), which a git hook exports and which would
point its worktree commands back at the caller's branch, index and files, so
it finds the clone from the working directory. It adds a detached worktree at the
merge base of <head> and <base> without checking files out, and takes the files the
lint's settings come from as the merge base holds them, checked out under the merge
base's .gitattributes (and, in a second worktree, as <head> holds them): AGENTS.md and CLAUDE.md (the convention-home pointer),
automation.json (when present at the repository root), then each file
comment-settings.sh --files names, in the home the merge base names.
So the level, posture and allow list are the base's, and a branch cannot lower
its own level. Only a setting that automation.json at the merge base holds in a form
that cannot be read comes from <head>'s copy, so that a change can repair it, and stderr
says so; when that file is not one JSON object, that is every setting in it. In the same
way an unknown comment_lint level in a file of that home gives way to the level that
<head>'s own files set. A change that only removes the setting repairs nothing. A change
whose own settings comment-settings.sh refuses fails with that message, so that a bad
setting does not reach the base. It then stages <head>'s files over the merge base, so the change is the staged diff, runs
comment-lint.sh from beside this script there, removes the worktree, and exits with
the lint's status: 0 clean or report-only, 1 a finding under block, 2 a tool failure
under either.

--level prints the comment_lint level those merge-base settings give (off,
report or block; off when no layer sets a valid one, stderr then saying why it was not
read) and runs no lint, so a CI step can skip installing the lint's
dependencies when it prints off. It needs no python3. When comment-settings.sh fails,
--level prints its message on stderr, no level, and exits with its status. The lint
exits 2 then.

Needs python3 with pygments importable on PATH.
Exit 2 on a usage error: a missing argument, a revision that names no commit,
or no merge base between the two.
EOF
}

if [[ $# -eq 1 && ("$1" == -h || "$1" == --help) ]]; then
  usage
  exit 0
fi
level_only=""
if [[ "${1:-}" == --level ]]; then
  level_only=1
  shift
fi
if [[ $# -ne 2 || "$1" == -* || "$2" == -* ]]; then
  usage >&2
  exit 2
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
entry="$here/comment-lint.sh"
resolver="$here/resolve-convention-home.sh"
[[ -f "$resolver" ]] || resolver="$here/../lib/resolve-convention-home.sh"
settings="$here/comment-settings.sh"
[[ -f "$settings" ]] || settings="$here/../scripts/comment-settings.sh"

fail_usage() {
  echo "comment-lint-ci: $1" >&2
  exit 2
}
while IFS= read -r name; do
  case "$name" in
    GIT_CONFIG_PARAMETERS | GIT_CONFIG_COUNT) ;;
    *) unset "$name" ;;
  esac
done < <(git rev-parse --local-env-vars 2>/dev/null)
repo="$(git rev-parse --show-toplevel 2>/dev/null)" || fail_usage "run it from inside a git clone"
head="$(git -C "$repo" rev-parse --verify --quiet --end-of-options "$1^{commit}")" ||
  fail_usage "<head> '$1' names no commit in this clone"
git -C "$repo" rev-parse --verify --quiet --end-of-options "$2^{commit}" >/dev/null ||
  fail_usage "<base> '$2' names no commit in this clone; fetch it first"
base="$(git -C "$repo" merge-base --end-of-options "$2" "$head")" ||
  fail_usage "'$1' and '$2' share no merge base in this clone; fetch more history"

if [[ -d "${STANDARDS_DIR:-}" ]]; then
  STANDARDS_DIR="$(cd "$STANDARDS_DIR" >/dev/null && pwd)"
  export STANDARDS_DIR
fi

scratch="$(mktemp -d)"
tree="$scratch/head"
change="$scratch/change"
cleanup() {
  status=$?
  cd "$repo"
  git -C "$repo" worktree remove --force "$tree" 2>/dev/null || true
  git -C "$repo" worktree remove --force "$change" 2>/dev/null || true
  rm -rf "${scratch:?}"
  git -C "$repo" worktree prune || true
  exit "$status"
}
trap cleanup EXIT

policy_files="$("$BASH" "$settings" --files)"
take_home_policy_files() {
  local folder="$1" commit="$2" home="${3%/}" file
  if [[ "$(git -C "$repo" cat-file -t "$commit:$home" 2>/dev/null)" == "tree" ]]; then
    mkdir -p "$folder/$home"
  fi
  while IFS= read -r file; do
    if git -C "$repo" cat-file -e "$commit:$home/$file" 2>/dev/null; then
      git -C "$folder" restore --source="$commit" --worktree -- "$home/$file"
    fi
  done <<<"$policy_files"
}
check_out_settings() {
  local folder="$1" commit="$2" home
  git -C "$repo" worktree add --quiet --no-checkout --detach "$folder" "$commit"
  git -C "$folder" read-tree "$commit"
  take() {
    if git -C "$repo" cat-file -e "$commit:$1" 2>/dev/null; then
      git -C "$folder" restore --source="$commit" --worktree -- "$1"
    fi
  }
  take AGENTS.md
  take CLAUDE.md
  take automation.json
  home="$("$BASH" "$resolver" --root "$folder" --ref "$commit" 2>/dev/null)" || home=""
  if [[ -z "$home" || "$home" == /* || "$home" == *..* ]]; then
    home=docs/conventions
  fi
  RESOLVED_HOME="${home%/}"
  take_home_policy_files "$folder" "$commit" "$RESOLVED_HOME"
}
check_out_settings "$tree" "$base"
base_home="$RESOLVED_HOME"
check_out_settings "$change" "$head"
change_home="$RESOLVED_HOME"

SETTINGS_REFUSED=4
read_settings() {
  settings_status=0
  "$BASH" "$settings" "$1" >"$scratch/settings" 2>"$scratch/settings.err" || settings_status=$?
  refused_file=""
  if ((settings_status == SETTINGS_REFUSED)); then
    refused_file="$(sed -n 's/^comment-settings: \([^:]*\): .*, so no comment setting was read\..*/\1/p' "$scratch/settings.err")"
  fi
}

export COMMENT_SETTINGS_REPAIR="" COMMENT_LEVEL_REPAIR=""
read_settings "$change"
if ((settings_status == SETTINGS_REFUSED)); then
  cat "$scratch/settings.err" >&2
  [[ -z "$level_only" ]] || exit "$settings_status"
  exit 2
fi
change_level=""
change_level_file=""
while IFS=$'\t' read -r key value file; do
  [[ "$key" == comment_lint && "$value" != unset && "$value" != invalid ]] || continue
  change_level="$value"
  change_level_file="$file"
done <"$scratch/settings"
change_sets_looser_level=""
! grep -q ' sets comment_lint: .*, looser than ' "$scratch/settings.err" || change_sets_looser_level=1

read_settings "$tree"
if ((settings_status == SETTINGS_REFUSED)); then
  echo "comment-lint-ci: $refused_file at the merge base holds a setting that cannot be read; taking only what cannot be read there from this change" >&2
  [[ ! -f "$change/automation.json" ]] || COMMENT_SETTINGS_REPAIR="$change/automation.json"
  if [[ "$change_home" != "$base_home" ]]; then
    take_home_policy_files "$tree" "$base" "$change_home"
  fi
  if [[ -n "$change_sets_looser_level" || "$change_level_file" != *.org.yaml || "$refused_file" == *.org.yaml ]]; then
    COMMENT_LEVEL_REPAIR="$change_level"
  fi
  read_settings "$tree"
  ((settings_status != SETTINGS_REFUSED)) ||
    echo "comment-lint-ci: this change does not repair $refused_file: correct the setting in that file here, and move or remove it in a later change" >&2
fi

if [[ -n "$level_only" ]]; then
  if ((settings_status != 0)); then
    cat "$scratch/settings.err" >&2
    exit "$settings_status"
  fi
  awk -F '\t' '
    $1 != "comment_lint" { next }
    $2 == "invalid" { print "comment-lint-ci: comment_lint " $3 > "/dev/stderr"; next }
    { level = $2 }
    END { print (level == "report" || level == "block") ? level : "off" }' "$scratch/settings"
  exit 0
fi

cd "$tree"
git read-tree "$head"
STANDARDS_COMMENT_LINT_MAX_LINES=0 AI_AGENT=ci sh "$entry"
