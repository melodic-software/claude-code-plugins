#!/usr/bin/env bash
# ShellCheck follows only a source path it can read in the text (the line or a
# `# shellcheck source=` directive), so naming the basename is a superset of sourcing it.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/shell-portability-scope.sh
. "$SCRIPT_DIR/lib/shell-portability-scope.sh" || exit 2

base=${1:-}
[[ -n "$base" ]] || exit 0

WHOLE_TREE_AS_FAST_PAST_PERCENT=37

whole_tree() {
  printf '::notice::Lint Shell checks the whole tree: %s\n' "$1" >&2
  exit 0
}

changed=$(git diff --no-renames --name-only "$base...HEAD") || whole_tree "git diff against $base failed"
whole='^\.shellcheckrc$|^\.github/workflows/pr-require-checks\.yml$|^scripts/(select-shell-lint-files|lib/shell-portability-scope)\.sh$|^"| '
sourced='(^|/)lib/.*\.(sh|bash)$|-(harness|helpers)\.sh$'

extensionless=$(git ls-files -- ':(exclude,glob)**/*.*') || whole_tree "git ls-files failed"
extensionless_scripts=()
while IFS= read -r path; do
  if shell_portability_scope::is_extensionless_script "$path"; then extensionless_scripts+=("$path"); fi
done <<<"$extensionless"
shell_files=$(git ls-files -- '*.sh' '*.bash' ${extensionless_scripts[@]+"${extensionless_scripts[@]}"}) ||
  whole_tree "git ls-files failed"

declare -A seen=() named=() listed=()
frontier=()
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
    extra+="$(grep "^plugins/$plugin/" <<<"$shell_files")"$'\n'
  fi
done <<<"$changed"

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
  hits=$(git grep -l -w -F "${patterns[@]}" -- '*.sh' '*.bash' ${extensionless_scripts[@]+"${extensionless_scripts[@]}"}) || rc=$?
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
selected_shell=$(grep -cxFf <(printf '%s\n' "$shell_files") <<<"$selected")
tree_shell=$(wc -l <<<"$shell_files")
((selected_shell * 100 <= tree_shell * WHOLE_TREE_AS_FAST_PAST_PERCENT)) ||
  whole_tree "$selected_shell of $tree_shell shell files selected, over the $WHOLE_TREE_AS_FAST_PAST_PERCENT% past which the whole tree lints as fast"
printf '::notice::Lint Shell checks the changed files plus %d file(s) that name a changed library, directly or through another\n' "$dependents" >&2
[[ -z "$selected" ]] || printf '%s\n' "$selected"
