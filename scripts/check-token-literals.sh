#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment or usage; findings on stderr.
set -uo pipefail

usage() {
  cat <<'EOF'
Usage: scripts/check-token-literals.sh [--base <ref>] [--help]

Fails a page source under plugins/ that defines a palette role or a type stack
with its own value instead of taking it from the token layer, lib/html-tokens.css
(ADR 0133). The roles are the properties the token layer's pinned-dark
block sets with var(); the stacks are its light-block properties ending in a CSS
generic font family. A definition passes only as var(--name) of a property the
token layer defines, in a declaration (wrapped or not, in CSS, an inline style
or a JS string or object) or in a style.setProperty call.

Page sources: tracked and untracked .html .htm .css .js .mjs .cjs .jsx .ts .tsx
.svg files under plugins/, skipping evals, tests, fixtures, probes, the
token-layer copies registered in scripts/plugin-bundles.txt (copies of
lib/html-tokens.css and lib/html-chrome.html), and any leading verbatim copy of
lib/html-tokens.css at the start of an HTML <style> element.

Pages not yet migrated are listed in scripts/token-literals-allowlist.txt as
'<path> <count>', the count being the page's literal definitions today. A page
over its count fails, naming every definition; a page under it fails as stale
until the count is lowered, so the list only shrinks. With --base <ref>, an
entry that is new or higher than in <ref>'s allowlist fails as growth.
EOF
}

base=""
while (($# > 0)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --base)
      if (($# < 2)) || [[ -z "$2" ]]; then
        echo "check-token-literals: --base needs a ref" >&2
        exit 2
      fi
      base="$2"
      shift 2
      ;;
    *)
      echo "check-token-literals: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "${SCRIPT_DIR}/lib/gate-entry.sh" || exit 2
REPO_ROOT="$(cd "${CHECK_DATA_ROOT:-${SCRIPT_DIR}/..}" && pwd)" || exit 2

if ! command -v node >/dev/null 2>&1; then
  echo "check-token-literals: node not found on PATH" >&2
  exit 2
fi
if ! git -C "${REPO_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "check-token-literals: ${REPO_ROOT} is not a git work tree; the scan lists files with git" >&2
  exit 2
fi
if ! files="$(git -C "${REPO_ROOT}" ls-files -z --cached --others --exclude-standard -- plugins | tr '\0' '\n')"; then
  echo "check-token-literals: git ls-files failed under ${REPO_ROOT}" >&2
  exit 2
fi

base_list=""
has_base=0
if [[ -n "${base}" ]]; then
  cd "${REPO_ROOT}" || exit 2
  gate_entry::require_base "${base}" "check-token-literals: --base ${base} names no commit"
  if git -C "${REPO_ROOT}" cat-file -e "${base}:scripts/token-literals-allowlist.txt" 2>/dev/null; then
    base_list="$(git -C "${REPO_ROOT}" show "${base}:scripts/token-literals-allowlist.txt")" || {
      echo "check-token-literals: git show of the allowlist at ${base} failed" >&2
      exit 2
    }
    has_base=1
  else
    has_base=2
  fi
fi

node "${SCRIPT_DIR}/lib/token-literals-scan.mjs" "${REPO_ROOT}" "${has_base}" 3<<<"${files}" 4<<<"${base_list}"
