#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_SRC="${BASH_SOURCE[0]}"
[[ "$SCRIPT_SRC" == */* ]] || SCRIPT_SRC="./$SCRIPT_SRC"
SCRIPT_DIR="$(cd "${SCRIPT_SRC%/*}" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2
if [[ -f "scripts/prepare-shared-files.sh" ]]; then sh "scripts/prepare-shared-files.sh" || exit 2; fi

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

if ! command -v git >/dev/null 2>&1; then
  printf 'check-convention-yaml: git is required to list the tracked YAML files\n' >&2
  exit 2
fi
parser=lib/yaml-subset.awk
if ! command -v awk >/dev/null 2>&1 || [[ ! -f "$parser" ]]; then
  printf 'check-convention-yaml: awk and %s are required to parse the YAML as the runtime does\n' "$parser" >&2
  exit 2
fi
validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
if ! command -v "$validator" >/dev/null 2>&1; then
  printf 'check-convention-yaml: validator not found: %s (install check-jsonschema or set CHECK_JSONSCHEMA_BIN)\n' "$validator" >&2
  exit 2
fi

resolver=lib/resolve-convention-home.sh
if [[ ! -f "$resolver" ]]; then
  printf 'check-convention-yaml: %s is required to find the convention home\n' "$resolver" >&2
  exit 2
fi
# shellcheck source=lib/changed-files.sh
. "$SCRIPT_DIR/lib/changed-files.sh" || exit 2
base_branch="origin/${GITHUB_BASE_REF:-}"
if [[ -z "${GITHUB_BASE_REF:-}" ]]; then
  base_branch="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || base_branch=origin/main
fi
merge_base=""
# shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
if changed_files::verify_base "$base_branch"; then
  merge_base="$(git merge-base HEAD "$base_branch" 2>/dev/null)" || merge_base=""
fi
if [[ -z "$merge_base" && ("${GITHUB_ACTIONS:-}" == true || -n "${GITHUB_BASE_REF:-}") ]]; then
  printf 'check-convention-yaml: no merge base with %s to read the convention-home pointer at\n' "$base_branch" >&2
  exit 2
fi

on_unbound=default
[[ -f .claude-plugin/marketplace.json && -f AGENTS.md ]] && on_unbound=fail

resolve_home() {
  local label="$1" unbound="$2" out rc=0
  shift 2
  out="$(bash "$resolver" --root . "$@" 2>/dev/null)" || rc=$?
  case "$rc" in
    0) printf '%s\n' "$out" ;;
    1 | 4 | 5)
      if [[ "$unbound" == fail ]]; then
        printf 'check-convention-yaml: %s: unbound convention home (%s exit %s); bind docs/conventions in the convention-home region of AGENTS.md\n' "$label" "$resolver" "$rc" >&2
        return 3
      fi
      printf 'docs/conventions\n'
      ;;
    3)
      bash "$resolver" --root . "$@" 2>&1 >/dev/null | sed "s/^/check-convention-yaml: $label: /" >&2 || true
      return 3
      ;;
    *)
      printf 'check-convention-yaml: %s: %s failed with exit %s\n' "$label" "$resolver" "$rc" >&2
      return 2
      ;;
  esac
}

rc=0
# shellcheck disable=SC2310  # false-positive: resolve_home returns its codes itself; set -e has nothing to catch
head_home="$(resolve_home 'working tree' "$on_unbound")" || rc=$?
((rc == 3)) && exit 1
((rc == 0)) || exit 2
homes=("$head_home")
if [[ -n "$merge_base" ]]; then
  rc=0
  # shellcheck disable=SC2310  # false-positive: resolve_home returns its codes itself; set -e has nothing to catch
  base_home="$(resolve_home "merge base $merge_base" default --ref "$merge_base")" || rc=$?
  ((rc == 0 || rc == 3)) || exit 2
  [[ $rc -eq 0 && "$base_home" != "$head_home" ]] && homes+=("$base_home")
fi
if [[ -d config && " ${homes[*]} " != *" config "* ]] &&
  [[ -n "$(git ls-files -- ':(glob)config/*.yaml')" ]]; then
  homes+=(config)
fi

files=()
for home in "${homes[@]}"; do
  while IFS= read -r -d '' path; do
    files+=("$path")
  done < <(git ls-files -z -- ":(glob)$home/*.yaml")
done
for fixed in config/pr-pipeline.yaml docs/conventions/pr-pipeline.yaml; do
  if [[ " ${homes[*]} " != *" ${fixed%/*} "* ]]; then
    while IFS= read -r -d '' path; do
      files+=("$path")
    done < <(git ls-files -z -- ":(literal)$fixed")
  fi
done

findings=0
for path in ${files+"${files[@]}"}; do
  if [[ "${path##*/}" == pr-pipeline.yaml ]] &&
    separator="$(LC_ALL=C awk '/[\001-\011\013\014\016-\037\177]|\015./ || /\302[\200-\237]|\342\200[\250\251]/ { print NR; exit }' "$path")" &&
    [[ -n "$separator" ]]; then
    printf '%s: line %s carries a control or line-separator character the unattended merge policy refuses\n' "$path" "$separator" >&2
    findings=$((findings + 1))
    continue
  fi
  if ! parsed="$(LC_ALL=C awk -f "$parser" <"$path" 2>&1)"; then
    printf '%s: the runtime YAML parser (%s) rejects it\n%s\n' "$path" "$parser" "$parsed" >&2
    findings=$((findings + 1))
    continue
  fi
  stem="${path##*/}"
  stem="${stem%.yaml}"
  stem="${stem%.org}"
  plugin_schema="plugins/$stem/schemas/$stem.schema.json"
  convention_schema="${path%/*}/$stem/$stem.schema.json"
  root_schema="schemas/$stem/$stem.schema.json"
  schema=""
  for candidate in "$plugin_schema" "$convention_schema" "$root_schema" plugins/*/schemas/"$stem.schema.json"; do
    if [[ -f "$candidate" ]]; then
      schema="$candidate"
      break
    fi
  done
  if [[ -z "$schema" ]]; then
    printf '%s: no schema at %s, %s, %s or plugins/*/schemas/%s.schema.json\n' "$path" "$plugin_schema" "$convention_schema" "$root_schema" "$stem" >&2
    findings=$((findings + 1))
    continue
  fi
  if ! report="$("$validator" --schemafile "$schema" -- "$path" 2>&1)"; then
    printf '%s: does not validate against %s\n%s\n' "$path" "$schema" "$report" >&2
    findings=$((findings + 1))
  fi
done

if ((findings > 0)); then
  printf 'check-convention-yaml: %d finding(s) across %d file(s) checked\n' "$findings" "${#files[@]}" >&2
  exit 1
fi
homes_text="${homes[*]}"
printf 'check-convention-yaml: %d %s YAML file(s) parse and validate against their schemas\n' "${#files[@]}" "${homes_text// / and }"
