#!/usr/bin/env bash
# Exit:
#   0  next step found; under an in-progress step a dirty tree means resume
#   1  error: no markers in the body, or the open-PR listing reached its limit; any other
#      unlisted code is a failed gh, git, or jq
#   10 no sweep PR
#   11 the sweep PR is merged or closed
#   12 dirty tree and the next step is pending, not in progress
#   13 all steps done
#   14 one open sweep PR, on another branch: git fetch origin <branch>, git worktree add
#      <path> <branch>, rerun there
#   15 several open sweep PRs: listed, pick one
# shellcheck disable=SC2311 # gh (lib/gh.sh) and the msys jq are one-command wrappers, so their status still reaches set -e
set -euo pipefail
_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/playbooks/lib/gh.sh
. "${_sd%/*/*/*}/lib/gh.sh"
unset _sd

case ${REPO_SWEEP_OSTYPE:-${OSTYPE-}} in
  msys* | cygwin*) type -P jq >/dev/null && jq() { command jq -b "$@"; } ;;
  *) ;;
esac

prefix=chore/repo-sweep-
fields=number,state,mergeable,headRefName,baseRefName,body,isCrossRepository
limit=1000
safe_branch='^chore/repo-sweep-[A-Za-z0-9._-]+$'
top=$(git rev-parse --show-toplevel)
cd "$top"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

branch=$(git symbolic-ref -q --short HEAD || true)
if [[ $branch == "$prefix"* ]]; then
  gh pr list --state all --head "$branch" --limit "$limit" --json "$fields" >"$tmp/prs"
  jq '[.[] | select(.isCrossRepository | not)] | (map(select(.state == "OPEN")) + .)[0] // empty' \
    "$tmp/prs" >"$tmp/pr"
else
  gh pr list --state open --limit "$limit" --json number,headRefName,isCrossRepository >"$tmp/prs"
  listed=$(jq length "$tmp/prs")
  if ((listed >= limit)); then
    printf 'state.sh: the open-PR listing reached its %s-PR limit; a sweep PR may be missing from it\n' "$limit" >&2
    exit 1
  fi
  jq -r --arg re "$safe_branch" \
    '.[] | select((.isCrossRepository | not) and (.headRefName | test($re))) | "sweep \(.number) \(.headRefName)"' \
    "$tmp/prs" >"$tmp/open"
  case $(wc -l <"$tmp/open" | tr -d ' ') in
    0) exit 10 ;;
    1)
      read -r _ number head <"$tmp/open"
      printf 'pr %s\nbranch %s\npr-state OPEN\n' "$number" "$head"
      exit 14
      ;;
    *)
      cat "$tmp/open"
      exit 15
      ;;
  esac
fi
[[ -s $tmp/pr ]] || exit 10

jq -r '"pr \(.number)\nbranch \(.headRefName)\npr-state \(.state)"' "$tmp/pr"
# shellcheck disable=SC2310 # jq may be the one-command -b wrapper above; errexit inside it changes nothing
[[ $(jq -r .state "$tmp/pr") == OPEN ]] || exit 11
jq -r 'select(.mergeable == "CONFLICTING") | "mergeable CONFLICTING"' "$tmp/pr"
jq -r .body "$tmp/pr" | tr -d '\r' | awk '
  /^<!-- repo-sweep:end -->/ { if (inb) exit; next }
  inb { print; next }
  match($0, /^<!-- repo-sweep:begin playbook=[a-z0-9-]+ -->/) { inb = 1; print }' >"$tmp/block"
if [[ ! -s $tmp/block ]]; then
  printf 'state.sh: no repo-sweep markers in the body of PR #%s\n' "$(jq -r .number "$tmp/pr")" >&2
  exit 1
fi
sed -n '1s/^<!-- repo-sweep:begin playbook=\([^ ]*\) -->.*/playbook \1/p' "$tmp/block"

dirty=no
[[ -n $(git status --porcelain -- ':/' ':(top,exclude).work') ]] && dirty=yes
printf 'dirty %s\n' "$dirty"

base=origin/$(jq -r .baseRefName "$tmp/pr")
range=$base..HEAD
if ! git rev-parse -q --verify "$base" >/dev/null; then
  printf 'state.sh: %s not found; reading trailers from all of HEAD\n' "$base" >&2
  range=HEAD
fi
git log --format='%h %(trailers:key=Playbook-Step,valueonly,separator=%x20)' "$range" >"$tmp/log"

awk -v logf="$tmp/log" '
  BEGIN {
    while ((getline l < logf) > 0) {
      k = split(l, t, " ")
      if (k < 2) continue
      nc++; sha[nc] = t[1]; vals[nc] = substr(l, length(t[1]) + 2); cnt[nc] = k - 1; names[nc] = " "
      for (j = 2; j <= k; j++) { sub(/@[^@]*$/, "", t[j]); names[nc] = names[nc] t[j] " " }
    }
  }
  NR > 1 && match($0, /^- \[[ ~xX]\] /) {
    mark = substr($0, 4, 1); rest = substr($0, 7); i = index(rest, ": ")
    if (!i) next
    id = substr(rest, 1, i - 1); tail = substr(rest, i + 2)
    if (id !~ /^[a-z0-9-]+$/) { print "state.sh: unsafe step id: " id > "/dev/stderr"; bad = 1; exit }
    if (mark ~ /[xX]/ && tail ~ /(, committed [0-9a-f]+|, no findings|, no fix-eligible findings \([0-9]+ report-only\)|, findings declined \([0-9]+\)|, filed [^ ,]+)(, partial coverage: .+)?$|(^|, )not applicable: .+$/) next
    n = split(tail, s, /, */)
    for (c = 1; c <= nc; c++) {
      if (cnt[c] != n) continue
      for (j = 1; j <= n; j++) { sk = s[j]; sub(/@[^@]*$/, "", sk); if (!index(names[c], " " sk " ")) break }
      if (j > n) break
    }
    if (c <= nc) { print "untick-committed " id " " sha[c] " " vals[c]; next }
    if (mark ~ /[xX]/) { print "done-unverified " id; next }
    if (mark == "~" && !prog) prog = id
    if (mark == " " && !pend) pend = id
  }
  END {
    if (bad) exit 1
    if (prog) print "next " prog " in-progress"
    else if (pend) print "next " pend " pending"
  }' "$tmp/block" >"$tmp/out"
cat "$tmp/out"

next=$(grep '^next ' "$tmp/out" || true)
[[ -n $next ]] || exit 13
[[ $next == *" pending" && $dirty == yes ]] && exit 12
exit 0
