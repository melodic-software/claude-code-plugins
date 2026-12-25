#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2
# shellcheck source=lib/changed-files.sh
. "$SCRIPT_DIR/lib/changed-files.sh" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/token-scan.sh
. "$SCRIPT_DIR/lib/token-scan.sh" || exit 2
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2

TOKENS_SRC="${SKILL_PORTABILITY_TOKENS:-scripts/skill-portability-tokens.txt}"
# shellcheck disable=SC2034 # false-positive: TOKENS_ACTIVE is set by load_active and read by its EXIT trap
TOKENS_ACTIVE='' TOKENS=''
token_scan::load_active "$TOKENS_SRC" TOKENS_ACTIVE TOKENS || exit 2
TOKENS_OPERAND="$(token_scan::awk_operand "$TOKENS_SRC")"

usage() {
  printf 'usage: check-skill-portability.sh <base-ref> | --all | --paths FILE...\n' >&2
  exit 2
}

is_scannable() {
  local f="$1"
  case "$f" in
    */vendor/* | */evals/*) return 1 ;;
    *.test.sh) return 1 ;;
    *.md | *.sh) return 0 ;;
    *) return 1 ;;
  esac
}

files=()
if ! gate_entry::classify "$@"; then
  usage
fi

case "$GE_MODE" in
  all)
    while IFS= read -r f; do
      is_scannable "$f" && files+=("$f")
    done < <(
      find plugins -type f \( \
        -path 'plugins/*/skills/*' -o \
        -path 'plugins/*/agents/*' -o \
        -path 'plugins/*/reference/*' -o \
        -path 'plugins/*/context/*' \
        \) \( -name '*.md' -o -name '*.sh' \) | sort
    )
    ;;
  paths)
    files=("${GE_PATHS[@]}")
    ;;
  base)
    changed=()
    gate_entry::collect_changed changed "$GE_REF" -- 'plugins/'
    for f in ${changed[@]+"${changed[@]}"}; do
      case "$f" in
        plugins/*/skills/* | plugins/*/agents/* | plugins/*/reference/* | plugins/*/context/*) ;;
        *) continue ;;
      esac
      is_scannable "$f" || continue
      [[ -f "$f" ]] || continue
      files+=("$f")
    done
    ;;
  *)
    printf 'Error: unrecognized gate mode: %s\n' "$GE_MODE" >&2
    gate_entry::finish 2
    ;;
esac

if ((${#files[@]} == 0)); then
  echo "No skill files in scope — nothing to gate."
  gate_entry::finish 0
fi

scan_file() {
  local file="$1"
  local scope_lines ecosystem_scoped=0
  scope_lines="$(grep -E '^[[:space:]]*(#|((>|[-*+]|[0-9]+[.)])[[:space:]]+)*<!--)[[:space:]]*portability-scope:' -- "$file" || true)"
  if [[ -n "$scope_lines" ]]; then
    if grep -qvE 'portability-scope:[[:space:]]*ecosystem([[:space:]=:-]|$)' <<<"$scope_lines"; then
      return 0
    fi
    ecosystem_scoped=1
  fi
  local awk_file is_shell=0
  [[ "$file" == *.sh ]] && is_shell=1
  # awk reads an operand shaped name=value as an assignment, not a file:
  # https://pubs.opengroup.org/onlinepubs/9799919799/utilities/awk.html
  awk_file="$(token_scan::awk_operand "$file")"
  awk -v is_shell="$is_shell" -v ecosystem_scoped="$ecosystem_scoped" -f "$SCRIPT_DIR/lib/skill-portability-scan.awk" "$TOKENS_OPERAND" "$awk_file"
}

violations=0
for file in "${files[@]}"; do
  if [[ ! -f "$file" ]]; then
    printf 'Error: no such file: %s\n' "$file" >&2
    exit 2
  fi
done

candidates=()
batch_size=250
for ((idx = 0; idx < ${#files[@]}; idx += batch_size)); do
  batch=("${files[@]:idx:batch_size}")
  matched="$(grep -l -E -f "$TOKENS" -- "${batch[@]}" 2>/dev/null)"
  rc=$?
  if ((rc >= 2)); then
    printf 'Error: gate prefilter failed (exit %d) — failing closed\n' "$rc" >&2
    exit 2
  fi
  if [[ -n "$matched" ]]; then
    while IFS= read -r m; do
      [[ -n "$m" ]] && candidates+=("$m")
    done <<<"$matched"
  fi
done

for file in ${candidates[@]+"${candidates[@]}"}; do
  out="$(scan_file "$file")" || {
    printf 'Error: gate scanner failed on %s — failing closed\n' "$file" >&2
    exit 2
  }
  if [[ -n "$out" ]]; then
    while IFS= read -r v; do
      echo "COUPLING: ${file}:${v}" >&2
      violations=$((violations + 1))
    done <<<"$out"
  fi
done

if ((violations > 0)); then
  {
    echo
    echo "A skill, agent, or plugin reference/context file declared ecosystem/forge/tracker-agnostic"
    echo "must not hardcode a stack/forge/branch/tracker default. Resolve ecosystem choices through"
    echo "the ecosystem-resolution contract (lib/references/ecosystem-resolution-overview.md), or —"
    echo "when the use is legitimate — co-locate the branch-resolution command on the line"
    echo "(detection-first), add a 'portability-ok: <rule id and reason>' comment at the site, or"
    echo "declare an inherent narrower scope with 'portability-scope: <reason>' in the file."
  } >&2
  gate_entry::finish 1
fi
echo "No unexcused coupling tokens in ${#files[@]} file(s)."
gate_entry::finish 0
