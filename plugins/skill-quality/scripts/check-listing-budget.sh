#!/usr/bin/env bash
set -uo pipefail
unset CDPATH

usage() {
  cat <<'EOF'
Report the shared skill-listing character budget across one or more skills roots (advisory).

Usage:
  check-listing-budget.sh [--from-settings] [<skills-root> ...]
  check-listing-budget.sh --help

  --from-settings                      report the budget this machine resolves instead of the documented default:
                                       SLASH_COMMAND_TOOL_CHAR_BUDGET, else skillListingBudgetFraction from the
                                       first of .claude/settings.local.json, .claude/settings.json and
                                       ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json that sets it
  <skills-root>                        pooled into one aggregate; with none, one root resolves as check-skill.sh does.
                                       A root named skills also counts the workflows/*.js beside it, each
                                       as its meta description and whenToUse, and warns on one whose
                                       combined text is over the description_warn setting (default 350).
                                       A root given twice, under any spelling, is counted once.
                                       Lengths are in code points, as check-skill.sh measures them
  CHECK_SKILL_LISTING_BUDGET_CHARS     fixed aggregate budget in characters (default 8000)
  CHECK_SKILL_LISTING_CONTEXT_TOKENS   context window to derive the budget from
  CHECK_SKILL_LISTING_BUDGET_FRACTION  budget fraction (default 0.01)
  CHECK_SKILL_LISTING_CHARS_PER_TOKEN  characters per token (default 4)
  CHECK_SKILL_LISTING_MAX_DESC_CHARS   per-entry cap applied before summing (default 1536)
  CHECK_SKILL_SKILLS_ROOT              single-root override for the no-argument form

Exit 0 always (report-only), except a usage/env error (exit 2).
EOF
}

FROM_SETTINGS=0
while [[ "${1:-}" == -* ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --from-settings) FROM_SETTINGS=1 ;;
    *)
      printf 'Error: unknown option: %s (run with --help)\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./skill-frontmatter.sh
source "$SCRIPT_DIR/skill-frontmatter.sh"
REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
HAVE_GIT=0
if [[ -n "$REPO_ROOT" && -d "$REPO_ROOT" ]]; then
  HAVE_GIT=1
fi

require_positive_number() {
  local name="$1" val="$2" kind="${3:-int}"
  local pattern='^[0-9]+$'
  [[ "$kind" == "num" ]] && pattern='^([0-9]+(\.[0-9]+)?|\.[0-9]+)$'
  if [[ ! "$val" =~ $pattern ]] || ! awk -v v="$val" 'BEGIN { exit (v > 0) ? 0 : 1 }'; then
    printf 'Error: %s must be a positive number, got: %s\n' "$name" "$val" >&2
    exit 2
  fi
}

to_decimal() {
  printf '%s' "$((10#$1))"
}

MAX_DESC_CHARS="${CHECK_SKILL_LISTING_MAX_DESC_CHARS:-1536}"
require_positive_number CHECK_SKILL_LISTING_MAX_DESC_CHARS "$MAX_DESC_CHARS" int
MAX_DESC_CHARS="$(to_decimal "$MAX_DESC_CHARS")"
JOINER_CHARS=3

BUDGETS=()
SOURCES=()
BUDGET_IS_DEFAULT=0
FRACTION=""
FRACTION_SOURCE=""

add_reconstructed_row() {
  local tokens="$1" chars
  require_positive_number CHECK_SKILL_LISTING_CHARS_PER_TOKEN "$CHARS_PER_TOKEN" num
  if ! chars="$(awk -v t="$tokens" -v c="$CHARS_PER_TOKEN" -v f="$FRACTION" \
    'BEGIN { printf "%d", t * c * f }' 2>/dev/null)" || [[ -z "$chars" ]] || ((chars <= 0)); then
    printf 'Error: could not compute a budget from %s tokens x %s chars/token x %s\n' \
      "$tokens" "$CHARS_PER_TOKEN" "$FRACTION" >&2
    exit 2
  fi
  BUDGETS+=("$chars")
  SOURCES+=("reconstructed: $tokens tokens x $CHARS_PER_TOKEN chars/token x $FRACTION")
}

read_settings_fraction() {
  local project_dir="${CLAUDE_PROJECT_DIR:-}" config_dir="${CLAUDE_CONFIG_DIR:-}" f hit
  local candidates=() existing=()
  [[ -z "$project_dir" && "$HAVE_GIT" == 1 ]] && project_dir="$REPO_ROOT"
  [[ -n "$project_dir" ]] && candidates+=("$project_dir/.claude/settings.local.json" "$project_dir/.claude/settings.json")
  [[ -z "$config_dir" && -n "${HOME:-}" ]] && config_dir="$HOME/.claude"
  [[ -n "$config_dir" ]] && candidates+=("$config_dir/settings.json")
  for f in "${candidates[@]}"; do
    [[ -f "$f" ]] && existing+=("$f")
  done
  FRACTION="0.01"
  FRACTION_SOURCE="documented default (no settings file read sets skillListingBudgetFraction)"
  ((${#existing[@]} > 0)) || return 0
  if ! command -v jq >/dev/null 2>&1; then
    printf 'Error: --from-settings needs jq to read %s\n' "${existing[*]}" >&2
    exit 2
  fi
  if ! hit="$(jq -r 'objects | select((.skillListingBudgetFraction | type) == "number")
      | "\(input_filename)\t\(.skillListingBudgetFraction)"' "${existing[@]}" | tr -d '\r')"; then
    printf 'Error: could not parse settings JSON among: %s\n' "${existing[*]}" >&2
    exit 2
  fi
  hit="${hit%%$'\n'*}"
  [[ -n "$hit" ]] || return 0
  FRACTION="${hit##*$'\t'}"
  FRACTION_SOURCE="settings:${hit%$'\t'*}"
  require_positive_number "skillListingBudgetFraction in ${hit%$'\t'*}" "$FRACTION" num
}

if [[ -n "${CHECK_SKILL_LISTING_BUDGET_CHARS:-}" ]]; then
  require_positive_number CHECK_SKILL_LISTING_BUDGET_CHARS "$CHECK_SKILL_LISTING_BUDGET_CHARS" int
  BUDGETS+=("$(to_decimal "$CHECK_SKILL_LISTING_BUDGET_CHARS")")
  SOURCES+=("override (CHECK_SKILL_LISTING_BUDGET_CHARS)")
  if [[ -n "${CHECK_SKILL_LISTING_CONTEXT_TOKENS:-}" ]]; then
    printf 'Note: CHECK_SKILL_LISTING_BUDGET_CHARS takes precedence; ignoring CHECK_SKILL_LISTING_CONTEXT_TOKENS=%s\n' \
      "$CHECK_SKILL_LISTING_CONTEXT_TOKENS" >&2
  fi
elif ((FROM_SETTINGS)) && [[ -n "${SLASH_COMMAND_TOOL_CHAR_BUDGET:-}" ]]; then
  require_positive_number SLASH_COMMAND_TOOL_CHAR_BUDGET "$SLASH_COMMAND_TOOL_CHAR_BUDGET" int
  BUDGETS+=("$(to_decimal "$SLASH_COMMAND_TOOL_CHAR_BUDGET")")
  SOURCES+=("env:SLASH_COMMAND_TOOL_CHAR_BUDGET")
else
  CHARS_PER_TOKEN="${CHECK_SKILL_LISTING_CHARS_PER_TOKEN:-4}"
  if [[ -n "${CHECK_SKILL_LISTING_BUDGET_FRACTION:-}" ]]; then
    FRACTION="$CHECK_SKILL_LISTING_BUDGET_FRACTION"
    FRACTION_SOURCE="override (CHECK_SKILL_LISTING_BUDGET_FRACTION)"
    require_positive_number CHECK_SKILL_LISTING_BUDGET_FRACTION "$FRACTION" num
  elif ((FROM_SETTINGS)); then
    read_settings_fraction
    [[ "$FRACTION_SOURCE" == documented* ]] && BUDGET_IS_DEFAULT=1
  fi
  if [[ -n "${CHECK_SKILL_LISTING_CONTEXT_TOKENS:-}" ]]; then
    require_positive_number CHECK_SKILL_LISTING_CONTEXT_TOKENS "$CHECK_SKILL_LISTING_CONTEXT_TOKENS" int
    [[ -n "$FRACTION" ]] || FRACTION="0.01"
    BUDGET_IS_DEFAULT=0
    add_reconstructed_row "$(to_decimal "$CHECK_SKILL_LISTING_CONTEXT_TOKENS")"
  elif [[ -n "$FRACTION" ]]; then
    add_reconstructed_row 200000
    add_reconstructed_row 1000000
  else
    BUDGETS+=(8000)
    SOURCES+=("documented default (SLASH_COMMAND_TOOL_CHAR_BUDGET fallback)")
    BUDGET_IS_DEFAULT=1
  fi
fi

ROOTS=()
EXPLICIT_ROOTS=0
if (($# > 0)); then
  ROOTS=("$@")
  EXPLICIT_ROOTS=1
else
  skill_settings::skills_root "$HAVE_GIT" "$REPO_ROOT"
  case $? in
    1)
      printf 'Error: not in a git repo and no skills root set — set CHECK_SKILL_SKILLS_ROOT (or CLAUDE_PROJECT_DIR), pass an explicit skills root, or run from inside a git repository\n' >&2
      exit 2
      ;;
    2)
      printf 'Error: relative skills root %s needs CLAUDE_PROJECT_DIR or a git repository to anchor against\n' "$SKILLS_ROOT" >&2
      exit 2
      ;;
    *) ;;
  esac
  ROOTS=("$SKILLS_ROOT")
fi

CONTRIB_FILE="$(mktemp)"
FILE_LIST="$(mktemp)"
WORKFLOW_FILE="$(mktemp)"
trap 'rm -f "$CONTRIB_FILE" "$FILE_LIST" "$WORKFLOW_FILE"' EXIT

FOUND_ROOTS=0
SKILL_ENTRIES=()
SEEN_ROOTS=$'\n'
SEEN_WORKFLOW_DIRS=$'\n'
for root in "${ROOTS[@]}"; do
  if [[ ! -d "$root" ]]; then
    if ((EXPLICIT_ROOTS)); then
      printf 'Error: skills root does not exist: %s\n' "$root" >&2
      exit 2
    fi
    continue
  fi
  root_phys="$(cd -- "$root" && pwd -P)" || root_phys="$root"
  if [[ "$SEEN_ROOTS" == *$'\n'"$root_phys"$'\n'* ]]; then
    printf 'Note: %s is the same directory as an earlier root; it is counted once\n' "$root" >&2
  else
    SEEN_ROOTS+="$root_phys"$'\n'
    FOUND_ROOTS=$((FOUND_ROOTS + 1))
    for skill_md in "$root"/*/SKILL.md; do
      [[ -f "$skill_md" ]] || continue
      SKILL_ENTRIES+=("$root"$'\t'"$skill_md")
    done
  fi
  root_dir="${root//\\//}"
  root_dir="${root_dir%/}"
  [[ "$root_dir" == skills || "$root_dir" == */skills ]] || continue
  workflow_dir="$(cd -- "$(dirname -- "$root_dir")/workflows" 2>/dev/null && pwd -P)" || continue
  [[ -d "$workflow_dir" && "$SEEN_WORKFLOW_DIRS" != *$'\n'"$workflow_dir"$'\n'* ]] || continue
  SEEN_WORKFLOW_DIRS+="$workflow_dir"$'\n'
  for workflow_js in "$workflow_dir"/*.js; do
    [[ -f "$workflow_js" ]] || continue
    SKILL_ENTRIES+=("$root"$'\t'"$workflow_js")
  done
done
if ((${#SKILL_ENTRIES[@]} > 0)); then
  printf '%s\n' "${SKILL_ENTRIES[@]}" >"$FILE_LIST"
fi

if ! AWK_RESULT="$(LC_ALL=C awk -F'\t' \
  -v max="$MAX_DESC_CHARS" -v joiner_chars="$JOINER_CHARS" -v out="$CONTRIB_FILE" \
  -v wf_out="$WORKFLOW_FILE" -f "$SCRIPT_DIR/awk/strip-yaml-comment.awk" \
  -f "$SCRIPT_DIR/listing-budget/js-meta.awk" -f "$SCRIPT_DIR/listing-budget/workflow-entry.awk" \
  -f "$SCRIPT_DIR/listing-budget/frontmatter-text.awk" -f "$SCRIPT_DIR/listing-budget/listing-entries.awk" \
  -- "$FILE_LIST")"; then
  printf 'Error: the single-pass frontmatter scan failed; refusing to report a partial aggregate\n' >&2
  exit 2
fi
read -r TOTAL ENTRY_COUNT WORKFLOW_COUNT <<<"$AWK_RESULT"

if ((FOUND_ROOTS == 0)); then
  printf 'Error: no skills root found among: %s\n' "${ROOTS[*]}" >&2
  exit 2
fi

if ((ENTRY_COUNT + WORKFLOW_COUNT == 0)); then
  printf 'No listing-eligible skills found under: %s\n' "${ROOTS[*]}"
  printf '\nCHECK-LISTING-BUDGET: 0 skills, nothing to report\n'
  exit 0
fi

DESC_WARN_DEFAULT=350
DESC_FIELD_CAP=1024
# shellcheck disable=SC2329 # false-positive: skill_settings calls it by name
budget_note() {
  printf 'Note: %s\n' "$1" >&2
}

WORKFLOW_WARNS=()
if ((WORKFLOW_COUNT > 0)); then
  if ((HAVE_GIT)); then
    skill_settings::load_layers "$REPO_ROOT" budget_note "description_warn uses its default"
  fi
  skill_settings::resolve description_warn "$DESC_WARN_DEFAULT" "$DESC_FIELD_CAP" budget_note
  while IFS=$'\t' read -r len wname wpath; do
    ((len > SETTING_VALUE)) || continue
    printf -v warn_line 'WARN: workflow %s listing text is %d chars (description - whenToUse), above the description_warn setting %d from %s: %s' \
      "$wname" "$len" "$SETTING_VALUE" "$SETTING_LAYER" "$wpath"
    WORKFLOW_WARNS+=("$warn_line")
  done <"$WORKFLOW_FILE"
fi
print_workflow_warns() {
  ((${#WORKFLOW_WARNS[@]} > 0)) || return 0
  printf '%s\n' "${WORKFLOW_WARNS[@]}"
}

printf 'Shared listing-budget estimate over %d listing-eligible skill(s) across %d root(s):\n' "$ENTRY_COUNT" "$FOUND_ROOTS"
((WORKFLOW_COUNT > 0)) && printf '  workflows: %d, also counted (description - whenToUse)\n' "$WORKFLOW_COUNT"
printf '  aggregate: %d chars\n' "$TOTAL"
BAND=0
((${#BUDGETS[@]} > 1)) && BAND=1
if ((BAND || FROM_SETTINGS)) && [[ -n "$FRACTION_SOURCE" ]]; then
  printf '  fraction:  %s (%s)\n' "$FRACTION" "$FRACTION_SOURCE"
fi
if ((FROM_SETTINGS)); then
  printf '  note:      managed policy and settings env blocks are not read; /doctor shows the resolved budget\n'
fi
BUDGET_CHARS="${BUDGETS[0]}"
OVER_ROWS=0
for i in "${!BUDGETS[@]}"; do
  verdict="OK"
  if ((TOTAL > BUDGETS[i])); then
    verdict="WARN, over by $((TOTAL - BUDGETS[i])) chars"
    OVER_ROWS=$((OVER_ROWS + 1))
  fi
  if ((BAND)); then
    printf '  budget:    %d chars (%s): %s\n' "${BUDGETS[i]}" "${SOURCES[i]}" "$verdict"
  else
    printf '  budget:    %d chars (%s)\n' "${BUDGETS[i]}" "${SOURCES[i]}"
  fi
done
BASIS="configured"
((BUDGET_IS_DEFAULT)) && BASIS="documented default"
BUDGET_NOUN="the budget"
((BAND)) && BUDGET_NOUN="the smallest budget"

if ((TOTAL > BUDGET_CHARS)); then
  OVERFLOW=$((TOTAL - BUDGET_CHARS))
  MULT="$(awk -v t="$TOTAL" -v b="$BUDGET_CHARS" 'BEGIN { printf "%.1f", t / b }' 2>/dev/null || echo '?')"
  printf 'WARN: aggregate exceeds %s by %d chars (~%sx over) — Claude Code drops the\n' "$BUDGET_NOUN" "$OVERFLOW" "$MULT"
  printf '      least-invoked skills'"'"' descriptions to name-only when this happens live.\n'
  printf '      Biggest contributors (entry chars, skill, root):\n'
  sort -t $'\t' -k1,1nr "$CONTRIB_FILE" | head -10 | while IFS=$'\t' read -r len name root; do
    printf '        %6d  %s  (%s)\n' "$len" "$name" "$root"
  done
  print_workflow_warns
  if ((BAND)); then
    printf '\nCHECK-LISTING-BUDGET: WARN — aggregate %d chars over %d of %d budgets at the %s fraction %s (smallest %d chars, over by %d).\n' \
      "$TOTAL" "$OVER_ROWS" "${#BUDGETS[@]}" "$BASIS" "$FRACTION" "$BUDGET_CHARS" "$OVERFLOW"
  else
    printf '\nCHECK-LISTING-BUDGET: WARN — aggregate %d/%d chars over budget by %s at the %s budget.\n' \
      "$TOTAL" "$BUDGET_CHARS" "$OVERFLOW" "$BASIS"
  fi
  printf 'This is an estimate against a configurable default, not a live measurement — run\n'
  printf '`/doctor` in a live session for the authoritative resolved cost and contributors.\n'
else
  print_workflow_warns
  if ((BAND)); then
    printf 'CHECK-LISTING-BUDGET: OK — aggregate %d chars within every budget (smallest %d chars).\n' "$TOTAL" "$BUDGET_CHARS"
  else
    printf 'CHECK-LISTING-BUDGET: OK — aggregate %d/%d chars within budget.\n' "$TOTAL" "$BUDGET_CHARS"
  fi
fi

exit 0
