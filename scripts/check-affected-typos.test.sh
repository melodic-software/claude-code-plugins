#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/check-affected-gates.txt .github/actions/pr-require-checks/lint-repo/action.yml
# shellcheck disable=SC2016
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

unset CI STANDARDS_DIR
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
workflow="$repo/.github/workflows/pr-require-checks.yml"
mkdir -p "$repo/scripts" "${workflow%/*}" "$tmp/bin"
git_init_test_repo "$repo" || exit 2
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
: >"$repo/_typos.toml"
cat >"$workflow" <<'YAML'
jobs:
  lint-repo:
    steps:
      - name: Spell-check
        id: typos
        with:
          config: _typos.toml
          exclude: plugins/*/skills/*/vendor/** plugins/*/tools/*/vendor/**
      - name: Machine paths
        id: machine_paths
        with:
          exclude: >-
            :(exclude)vendor/**
YAML
printf '#!/usr/bin/env bash\necho "typos ran: $*" >&2\nexit "${STUB_TYPOS:-0}"\n' >"$tmp/bin/typos"
chmod +x "$tmp/bin/typos"
export PATH="$tmp/bin:$PATH"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base
printf 'data\n' >"$repo/notes.txt"
git_test_config "$repo" add notes.txt
git_test_config "$repo" commit -q -m change

path_without() {
  local d out='' dirs
  IFS=: read -ra dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    [[ -x "$d/$1" ]] || out+="${out:+:}$d"
  done
  printf '%s' "$out"
}
run() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  RC=0
  OUT="$(cd "$repo" && env ${envs[@]+"${envs[@]}"} bash scripts/check-affected.sh --no-fetch "$@" 2>"$tmp/err")" || RC=$?
  ERR="$(cat "$tmp/err")"
}
check() {
  if eval "$2"; then ok "$1"; else bad "$1" "rc=$RC out=$OUT err=$ERR"; fi
}

run STUB_TYPOS=2 -- --base base
check "a typos exit of 2 is a finding, not a check that could not run" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR != *"SKIP typos"* ]]'
run STUB_TYPOS=1 -- --base base
check "a typos finding fails the typos check" '[[ $RC == 1 && $ERR == *"FAIL typos"* ]]'
check "typos gets the config, the exclusions and the changed files" \
  '[[ $ERR == *"typos ran: --config "*"/_typos.toml --force-exclude --exclude plugins/*/skills/*/vendor/**"*"-- notes.txt"* ]]'
run PATH="$(path_without typos)" -- --base base
check "a missing typos is left to CI, not a skip or a failure" \
  '[[ $ERR != *"FAIL typos"* && $ERR == *"CI only: typos (typos not installed here)"* && $ERR != *"SKIP typos"* ]]'
run CI=true -- --base base
check "in CI an unreadable standards org layer fails typos instead of falling back to the tree's config" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"standards org layer"* && $ERR != *"typos ran"* ]]'
run STUB_TYPOS=1 -- --base base
check "on a workstation the same run falls back to the tree's _typos.toml" '[[ $ERR == *"typos ran: --config "*"/_typos.toml"* ]]'
pre_typos="$(git_test_config "$repo" rev-parse HEAD)"
sed -i.bak 's|exclude: plugins/.*|& legacy/samples/**|' "$workflow" && rm -f "$workflow.bak"
git_test_config "$repo" commit -q -am typos-exclude
run STUB_TYPOS=1 -- --base base
check "typos takes an exclusion the branch adds to the workflow" \
  '[[ $ERR == *"--exclude plugins/*/tools/*/vendor/** --exclude legacy/samples/** "* ]]'
sed -i.bak 's|exclude: plugins/.*|exclude:|' "$workflow" && rm -f "$workflow.bak"
git_test_config "$repo" commit -q -am typos-no-globs
run -- --base base
check "a workflow typos step with no exclude globs fails typos closed" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"no exclude globs"* && $ERR != *"typos ran"* ]]'
sed -i.bak '/^ *exclude:$/d' "$workflow" && rm -f "$workflow.bak"
git_test_config "$repo" commit -q -am typos-no-exclude
run -- --base base
check "a typos step with no exclude fails closed, not reading the next step's" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"no exclude globs"* && $ERR != *"typos ran"* ]]'
sed -i.bak 's|config: _typos.toml|&\
          exclude: >-\
            folded/**|' "$workflow" && rm -f "$workflow.bak"
git_test_config "$repo" commit -q -am typos-folded
run STUB_TYPOS=1 -- --base base
check "a folded typos exclude is read, as the composite splits it" \
  '[[ $ERR == *"typos ran: --config "*" --force-exclude --exclude folded/** -- "* ]]'
typos_options_workflow() {
  cat >"$workflow" <<YAML
jobs:
  lint-repo:
    steps:
      - name: Spell-check
        id: typos
        with:
          options-json: $1
      - name: Machine paths
        id: machine_paths
        with:
          exclude: >-
            :(exclude)vendor/**
YAML
  git_test_config "$repo" commit -q -am "$2"
}
typos_options_workflow "\${{ format('{{\"standards-ref\":{0},\"paths\":{1},\"exclude\":\"opt/** plugins/*/vendor/**\"}}', toJSON(steps.standards.outputs.sha || 'main'), toJSON(steps.typos_paths.outputs.paths)) }}" typos-options-format
run STUB_TYPOS=1 -- --base base
check "a typos exclude inside a format() options-json is read, as the composite reads it" \
  '[[ $ERR == *"typos ran: --config "*"/_typos.toml --force-exclude --exclude opt/** --exclude plugins/*/vendor/** -- "* ]]'
: >"$repo/alt-typos.toml"
git_test_config "$repo" add alt-typos.toml
typos_options_workflow "'{\"config\":\"alt-typos.toml\",\"exclude\":\"lit/**\"}'" typos-options-literal
run STUB_TYPOS=1 -- --base base
check "the typos config and exclude inside a literal options-json are read" \
  '[[ $ERR == *"typos ran: --config "*"/alt-typos.toml --force-exclude --exclude lit/** -- "* ]]'
typos_options_workflow "\${{ format('{{\"exclude\":{0}}}', toJSON(vars.TYPOS_EXCLUDE)) }}" typos-options-expression
run -- --base base
check "a typos exclude that only CI can evaluate fails typos closed" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"no exclude globs"* && $ERR != *"typos ran"* ]]'
git_test_config "$repo" rm -q .github/workflows/pr-require-checks.yml
git_test_config "$repo" commit -q -m typos-no-workflow
run -- --base base
check "a missing workflow fails typos closed" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"pr-require-checks.yml"* && $ERR != *"typos ran"* ]]'
git_test_config "$repo" reset -q --hard "$pre_typos"

mkdir -p "$repo/.github/actions/pr-require-checks/lint-repo"
cp "$SELF_DIR/../.github/actions/pr-require-checks/lint-repo/action.yml" "$repo/.github/actions/pr-require-checks/lint-repo/"
git_test_config "$repo" add .github/actions/pr-require-checks/lint-repo/action.yml
git_test_config "$repo" commit -q -m own-lint-workflow
run STUB_TYPOS=1 -- --base base
check "this repository's own lint workflow gives the typos check exclude globs" \
  '[[ $ERR == *"typos ran: --config "*" --force-exclude --exclude "* && $ERR != *"no exclude globs"* ]]'

test_harness::report
