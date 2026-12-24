#!/usr/bin/env bash
# ShellCheck follows only a source path it can read in the text (the line or a
# `# shellcheck source=` directive), so naming the basename is a superset of sourcing it.
set -uo pipefail

base=${1:-}
[[ -n "$base" ]] || exit 0

WHOLE_TREE_AS_FAST_PAST_PERCENT=37

whole_tree() {
  printf '::notice::Lint Shell checks the whole tree: %s\n' "$1" >&2
  exit 0
}

changed=$(git diff --no-renames --name-only "$base...HEAD") || whole_tree "git diff against $base failed"
whole='^\.shellcheckrc$|^\.github/workflows/pr-require-checks\.yml$|^scripts/select-shell-lint-files\.sh$|^"| '
sourced='(^|/)lib/.*\.(sh|bash)$|-(harness|helpers)\.sh$'

declare -A seen=() named=() listed=()
frontier=()
plugin_specs=()
extra=''
while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  [[ ! $path =~ $whole ]] || whole_tree "$path changed"
  [[ $path =~ $sourced ]] || continue
  frontier+=("$path")
  if [[ $path == plugins/*/* ]]; then
    plugin=${path#plugins/}
    plugin=${plugin%%/*}
    [[ -z "${listed[$plugin]:-}" ]] || continue
    listed[$plugin]=1
    plugin_specs+=("plugins/$plugin/*.sh" "plugins/$plugin/*.bash")
  fi
done <<<"$changed"
((${#plugin_specs[@]} == 0)) || extra="$(git ls-files -- "${plugin_specs[@]}")"$'\n'

while ((${#frontier[@]} > 0)); do
  patterns=()
  for path in "${frontier[@]}"; do
    name=${path##*/}
    [[ -z "${named[$name]:-}" ]] || continue
    named[$name]=1
    patterns+=(-e "$name")
  done
  frontier=()
  ((${#patterns[@]} > 0)) || break
  rc=0
  hits=$(git grep -l -w -F "${patterns[@]}" -- '*.sh' '*.bash') || rc=$?
  [[ "$rc" -le 1 ]] || whole_tree "git grep failed with exit $rc"
  while IFS= read -r hit; do
    [[ -n "$hit" ]] && [[ -z "${seen[$hit]:-}" ]] || continue
    seen[$hit]=1
    frontier+=("$hit")
  done <<<"$hits"
done

dependents=${#seen[@]}
selected=$({
  printf '%s\n' "$changed"
  printf '%s' "$extra"
  [[ "$dependents" -eq 0 ]] || printf '%s\n' "${!seen[@]}"
} | sed '/^$/d' | sort -u)
selected_shell=$(grep -cE '\.(sh|bash)$' <<<"$selected")
tree_shell=$(git ls-files -- '*.sh' '*.bash' | wc -l)
((selected_shell * 100 <= tree_shell * WHOLE_TREE_AS_FAST_PAST_PERCENT)) ||
  whole_tree "$selected_shell of $tree_shell shell files selected, over the $WHOLE_TREE_AS_FAST_PAST_PERCENT% past which the whole tree lints as fast"
printf '::notice::Lint Shell checks the changed files plus %d file(s) that name a changed library, directly or through another\n' "$dependents" >&2
[[ -z "$selected" ]] || printf '%s\n' "$selected"
