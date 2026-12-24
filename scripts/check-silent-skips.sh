#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# shellcheck source=lib/read-list.sh
. scripts/lib/read-list.sh

EXEMPTIONS=scripts/silent-skip-exemptions.txt
errors=0

if [[ ! -f "$EXEMPTIONS" || ! -r "$EXEMPTIONS" ]]; then
  echo "check-silent-skips: exemption list not readable: ${EXEMPTIONS}" >&2
  exit 2
fi
entries=()
read_list::into entries "$EXEMPTIONS" --comments leading
declare -A exempt_by_site=()
declare -A exempt_hits=()
for entry in ${entries[@]+"${entries[@]}"}; do
  path="${entry%%[[:space:]]*}"
  rest="${entry#"$path"}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  if [[ "$rest" == '"'*'"'* ]]; then
    key="${rest#\"}"
    key="${key%%\"*}"
    reason="${rest#\""$key"\"}"
  else
    key="${rest%%[[:space:]]*}"
    reason="${rest#"$key"}"
  fi
  reason="${reason#"${reason%%[![:space:]]*}"}"
  if [[ -z "$key" || -z "$reason" ]]; then
    echo "MALFORMED EXEMPTION: ${EXEMPTIONS}: '${entry}' has no reason; write '<path> <guard>  <reason>'" >&2
    errors=$((errors + 1))
    continue
  fi
  exempt_by_site["$path"$'\t'"$key"]="$entry"
done

scan_failed() {
  echo "check-silent-skips: the scan with scripts/lib/$1 failed; nothing was checked. Fix the error that awk printed above." >&2
  exit 2
}

scan_hook() {
  awk -f scripts/lib/silent-skip-sites.awk -f scripts/lib/silent-hook-skips.awk "$@" || scan_failed silent-hook-skips.awk
}

scan_test_skip_pass() {
  awk -v exemptions="$EXEMPTIONS" -f scripts/lib/silent-skip-sites.awk -f scripts/lib/skip-scored-as-pass.awk "$@" || scan_failed skip-scored-as-pass.awk
}

report_hits() {
  local file line key msg entry
  [[ -n "$1" ]] || return 0
  while IFS=$'\t' read -r file line key msg; do
    entry="${exempt_by_site["$file"$'\t'"$key"]:-}"
    if [[ -n "$entry" && -z "${exempt_hits["$entry"]:-}" ]]; then
      exempt_hits["$entry"]=1
      read_list::mark_used "$entry"
      continue
    fi
    [[ -n "$entry" ]] && msg="${msg} (its ${EXEMPTIONS} entry already covers an earlier guard on ${key} in this file)"
    echo "SILENT SKIP: ${file}:${line}: ${msg}" >&2
    errors=$((errors + 1))
  done <<<"$1"
}

hooks=()
for hook in plugins/*/hooks/*.sh; do
  case "${hook##*/}" in
    hook-utils.sh | hook-json.sh | hook-path.sh | hook-git.sh | hook-shell-words.sh | hook-bash-parse.sh | hook-stdin.sh | hook-file-path.sh | hook-output.sh | hook-telemetry.sh | hook-git-parse.sh | hook-lifecycle.sh | *.test.sh) continue ;;
    *) ;;
  esac
  [[ -f "$hook" ]] || continue
  hooks+=("$hook")
done
if ((${#hooks[@]} > 0)); then
  hits="$(scan_hook "${hooks[@]}")"
  report_hits "$hits"
fi

test_files=()
for test_file in scripts/*.test.sh; do
  [[ -f "$test_file" && "$test_file" != scripts/check-silent-skips.test.sh ]] || continue
  test_files+=("$test_file")
done
if ((${#test_files[@]} > 0)); then
  hits="$(scan_test_skip_pass "${test_files[@]}")"
  report_hits "$hits"
fi

stale=()
read_list::stale_to stale entries
for entry in ${stale[@]+"${stale[@]}"}; do
  read_list::stale_line "$EXEMPTIONS" "$entry" "matches no quiet skip this gate flags; delete the entry"
  errors=$((errors + 1))
done

if ((errors > 0)); then
  {
    echo
    echo "A missing-CLI skip must be visible (hook::emit_skip_notice /"
    echo "hook::emit_system_message / hook::notice_once / hook::require jq)"
    echo "or carry a documented quiet classification: an entry in"
    echo "${EXEMPTIONS} naming the file, the guard and the reason."
    echo "A bare stderr write is not sufficient — stderr on exit 0 is never"
    echo "shown to the user or the agent (lib/references/hook-observability.md)."
    echo
    echo "A scripts/*.test.sh that cannot run an assertion must fail closed"
    echo "(or be listed in ${EXEMPTIONS}), never score the skip as PASS"
    echo "via ok \"skip ...\"."
  } >&2
  exit 1
fi
echo "No silent prerequisite skips found in hook entry scripts or scripts/*.test.sh."
