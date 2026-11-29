#!/usr/bin/env bash
# portability-scope: the open pull requests and their files are read through gh; the branch's own files are local git.
set -uo pipefail
# shellcheck source=../../../lib/gh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../../lib/gh.sh"

usage() {
  cat <<'EOF'
open-pr-overlap.sh: list the open pull requests that change a file this branch changes.

Usage:
  open-pr-overlap.sh --dir <checkout> --base <ref> [--branch <name>] [--repo <owner/name>]

  --dir     the checkout being opened
  --base    the base ref the branch's changes are diffed from (merge base), e.g. origin/main
  --branch  the head branch, left out of the list (default: the checkout's current branch)
  --repo    the repository to list (default: the one gh resolves from --dir)

Prints one line per overlapping open pull request, newest first:
  #<number><TAB><head branch><TAB><title><TAB><shared paths, space-separated>
Nothing printed means no open pull request changes the same files.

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

DIR="" BASE="" BRANCH="" REPO=""
while (($#)); do
  case "$1" in
    -h | --help) usage ;;
    --dir | --base | --branch | --repo)
      [[ $# -ge 2 && -n "$2" ]] || die "$1 needs a value"
      case "$1" in
        --dir) DIR="$2" ;;
        --base) BASE="$2" ;;
        --branch) BRANCH="$2" ;;
        --repo) REPO="$2" ;;
      esac
      shift 2
      ;;
    *) die "unexpected argument '$1'" ;;
  esac
done
[[ -n "$DIR" && -n "$BASE" ]] || die "--dir and --base are required"
cd -- "$DIR" 2>/dev/null || die "--dir names no directory: '$DIR'"

[[ -n "$BRANCH" ]] || BRANCH=$(git branch --show-current 2>/dev/null)
MINE=$(git diff --name-only "$BASE...HEAD" 2>/dev/null) || skip "git diff $BASE...HEAD failed"
[[ -n "$MINE" ]] || exit 0
command -v jq >/dev/null 2>&1 || skip "jq not found on PATH"

OPEN=$(gh pr list --state open --limit 100 --json number,title,headRefName,files ${REPO:+--repo "$REPO"} 2>/dev/null) ||
  skip "the open pull request list could not be read"

jq -r --arg branch "$BRANCH" --arg mine "$MINE" '
  ($mine | split("\n") | map(select(length > 0)) | map({(.): true}) | add) as $set
  | .[] | select(.headRefName != $branch)
  | [.files[]?.path | select($set[.])] as $shared
  | select($shared | length > 0)
  | "#\(.number)\t\(.headRefName)\t\(.title)\t\($shared | join(" "))"
' <<<"$OPEN" 2>/dev/null || skip "the open pull request list did not parse"
