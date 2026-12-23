#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (the user-global layer is JSON)" >&2
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "SKIP: git not installed (team layers apply only in a repository)" >&2
  exit 0
fi

export HOME="$TEST_TMPDIR/home"
mkdir -p "$HOME/.claude"

# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

ROOT="$TEST_TMPDIR/repo"
mkdir -p "$ROOT/.claude" "$ROOT/docs/conventions"
git init -q "$ROOT"
OLD_TEAM="$ROOT/.claude/attribution.json"
OLD_LOCAL="$ROOT/.claude/attribution.local.json"
YAML_TEAM="$ROOT/docs/conventions/attribution.yaml"
YAML_LOCAL="$ROOT/docs/conventions/attribution.local.yaml"
USER_JSON="$HOME/.claude/attribution.json"

reset() { rm -f "$OLD_TEAM" "$OLD_LOCAL" "$YAML_TEAM" "$YAML_LOCAL" "$USER_JSON"; }

layers() { printf '%s\n' ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; }

v=""
list=()

reset
printf '%s\n' '{"stamp_expiry_days": 30, "gates": {"min_n_per_class": 4}, "excluded_paths": ["a/**", "b c/**"]}' >"$USER_JSON"
err="$(cfg_layers_init "$ROOT" 2>&1 >/dev/null)"
assert_eq "an old user-global JSON file prints no warning" "$err" ""
cfg_layers_init "$ROOT"
assert_eq "the old user-global JSON file is not a layer" "$(layers)" ""
cfg_scalar v stamp_expiry_days
assert_eq "a value only the old user-global JSON sets is not read" "$v|$CFG_SOURCE" "|"
cfg_scalar v gates.min_n_per_class
assert_eq "a dotted key in the old user-global JSON is not read" "$v|$CFG_SOURCE" "|"
list=()
cfg_list list excluded_paths
assert_eq "a list in the old user-global JSON is not read" "${#list[@]}|$CFG_SOURCE" "0|"

reset
printf '%s\n' '{"stamp_expiry_days": 30}' >"$OLD_TEAM"
printf '%s\n' '{"stamp_expiry_days": 75}' >"$OLD_LOCAL"
cfg_layers_init "$ROOT"
assert_eq "the old .claude JSON files are not layers" "$(layers)" ""
cfg_scalar v stamp_expiry_days
assert_eq "a value only the old JSON files set is not read" "$v|$CFG_SOURCE" "|"
printf '%s\n' 'stamp_expiry_days: 60' >"$YAML_TEAM"
printf '%s\n' 'stamp_expiry_days: 90' >"$YAML_LOCAL"
cfg_layers_init "$ROOT"
assert_eq "the YAML team layer and personal override are the layers" \
  "$(layers)" "$YAML_TEAM"$'\n'"$YAML_LOCAL"
cfg_scalar v stamp_expiry_days
assert_eq "the YAML personal override supplies the value" "$v|$CFG_SOURCE" "90|$YAML_LOCAL"

reset
printf '%s\n' 'stamp_expiry_days: 60' 'excluded_paths:' '  - y/**' >"$YAML_TEAM"
cfg_layers_init "$ROOT"
assert_eq "the team layer is the sole file layer" "$(layers)" "$YAML_TEAM"
cfg_scalar v stamp_expiry_days
assert_eq "the team value is read" "$v|$CFG_SOURCE" "60|$YAML_TEAM"
cfg_scalar v budgets.corpus_fetch_ceiling
assert_eq "an unsupplied value names no layer" "$v|$CFG_SOURCE" "|"
list=()
cfg_list list excluded_paths
assert_eq "a YAML block list is read" "$(printf '%s|' "${list[@]}")" "y/**|"
assert_eq "a YAML list names its layer" "$CFG_SOURCE" "$YAML_TEAM"

printf '%s\n' 'stamp_expiry_days: 90' 'excluded_paths: []' >"$YAML_LOCAL"
cfg_layers_init "$ROOT"
assert_eq "the personal override comes after the team layer" "$(layers)" "$YAML_TEAM"$'\n'"$YAML_LOCAL"
cfg_scalar v stamp_expiry_days
assert_eq "the personal override refines the team layer" "$v|$CFG_SOURCE" "90|$YAML_LOCAL"
list=(stale)
cfg_list list excluded_paths
assert_eq "an empty YAML personal override list clears the team list" "${#list[@]}|$CFG_SOURCE" "0|$YAML_LOCAL"

reset
printf '%s\n' 'budgets:' '  corpus_fetch_ceiling: 40' >"$YAML_TEAM"
printf '%s\n' 'budgets:' '  corpus_fetch_ceiling: many' >"$YAML_LOCAL"
cfg_layers_init "$ROOT"
cfg_scalar v budgets.corpus_fetch_ceiling '^[0-9]+$'
assert_eq "a value failing the pattern leaves the earlier one" "$v|$CFG_SOURCE" "40|$YAML_TEAM"

cfg_scalar v budgets.corpus_fetch_ceiling '^[0-9]+$' 200
assert_eq "a value a layer sets beats the default argument" "$v|$CFG_SOURCE" "40|$YAML_TEAM"
cfg_scalar v judge_samples '^[0-9]+$' 3
assert_eq "a default argument is used when no layer sets the value, and names no layer" "$v|$CFG_SOURCE" "3|"

printf '%s\n' 'budgets: {corpus_fetch_ceiling: 5}' >"$YAML_LOCAL"
err="$(cfg_layers_init "$ROOT" 2>&1 >/dev/null)"
assert_eq "an unparsable YAML layer is named on stderr" \
  "$([[ "$err" == *"$YAML_LOCAL does not parse"* ]] && echo named || echo "$err")" "named"
