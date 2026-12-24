#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

REGISTRY=docs/conformance-dimensions.md
CI_FILE=.github/workflows/pr-require-checks.yml
if [[ ! -f "$REGISTRY" ]]; then
  printf 'check-conformance-registry: %s not found, nothing inspected\n' "$REGISTRY" >&2
  exit 2
fi

findings=()
finding() { findings+=("$REGISTRY: $1: $2"); }
trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "${s%"${s##*[![:space:]]}"}"
}

declare -A seen=()
rows=0
while IFS= read -r line; do
  [[ "$line" == '| dim-'* ]] || continue
  rows=$((rows + 1))
  IFS='|' read -r _ id _ owner lane checks ci scope _ <<<"$line"
  id="$(trim "$id")" owner="$(trim "$owner")" lane="$(trim "$lane")"
  checks="$(trim "$checks")" ci="$(trim "$ci")" scope="$(trim "$scope")"

  [[ -n "${seen[$id]:-}" ]] && finding "$id" "duplicate id"
  seen[$id]=1
  [[ -z "$lane" ]] && finding "$id" "empty lane"
  [[ -z "$checks" ]] && finding "$id" "empty checks"

  if [[ "$owner" == *'#'* ]]; then
    owner_file="${owner%%#*}" owner_head="${owner#*#}"
    if [[ ! -f "$owner_file" ]]; then
      finding "$id" "owner file $owner_file not found"
    elif ! grep -qFx -e "## $owner_head" -e "### $owner_head" "$owner_file"; then
      finding "$id" "owner heading '$owner_head' not in $owner_file"
    fi
  else
    finding "$id" "owner '$owner' is not path#Heading"
  fi

  while IFS= read -r path; do
    [[ -e "$path" ]] || finding "$id" "path $path not found"
  done < <(grep -oE '(scripts|plugins|docs|\.github)/[A-Za-z0-9_./-]*\.[a-z]+' <<<"$lane $checks" || true)

  while IFS= read -r ref; do
    ref="${ref//\`/}"
    if [[ "$ref" =~ ^/([a-z0-9-]+):([a-z0-9-]+)$ ]]; then
      [[ -f "plugins/${BASH_REMATCH[1]}/skills/${BASH_REMATCH[2]}/SKILL.md" ]] ||
        finding "$id" "skill $ref not found"
    elif [[ "$ref" =~ ^/([a-z0-9-]+)$ ]]; then
      [[ -f "scripts/skills/${BASH_REMATCH[1]}/SKILL.md" ]] ||
        finding "$id" "skill $ref not found"
    fi
  done < <(grep -oE "\`[^\`]+\`" <<<"$checks" || true)

  case "$ci" in
    yes)
      ci_files=("$CI_FILE")
      for child in .github/actions/pr-require-checks/*/action.yml; do
        [[ -f "$child" ]] && ci_files+=("$child")
      done
      while IFS= read -r path; do
        grep -qF -- "$path" "${ci_files[@]}" 2>/dev/null || finding "$id" "ci is yes but $CI_FILE does not run $path"
      done < <(grep -oE 'scripts/[A-Za-z0-9_./-]*\.[a-z]+' <<<"$checks" || true)
      ;;
    indirect | no) ;;
    *) finding "$id" "ci '$ci' is not yes, indirect or no" ;;
  esac

  case "$scope" in
    plugin | fleet) ;;
    *) finding "$id" "scope '$scope' is not plugin or fleet" ;;
  esac
done <"$REGISTRY"

((rows > 0)) || finding "registry" "no rows"

if ((${#findings[@]} > 0)); then
  printf '%s\n' "${findings[@]}" >&2
  exit 1
fi
printf 'check-conformance-registry: %d rows, every owner, path and skill resolves\n' "$rows"
