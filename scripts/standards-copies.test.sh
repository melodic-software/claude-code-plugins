#!/usr/bin/env bash
# test-scope: scripts/standards-copies.txt lib/* lib/git-hooks/* plugins/guardrails/git-hooks/* plugins/guardrails/lib/* plugins/source-control/scripts/* plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RECORD=scripts/standards-copies.txt
WORK="$(mktemp -d)" || exit 2
UPSTREAM="$WORK/standards.git"
trap 'rm -rf "$WORK"' EXIT

report() {
  printf '%s: %s. It must equal %s in melodic-software/standards at %s. Fix: git restore --source=origin/main --staged --worktree -- %s. To change the file, merge the change in that repository, then copy every file that %s lists from that one commit and record the commit with every mode and blob id; put plugin-only behavior in the wrapper beside the copy. Not a fix: changing or removing its row\n' \
    "$1" "$2" "$3" "$4" "$1" "$RECORD"
}

drift() {
  local commit="" mode blob source copy got
  while read -r mode blob source copy; do
    if [[ "$mode" == commit ]]; then
      commit="$blob"
    elif [[ ! -f "$1/$copy" ]]; then
      report "$copy" 'is missing' "$source" "$commit"
    elif got="$(git hash-object --no-filters -- "$1/$copy")" && [[ "$got" != "$blob" ]]; then
      report "$copy" "has blob id $got, not the recorded $blob" "$source" "$commit"
    elif [[ "$mode" == 100755 && ! -x "$1/$copy" ]]; then
      report "$copy" 'is not executable' "$source" "$commit"
    fi
  done <"$ROOT/$RECORD"
}

unrecorded_file_of() {
  git -C "$1" ls-files -s |
    awk -v blob="$2" -F '[ \t]' 'NR == FNR { recorded[$4]; next } $2 == blob && !($4 in recorded) && !found++ { print $4 }' "$3" -
}

dropped_rows() {
  local mode blob source copy
  while read -r mode blob source copy; do
    [[ "$mode" != commit ]] || continue
    grep -qE "^[0-7]{6} [0-9a-f]{40} [^ ]+ $copy\$" "$1" && continue
    [[ ! -d "$UPSTREAM" ]] || git -C "$UPSTREAM" cat-file -e "origin/main:$source" 2>/dev/null || continue
    [[ -f "$3/$copy" ]] || copy="$(unrecorded_file_of "$3" "$blob" "$1")"
    [[ -n "$copy" ]] || continue
    printf '%s: it has no row for %s, whose content main records as a copy of %s in melodic-software/standards, so nobody would notice an edit. Fix: restore the row and the file from main. Not a fix: editing or renaming the copy\n' \
      "$RECORD" "$copy" "$source"
  done <"$2"
}

fetch_main() {
  git init -q --bare "$1"
  git -C "$1" remote add origin "https://github.com/melodic-software/$2"
  git -C "$1" fetch -q --no-tags "${@:3}" origin main:refs/remotes/origin/main && return
  printf '%s: not compared, because the fetch of melodic-software/%s failed. Fix: run the job again\n' "$RECORD" "$2"
  return 1
}

false_rows() {
  local commit="" mode blob source copy
  while read -r mode blob source copy; do
    if [[ "$mode" == commit ]]; then
      commit="$blob"
      if ! git -C "$UPSTREAM" merge-base --is-ancestor "$commit" origin/main; then
        printf '%s: main of melodic-software/standards does not hold commit %s. Fix: merge the change there, then copy the files from the merged commit. Not a fix: recording a pull request or fork commit\n' "$RECORD" "$commit"
        return
      fi
    elif [[ "$(git -C "$UPSTREAM" ls-tree "$commit" "$source")" != "$mode blob $blob"$'\t'"$source" ]]; then
      printf '%s: the row of %s does not state the mode and blob id of %s in melodic-software/standards at %s. Fix: copy the file from that commit and record its mode and blob id. Not a fix: recording the id of an edited copy, or removing the row\n' \
        "$RECORD" "$copy" "$source" "$commit"
    fi
  done <"$1"
}

false_record() {
  local own="$WORK/own.git"
  fetch_main "$UPSTREAM" standards || return
  false_rows "$1"
  fetch_main "$own" claude-code-plugins --depth=1 --filter=tree:0 || return
  if git -C "$own" show "origin/main:$RECORD" >"$WORK/main-record"; then
    dropped_rows "$1" "$WORK/main-record" "$ROOT"
  fi
}

fails=0
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'ok   - %s\n' "$1"
  else
    printf 'FAIL - %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3" >&2
    fails=$((fails + 1))
  fi
}

check 'the copies equal the recorded standards files' '' "$(drift "$ROOT")"
check 'the record names one full commit' 1 "$(grep -cE '^commit [0-9a-f]{40}$' "$ROOT/$RECORD")"

while read -r mode _ _ copy; do
  [[ "$mode" != commit ]] || continue
  mkdir -p "$WORK/${copy%/*}"
  cp -p "$ROOT/$copy" "$WORK/$copy"
done <"$ROOT/$RECORD"
printf '\n' >>"$WORK/lib/standards-checkout.sh"
printf '\n' >>"$WORK/plugins/guardrails/git-hooks/content-scan.sh"
printf '# shellcheck source=elsewhere.sh\n' >>"$WORK/lib/hook-git.sh"
rm "$WORK/plugins/source-control/scripts/lib/worktree-live-targets.pl"
chmod -x "$WORK/plugins/source-control/scripts/worktree-reap-engine.sh"
check 'an edited, a missing and a non-executable copy are each named' \
  $'lib/hook-git.sh: has\nlib/standards-checkout.sh: has\nplugins/guardrails/git-hooks/content-scan.sh: has\nplugins/source-control/scripts/lib/worktree-live-targets.pl: is\nplugins/source-control/scripts/worktree-reap-engine.sh: is' \
  "$(drift "$WORK" | cut -d ' ' -f 1,2 | sort)"

sed '/ lib\/hook-git\.sh$/d; s/ lib\/hook-json\.sh$/&.renamed/' "$ROOT/$RECORD" >"$WORK/short-record"
check 'a dropped and a renamed row are each named' \
  $'lib/hook-git.sh,\nlib/hook-json.sh,' \
  "$(dropped_rows "$WORK/short-record" "$ROOT/$RECORD" "$ROOT" | cut -d ' ' -f 7)"
mkdir -p "$WORK/moved/lib"
cp "$ROOT/lib/hook-git.sh" "$WORK/moved/lib/hook-git2.sh"
git init -q "$WORK/moved"
git -C "$WORK/moved" -c core.autocrlf=false add lib
grep 'lib/hook-git\.sh$' "$ROOT/$RECORD" >"$WORK/hook-git-row"
check 'a file that is renamed without a row is named' 'lib/hook-git2.sh,' \
  "$(dropped_rows "$WORK/short-record" "$WORK/hook-git-row" "$WORK/moved" | cut -d ' ' -f 7)"
sed 's/hook-git\.sh$/hook-git2.sh/' "$WORK/hook-git-row" >"$WORK/moved-row"
check 'a file that is renamed with its row is not named' '' \
  "$(dropped_rows "$WORK/moved-row" "$WORK/hook-git-row" "$WORK/moved")"
check 'a complete record names no dropped row' '' "$(dropped_rows "$ROOT/$RECORD" "$ROOT/$RECORD" "$ROOT")"

if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  check 'the rows are those of main and state what standards holds at the recorded commit' '' "$(false_record "$ROOT/$RECORD" 2>&1)"
fi

((fails == 0))
