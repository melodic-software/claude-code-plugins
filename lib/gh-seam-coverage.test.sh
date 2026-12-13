#!/usr/bin/env bash
# test-scope: plugins/*.sh lib/gh.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
assert_eq() {
  if [[ "$2" == "$3" ]]; then
    printf 'PASS: %s\n' "$1"
  else
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected: [%s]\n  actual:   [%s]\n' "$1" "$2" "$3" >&2
  fi
}

# An assignment prefix's value is a quoted string or an unquoted word, so the text inside
# msg="the gh pr subcommand" is not read as a command.
ASSIGNMENT_VALUE='("[^"]*"|'"'[^']*'"'|[^[:space:]"'"'"']*)'
GH_AT_COMMAND_POSITION='(^|[;&|({]|\$\(|(^|[=;&|(])[[:space:]]*`|(^|[^[:alnum:]_])(then|do|else|elif|exec|if|while|until|time|command|xargs|env|!)[[:space:]])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*='"$ASSIGNMENT_VALUE"'[[:space:]]+)*(timeout([[:space:]]+(-[^[:space:]]+|[0-9.]+[smhd]?))+[[:space:]]+)?gh[[:space:]]+[a-z]'

bare_gh_scripts_skipping_shared_lib_copies() {
  local f code
  while IFS= read -r f; do
    grep -q '^# GENERATED from ' < <(head -3 -- "$f") && continue
    code=$(grep -v '^[[:space:]]*#' -- "$f")
    grep -Eq "$GH_AT_COMMAND_POSITION" <<<"$code" || continue
    grep -q 'lib/gh\.sh' <<<"$code" || printf '%s\n' "${f#"$1"/}"
  done < <(find "$1" -name '*.sh' ! -name '*.test.sh' ! -path '*/evals/*' ! -path '*/fixtures/*' \
    -type f | LC_ALL=C sort)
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
  'GH_REPO="o/r" gh pr view 1'
  "GH_REPO='o/r' gh pr view 1"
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
printf '#!/usr/bin/env bash\ntrue && msg="the gh pr subcommand is not literal"\nBINS="claude gh dotnet"\nx=1 && y='"'"'a gh api call'"'"'\n' >"$TEST_TMPDIR/plant/quoted.sh"
# shellcheck disable=SC2016 # literal script text
printf '#!/usr/bin/env bash\nsource "$(dirname "$0")/lib/gh.sh"\ngh api user | jq .login\n' >"$TEST_TMPDIR/plant/seamed.sh"
printf '#!/usr/bin/env bash\n# gh api is named in a comment only\necho "run: gh repo set-default"\n' >"$TEST_TMPDIR/plant/mention.sh"
printf '#!/usr/bin/env bash\n# GENERATED from lib/x.sh by scripts/sync-shared-copies.sh.\ngh api user\n' >"$TEST_TMPDIR/plant/lib/gh.sh"
assert_eq "the detector names only the scripts that call gh without the seam" "$expected" "$(bare_gh_scripts_skipping_shared_lib_copies "$TEST_TMPDIR/plant")"

# Scripts that still call gh without lib/gh.sh. Remove a line when its script sources the
# plugin's lib/gh.sh copy (a plugin without one registers lib/gh.sh and lib/gh-reads.sh in
# scripts/shared-copies.txt); add none.
pending=(
  # A help probe (`gh issue artifact --help`) that makes no API call.
  work-items/tools/work-item-tracker/lib/gh-version.sh
  # An awk pattern that matches gh commands in the file under audit.
  plugin-quality/skills/audit/scripts/collect-standards.sh
  # A behavior-probe payload: the probe checks that a hook blocks this command.
  harness-ops/skills/behavior-probes/cases/lib/bot-thread-repo.sh
  code-tidying/skills/tidy/scripts/open-pr-count.sh
  coupling/skills/reduce/scripts/collision-hotspots.sh
  kindle-dedrm/skills/manage/scripts/check-drift.sh
  repo-hygiene/skills/clean/scripts/git-branch-audit.sh
  repo-hygiene/skills/clean/scripts/lib/clean-common.sh
  wizard/skills/generate/template.sh
  work-items/scripts/backfill-capability-tier-labels.sh
  work-items/tools/work-item-tracker/conformance/bindings/github.sh
  work-items/tools/work-item-tracker/conformance/e2e-probe.sh
)
out=$(bare_gh_scripts_skipping_shared_lib_copies "$REPO_ROOT/plugins")
assert_eq "every plugin script that calls gh sources its plugin's lib/gh.sh, so lib/gh-reads.sh logs and gates the call (source lib/gh.sh in each one named; drop a pending line that no longer appears)" \
  "$(printf '%s\n' "${pending[@]}" | LC_ALL=C sort)" "$out"

[[ $FAILED -eq 0 ]] || exit 1
