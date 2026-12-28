#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
me=check-changed-links-online
parser=${BASH_SOURCE[0]%/*}/../lib/parse-concern-value.sh
auto_conventions=${BASH_SOURCE[0]%/*}/../lib/automation-conventions.sh

list=0
if [[ ${1:-} == --list ]]; then
  list=1
  shift
fi
if [[ $# -ne 1 || -z $1 ]]; then
  echo "usage: $0 [--list] <base-ref>" >&2
  exit 2
fi
base=$1
prepare="${BASH_SOURCE[0]%/*}/prepare-shared-files.sh"
if [[ -f "$prepare" ]]; then sh "$prepare" || exit 2; fi
lychee=${LYCHEE:-lychee}
if ! command -v "$lychee" >/dev/null 2>&1; then
  echo "$me: lychee not found ($lychee)" >&2
  exit 2
fi
temporary=()
trap 'rm -f "${temporary[@]}"' EXIT

configs=()
resolve_configs() {
  if [[ -n ${LYCHEE_CONFIG:-} ]]; then
    configs=(--config "$LYCHEE_CONFIG")
    return
  fi
  local standards repository
  if [[ -n ${STANDARDS_DIR:-} ]]; then
    standards=$STANDARDS_DIR/lychee.toml
    [[ -f $standards ]] || {
      echo "$me: the standards checkout $STANDARDS_DIR has no lychee.toml" >&2
      exit 2
    }
  else
    repository=""
    if [[ -f automation.json && -f $auto_conventions ]]; then
      # shellcheck source=../lib/automation-conventions.sh
      repository=$(AUTOMATION_CONVENTIONS_DIR="${auto_conventions%/*}" bash -c '. "$1" && automation_conventions_get "$2" "$3"' _ "$auto_conventions" automation.json conventions.standardsRepository 2>/dev/null) || repository=""
    fi
    if [[ -z $repository ]]; then
      local sc_cfg=config/source-control.yaml
      [[ -f $sc_cfg ]] || sc_cfg=docs/conventions/source-control.yaml
      repository=$(bash "$parser" "$sc_cfg" standards_repository)
    fi
    [[ $repository =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] ||
      {
        echo "$me: no standards checkout (STANDARDS_DIR), no conventions.standardsRepository in automation.json, and no standards_repository in config/source-control.yaml or docs/conventions/source-control.yaml" >&2
        exit 2
      }
    standards=$(mktemp --suffix=.toml)
    temporary+=("$standards")
    gh api -H 'Accept: application/vnd.github.raw' "repos/$repository/contents/lychee.toml" >"$standards" ||
      {
        echo "$me: $repository lychee.toml could not be read" >&2
        exit 2
      }
  fi
  configs=(--config "$standards")
  if [[ -f lychee.toml ]]; then configs+=(--config lychee.toml); fi
}

paths=(-- '*.md'
  ':(exclude)plugins/attribution/skills/audit/evals/fixtures/golden/**'
  ':(exclude)scripts/fixtures/hooks-lifecycle-table.md')
if ! files_out=$(git diff --name-only --diff-filter=AMRC "$base...HEAD" "${paths[@]}") ||
  ! added=$(git diff -U0 --no-color --no-ext-diff --dst-prefix=b/ "$base...HEAD" "${paths[@]}"); then
  echo "$me: could not read the diff against $base" >&2
  exit 2
fi
added=$(grep -vE '^\+\+\+ (b/|/dev/null)' <<<"$added" | sed -n 's/^+//p' || true)
mapfile -t files < <(printf '%s' "$files_out")

urls=()
if ((${#files[@]})); then
  resolve_configs
  if ! dump=$("$lychee" --dump --no-progress "${configs[@]}" "${files[@]}" 2>/dev/null); then
    echo "$me: lychee could not extract the links of the changed files" >&2
    exit 2
  fi
  while IFS= read -r url; do
    if [[ $url =~ ^https?:// && $added == *"${url%/}"* ]]; then urls+=("$url"); fi
  done < <(LC_ALL=C sort -u <<<"$dump")
fi

self=${SELF_REPO:-${GITHUB_REPOSITORY:-}}
if [[ -n $self ]] && ((${#urls[@]})); then
  kept=()
  for url in "${urls[@]}"; do
    path=
    for prefix in \
      "https://github.com/$self/blob/${base#origin/}/" \
      "https://github.com/$self/tree/${base#origin/}/" \
      "https://raw.githubusercontent.com/$self/${base#origin/}/"; do
      [[ $url == "$prefix"* ]] && path=${url#"$prefix"} && path=${path%%[#?]*}
    done
    if [[ -n $path ]] && git cat-file -e "HEAD:${path%/}" 2>/dev/null; then continue; fi
    kept+=("$url")
  done
  urls=("${kept[@]}")
fi

if ((list)); then
  ((${#urls[@]} == 0)) || printf '%s\n' "${urls[@]}"
  exit 0
fi
if ((${#urls[@]} == 0)); then
  echo "$me: no external links added or changed in markdown"
  exit 0
fi

input=$(mktemp --suffix=.md)
temporary+=("$input")
printf '<%s>\n' "${urls[@]}" >"$input"
rc=0
report=$("$lychee" --no-progress "${configs[@]}" "$input" 2>&1) || rc=$?
case $rc in
  0) echo "$me: ${#urls[@]} added or changed external link(s) resolve" ;;
  2)
    printf '%s\n' "$report" >&2
    broken=0
    declare -A seen=()
    while IFS='|' read -r head reason; do
      url=${head#*\] }
      url=${url%%' (at '*}
      url=${url%"${url##*[![:space:]]}"}
      [[ -n ${seen[$url]:-} ]] && continue
      seen[$url]=1
      at=$(grep -HnF -- "$url" "${files[@]}" 2>/dev/null | head -n 1) || true
      file=${at%%:*} line=${at#*:} line=${line%%:*}
      reason=${reason#"${reason%%[![:space:]]*}"}
      if [[ -n $at ]]; then
        echo "::error file=$file,line=$line::broken link $url: $reason" >&2
      else
        echo "::error::broken link $url: $reason" >&2
      fi
      broken=$((broken + 1))
    done < <(grep -E '^\[([0-9]{3}|ERROR|TIMEOUT)\] ' <<<"$report")
    if ((broken == 0)); then
      echo "$me: lychee reported broken links in a form this script does not parse; see its report above" >&2
    else
      echo "$me: $broken of ${#urls[@]} added or changed external link(s) broken" >&2
    fi
    exit 1
    ;;
  *)
    printf '%s\n' "$report" >&2
    echo "$me: lychee failed (exit $rc)" >&2
    exit 2
    ;;
esac
