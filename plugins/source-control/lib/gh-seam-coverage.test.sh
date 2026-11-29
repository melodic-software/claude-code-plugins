#!/usr/bin/env bash
# test-scope: plugins/source-control/lib/*.sh plugins/source-control/scripts/*.sh plugins/source-control/skills/*/scripts/*.sh plugins/source-control/hooks/*.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

GH_AT_COMMAND_POSITION='(^|[;&|({]|\$\(|(^|[=;&|(])[[:space:]]*`|(^|[^[:alnum:]_])(then|do|else|elif|exec|if|while|until|time|command|xargs|env|!)[[:space:]])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*(timeout([[:space:]]+(-[^[:space:]]+|[0-9.]+[smhd]?))+[[:space:]]+)?gh[[:space:]]+[a-z]'

bare_gh_scripts_skipping_shared_lib_copies() {
  local f code
  while IFS= read -r f; do
    grep -q '^# GENERATED from ' < <(head -3 -- "$f") && continue
    code=$(grep -v '^[[:space:]]*#' -- "$f")
    grep -Eq "$GH_AT_COMMAND_POSITION" <<<"$code" || continue
    grep -q 'lib/gh\.sh' <<<"$code" || printf '%s\n' "${f#"$1"/}"
  done < <(find "$1" -name '*.sh' ! -name '*.test.sh' ! -path '*/evals/*' ! -path '*/fixtures/*' \
    ! -path "$1/lib/gh.sh" -type f | LC_ALL=C sort)
}

mkdir -p "$TEST_TMPDIR/plant/lib"
# shellcheck disable=SC2016 # literal script text
printf '#!/usr/bin/env bash\nn=$(gh pr view 7 --json number -q .number)\n' >"$TEST_TMPDIR/plant/bare.sh"
# shellcheck disable=SC2016 # literal script text
bare_forms=(
  'while gh pr view 1 >/dev/null; do sleep 1; done'
  'until gh pr view 1 >/dev/null; do sleep 1; done'
  'if false; then :; elif gh api user; then :; fi'
  'GH_REPO=o/r gh pr view 1'
  'env GH_REPO=o/r gh pr view 1'
  'timeout 30 gh run list'
  'command gh api user'
  'time gh api user'
  'echo 1 | xargs gh pr view'
  'x=`gh api user`'
)
for i in "${!bare_forms[@]}"; do
  printf '#!/usr/bin/env bash\n%s\n' "${bare_forms[$i]}" >"$TEST_TMPDIR/plant/bare-form-$i.sh"
done
expected=$(cd "$TEST_TMPDIR/plant" && printf '%s\n' bare*.sh | LC_ALL=C sort)
# shellcheck disable=SC2016 # literal script text
printf '#!/usr/bin/env bash\ncommand -v gh >/dev/null\necho "undo gh api user"\necho "a `gh api -i` response"\n' >"$TEST_TMPDIR/plant/probe.sh"
# shellcheck disable=SC2016 # literal script text
printf '#!/usr/bin/env bash\nsource "$(dirname "$0")/lib/gh.sh"\ngh api user | jq .login\n' >"$TEST_TMPDIR/plant/seamed.sh"
printf '#!/usr/bin/env bash\n# gh api is named in a comment only\necho "run: gh repo set-default"\n' >"$TEST_TMPDIR/plant/mention.sh"
printf '#!/usr/bin/env bash\n# GENERATED from lib/x.sh by scripts/sync-shared-copies.sh.\ngh api user\n' >"$TEST_TMPDIR/plant/copy.sh"
assert_eq "the detector names only the scripts that call gh without the seam" "$expected" "$(bare_gh_scripts_skipping_shared_lib_copies "$TEST_TMPDIR/plant")"

out=$(bare_gh_scripts_skipping_shared_lib_copies "$PLUGIN_DIR")
assert_eq "every source-control script that calls gh sources lib/gh.sh, so SOURCE_CONTROL_GH routes it (source lib/gh.sh in each one named)" "" "$out"

[[ $FAILED -eq 0 ]] || exit 1
