#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
Reject direct origin/$BASE_REF or duplicate BASE_REF diff-base derivation in
.github/workflows/pr-require-checks.yml and its helper scripts.

Usage: check-pr-require-checks-diff-base.sh [--check] [--root <dir>]

Every diffing step in pr-require-checks.yml must consume
needs.select-tests.outputs.lane_base (published by melodic-software/ci-workflows/.github/actions/resolve-diff-base)
instead of deriving origin/$BASE_REF or origin/${{ github.base_ref }} directly.
Only the single step that uses melodic-software/ci-workflows/.github/actions/resolve-diff-base may bind BASE_REF.

Exit 0 clean, 1 any finding (path:line: reason on stderr), 2 usage or setup error.
EOF
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

while (($#)); do
  case "$1" in
    --check) shift ;;
    --root)
      (($# >= 2)) || {
        usage >&2
        exit 2
      }
      ROOT="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
if [[ ! -f "$WORKFLOW" ]]; then
  printf 'check-pr-require-checks-diff-base: missing %s\n' "$WORKFLOW" >&2
  exit 2
fi

findings=0

wf_files=("$WORKFLOW")
for child in "$ROOT"/.github/actions/pr-require-checks/*/action.yml; do
  [[ -f "$child" ]] && wf_files+=("$child")
done

for wf_path in "${wf_files[@]}"; do
  rel_wf="${wf_path#"$ROOT/"}"
  is_action=0
  [[ "$rel_wf" == .github/actions/* ]] && is_action=1
  wf_findings="$(awk -v rel="$rel_wf" -v is_action="$is_action" -f "$SCRIPT_DIR/lib/diff-base-scan.awk" "$wf_path")" || {
    echo "check-pr-require-checks-diff-base: scripts/lib/diff-base-scan.awk failed on $rel_wf; nothing was checked. Fix the error that awk printed above." >&2
    exit 2
  }

  if [[ -n "$wf_findings" ]]; then
    printf '%s\n' "$wf_findings" >&2
    findings=1
  fi
done

helper_files=()
add_helpers() {
  local dir="$ROOT/$1" name_glob="$2" f
  [[ -d "$dir" ]] || return 0
  while IFS= read -r f; do
    helper_files+=("${f#"$ROOT/"}")
  done < <(find "$dir" -maxdepth 1 -type f -name "$name_glob" ! -name '*.test.sh' | LC_ALL=C sort)
}
add_helpers scripts 'run-*-hygiene.sh'
add_helpers .github/scripts/pr-require-checks '*.sh'

for rel in "${helper_files[@]}"; do
  helper_findings="$(awk -v rel="$rel" '
    /^[[:space:]]*#/ { next }
    /origin\/\$(\{)?(BASE_REF|base_ref)([^A-Za-z0-9_]|$)/ {
      printf "%s:%d: direct origin/$BASE_REF derivation; consume DIFF_BASE from needs.select-tests.outputs.lane_base instead\n", rel, NR
    }
  ' "$ROOT/$rel")"
  if [[ -n "$helper_findings" ]]; then
    printf '%s\n' "$helper_findings" >&2
    findings=1
  fi
done

if ((findings)); then
  exit 1
fi

printf 'check-pr-require-checks-diff-base: clean (%d helper script(s) checked alongside pr-require-checks.yml).\n' "${#helper_files[@]}"
exit 0
