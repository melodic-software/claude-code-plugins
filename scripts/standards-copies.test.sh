#!/usr/bin/env bash
# test-scope: scripts/standards-copies.txt lib/* lib/git-hooks/* plugins/guardrails/git-hooks/* plugins/guardrails/lib/* plugins/source-control/scripts/* plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RECORD=scripts/standards-copies.txt
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

report() {
  printf '%s: %s. It must equal %s in melodic-software/standards at %s. Fix: git restore --source=origin/main --staged --worktree -- %s. To change the file, merge the change in that repository, then copy every file that %s lists from that one commit and record the commit with every mode and blob id; put plugin-only behavior in the wrapper beside the copy. Not a fix: changing or removing its row\n' \
    "$1" "$2" "$3" "$4" "$1" "$RECORD"
}

blob_id() {
  if [[ -n "$1" ]]; then
    sed -E '/^ *# (shellcheck|gitleaks)/d; s/ +# gitleaks:allow.*$//' | git hash-object --stdin
  else
    git hash-object --stdin
  fi
}

drift() {
  local commit="" mode blob source copy ignoring got
  while read -r mode blob source copy ignoring; do
    if [[ "$mode" == commit ]]; then
      commit="$blob"
    elif [[ ! -f "$1/$copy" ]]; then
      report "$copy" 'is missing' "$source" "$commit"
    elif got="$(blob_id "$ignoring" <"$1/$copy")" && [[ "$got" != "$blob" ]]; then
      report "$copy" "has blob id $got, not the recorded $blob" "$source" "$commit"
    elif [[ "$mode" == 100755 && ! -x "$1/$copy" ]]; then
      report "$copy" 'is not executable' "$source" "$commit"
    fi
  done <"$ROOT/$RECORD"
}

false_rows() {
  local commit="" mode blob source copy ignoring upstream="$WORK/standards.git"
  while read -r mode blob source copy ignoring; do
    if [[ "$mode" == commit ]]; then
      commit="$blob"
      git init -q --bare "$upstream"
      if ! git -C "$upstream" fetch -q --no-tags https://github.com/melodic-software/standards main:refs/remotes/origin/main; then
        printf '%s: not compared, because the fetch of melodic-software/standards failed. Fix: run the job again\n' "$RECORD"
        return
      fi
      if ! git -C "$upstream" merge-base --is-ancestor "$commit" origin/main; then
        printf '%s: main of melodic-software/standards does not hold commit %s. Fix: merge the change there, then copy the files from the merged commit. Not a fix: recording a pull request or fork commit\n' "$RECORD" "$commit"
        return
      fi
    elif [[ "$mode $blob" != "$(git -C "$upstream" ls-tree "$commit" "$source" | cut -d ' ' -f 1) $(git -C "$upstream" show "$commit:$source" | blob_id "$ignoring")" ]]; then
      printf '%s: the row of %s does not state the mode and blob id of %s in melodic-software/standards at %s. Fix: copy the file from that commit and record its mode and blob id. Not a fix: recording the id of an edited copy, or removing the row\n' \
        "$RECORD" "$copy" "$source" "$commit"
    fi
  done <"$1"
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

while read -r mode _ _ copy _; do
  [[ "$mode" != commit ]] || continue
  mkdir -p "$WORK/${copy%/*}"
  cp -p "$ROOT/$copy" "$WORK/$copy"
done <"$ROOT/$RECORD"
printf '\n' >>"$WORK/lib/standards-checkout.sh"
printf '\n' >>"$WORK/plugins/guardrails/git-hooks/content-scan.sh"
printf '# shellcheck source=elsewhere.sh\n' >>"$WORK/plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh"
rm "$WORK/plugins/source-control/scripts/lib/worktree-live-targets.pl"
chmod -x "$WORK/plugins/source-control/scripts/worktree-reap-engine.sh"
check 'an edited, a missing and a non-executable copy are each named' \
  $'lib/standards-checkout.sh: has\nplugins/guardrails/git-hooks/content-scan.sh: has\nplugins/source-control/scripts/lib/worktree-live-targets.pl: is\nplugins/source-control/scripts/worktree-reap-engine.sh: is' \
  "$(drift "$WORK" | cut -d ' ' -f 1,2 | sort)"

if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  check 'the rows state what standards holds at the recorded commit' '' "$(false_rows "$ROOT/$RECORD" 2>&1)"
fi

((fails == 0))
