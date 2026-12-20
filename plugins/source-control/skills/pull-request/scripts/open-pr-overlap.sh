#!/usr/bin/env bash
# portability-scope: the open pull requests and their files are read through gh; the branch's own files are local git.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/gh.sh
source "${HERE%/*/*/*}/lib/gh.sh"
# shellcheck source=plugins/source-control/lib/github-remote.sh
source "${HERE%/*/*/*}/lib/github-remote.sh"

LIMIT=1000

usage() {
  cat <<'EOF'
open-pr-overlap.sh: list the open pull requests that change a file this branch changes.

Usage:
  open-pr-overlap.sh --dir <checkout> --base <ref> [--branch <name>] [--repo <owner/name>]

  --dir     the checkout being opened
  --base    the base ref the branch's changes are diffed from (merge base), e.g. origin/main
  --branch  the head branch, whose own pull request is left out (default: the checkout's current branch)
  --repo    the repository the pull request opens on (default: the one gh resolves from --dir)

Prints one line per overlapping open pull request, newest first:
  #<number><TAB><head repository>:<head branch><TAB><shared paths, space-separated>
Renames count under both paths. The read covers the newest 1000 open pull requests and the first
100 files of each; a `partial:` line on stderr names what it did not cover. With no `skipped:` or
`partial:` line, nothing printed means no open pull request changes the same files.

Exit codes:
  0  listed, or skipped: a read that fails names itself on stderr and lists nothing
  1  invalid argument
EOF
  exit 0
}

die() {
  printf 'open-pr-overlap: %s\n' "$1" >&2
  exit 1
}

skip() {
  printf 'open-pr-overlap: skipped: %s\n' "$1" >&2
  exit 0
}

DIR="" BASE="" BRANCH="" REPO="" name=""
while (($#)); do
  case "$1" in
    -h | --help) usage ;;
    --dir | --base | --branch | --repo)
      [[ $# -ge 2 && -n "$2" ]] || die "$1 needs a value"
      name=${1#--}
      printf -v "${name^^}" '%s' "$2"
      shift 2
      ;;
    *) die "unexpected argument '$1'" ;;
  esac
done
[[ -n "$DIR" && -n "$BASE" ]] || die "--dir and --base are required"
cd -- "$DIR" 2>/dev/null || die "--dir names no directory: '$DIR'"

[[ -n "$BRANCH" ]] || BRANCH=$(git branch --show-current 2>/dev/null)
MINE=$(git diff -z --no-renames --name-only "$BASE...HEAD" 2>/dev/null | tr '\0' '\n') ||
  skip "git diff $BASE...HEAD failed"
[[ -n "$MINE" ]] || exit 0
command -v jq >/dev/null 2>&1 || skip "jq not found on PATH"

OWN=""
if PUSH_REMOTE=$(bash "$HERE/resolve-remote.sh" --push "$BRANCH" 2>/dev/null); then
  OWN=$(github_repo_of "$(git remote get-url --push "$PUSH_REMOTE" 2>/dev/null)")
fi

ERR_FILE=$(mktemp) || skip "a temporary file could not be created"
trap 'rm -f "$ERR_FILE"' EXIT

GH_READS_NOTICE='^gh-reads: '

error_reason() {
  local reason=""
  reason=$(grep -v -m 1 -e "$GH_READS_NOTICE" -e '^[[:space:]]*$' "$ERR_FILE") ||
    reason=$(grep "$GH_READS_NOTICE" "$ERR_FILE" | tail -n 1)
  reason=${reason%$'\r'}
  printf '%s' "${reason:+: $reason}"
}

OPEN=$(gh pr list --state open --limit "$LIMIT" \
  --json number,headRefName,headRepository,changedFiles,files ${REPO:+--repo "$REPO"} 2>"$ERR_FILE") ||
  skip "the open pull request list could not be read$(error_reason)"

OUT=$(jq -r --arg branch "$BRANCH" --arg own "${OWN,,}" --arg mine "$MINE" --argjson limit "$LIMIT" '
  ($mine | split("\n") | map(select(length > 0)) | map({(.): true}) | add) as $set
  | (if length >= $limit then "partial: only the newest \($limit) open pull requests were read" else empty end),
    (.[] | (.headRepository.nameWithOwner // "") as $head
      | select(.headRefName != $branch or ($own != "" and ($head | ascii_downcase) != $own))
      | ([.files[]?.path | select($set[.])] | join(" ")) as $shared
      | if $shared != "" then "#\(.number)\t\($head):\(.headRefName)\t\($shared)"
        elif (.changedFiles // 0) > (.files | length) then "partial: #\(.number) lists \(.files | length) of its \(.changedFiles) files"
        else empty end)
' <<<"$OPEN" 2>"$ERR_FILE") || skip "the open pull request list did not parse$(error_reason)"

while IFS= read -r line; do
  case "$line" in
    "") ;;
    partial:*) printf 'open-pr-overlap: %s\n' "$line" >&2 ;;
    *) printf '%s\n' "$line" ;;
  esac
done <<<"$OUT"