cfg_layers_init "$ROOT" 2>/dev/null
assert_eq "an unparsable YAML layer is not a layer" "$(layers)" "$YAML_TEAM"
cfg_scalar v budgets.corpus_fetch_ceiling
assert_eq "an unparsable YAML layer supplies nothing" "$v|$CFG_SOURCE" "40|$YAML_TEAM"

printf '\xEF\xBB\xBF%s\n' 'excluded_paths: []' >"$YAML_LOCAL"
printf '%s\n' '"excluded_paths":' '  - "**/fixtures/**"' >"$YAML_TEAM"
cfg_layers_init "$ROOT"
list=(stale)
cfg_list list excluded_paths
assert_eq "an empty list after a byte-order mark still clears" "${#list[@]}|$CFG_SOURCE" "0|$YAML_LOCAL"
rm -f "$YAML_LOCAL"
cfg_layers_init "$ROOT"
cfg_list list excluded_paths
assert_eq "a quoted key and a quoted glob are read" "$(printf '%s|' "${list[@]}")|$CFG_SOURCE" "**/fixtures/**||$YAML_TEAM"

reset
assert_eq "a malformed userConfig pair is refused" "$(cfg_user_config judge_samples && echo ok || echo refused)" "refused"
assert_eq "a repository key has no userConfig option" "$(cfg_user_config stamp_expiry_days=9 && echo ok || echo refused)" "refused"
cfg_user_config "judge_samples="
cfg_user_config "accuracy.review_agents=\${user_config.accuracy_review_agents}"
assert_eq "an empty or unsubstituted userConfig value is unset" "${#CFG_USER_CONFIG[@]}" "0"

cfg_user_config "budgets.corpus_fetch_ceiling=70"
printf '%s\n' 'stamp_expiry_days: 60' >"$YAML_TEAM"
err="$(cfg_layers_init "$ROOT" 2>&1 >/dev/null)"
assert_eq "no old file prints no warning" "$err" ""
cfg_layers_init "$ROOT"
assert_eq "userConfig comes before the team layer" "$(layers)" "userConfig"$'\n'"$YAML_TEAM"
cfg_scalar v budgets.corpus_fetch_ceiling '^[0-9]+$'
assert_eq "a userConfig value is read and names its layer" "$v|$CFG_SOURCE" "70|userConfig"
cfg_scalar v stamp_expiry_days
assert_eq "the team file is read beside userConfig" "$v|$CFG_SOURCE" "60|$YAML_TEAM"
printf '%s\n' 'budgets:' '  corpus_fetch_ceiling: 80' >"$YAML_LOCAL"
cfg_layers_init "$ROOT"
cfg_scalar v budgets.corpus_fetch_ceiling '^[0-9]+$'
assert_eq "the personal override refines userConfig" "$v|$CFG_SOURCE" "80|$YAML_LOCAL"
CFG_USER_CONFIG=()

reset
printf '%s\n' '{"stamp_expiry_days": 30, "budgets": {"corpus_fetch_ceiling": 50}}' >"$USER_JSON"
cfg_user_config "budgets.corpus_fetch_ceiling=90"
printf '%s\n' 'stamp_expiry_days: 60' >"$YAML_TEAM"
err="$(cfg_layers_init "$ROOT" 2>&1 >/dev/null)"
assert_eq "with an old file beside canonical layers no warning is printed" "$err" ""
cfg_layers_init "$ROOT"
assert_eq "only canonical layers are registered" "$(layers)" "userConfig"$'\n'"$YAML_TEAM"
cfg_scalar v budgets.corpus_fetch_ceiling
assert_eq "userConfig supplies per-user value" "$v|$CFG_SOURCE" "90|userConfig"
cfg_scalar v stamp_expiry_days
assert_eq "the team file supplies repository value" "$v|$CFG_SOURCE" "60|$YAML_TEAM"
CFG_USER_CONFIG=()

reset
mkdir -p "$ROOT/config"
# shellcheck disable=SC2016  # the backticks are the pointer line's own markup
printf '%s\n' '<!-- BEGIN GENERATED: convention-home -->' \
  'Team conventions live in `config`.' \
  '<!-- END GENERATED: convention-home -->' >"$ROOT/AGENTS.md"
printf '%s\n' 'stamp_expiry_days: 10' >"$ROOT/config/attribution.yaml"
printf '%s\n' 'stamp_expiry_days: 20' >"$YAML_TEAM"
cfg_layers_init "$ROOT"
cfg_scalar v stamp_expiry_days
assert_eq "the team YAML is read from the bound home" "$v|$CFG_SOURCE" "10|$ROOT/config/attribution.yaml"
rm -rf "$ROOT/AGENTS.md" "$ROOT/config"

NONREPO="$TEST_TMPDIR/loose"
mkdir -p "$NONREPO/docs/conventions"
printf '%s\n' 'stamp_expiry_days: 5' >"$NONREPO/docs/conventions/attribution.yaml"
cfg_layers_init "$NONREPO"
assert_eq "a non-repo root has no team layer" "${#CFG_LAYERS[@]}" "0"

assert_eq "json_str escapes every control character" \
  "$(json_str $'a\x1b[0m\x01\tb' | jq -c .)" '"a\u001b[0m\u0001\tb"'

assert_eq "guard_operands keeps a name with a gawk namespace before = a file name" \
  "$(awk "$STAMP_AWK"'BEGIN { guard_operands(); print ARGV[1], operand_name(ARGV[1]) }' 'a::b=c.md')" "./a::b=c.md a::b=c.md"

printf '\nPassed: %s  Failed: %s\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
