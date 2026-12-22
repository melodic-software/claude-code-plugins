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
  wf_findings="$(awk -v rel="$rel_wf" -v is_action="$is_action" '
    function flush_step(    i) {
      if (!in_step) return
      for (i = 1; i <= n_base_ref; i++) {
        if (!step_is_resolver) {
          printf "%s:%d: BASE_REF env binding outside resolve-diff-base action; use needs.select-tests.outputs.lane_base\n", rel, base_ref_lines[i]
        }
      }
      n_base_ref = 0
      step_is_resolver = 0
      step_indent = -1
    }
    function leading_spaces(s,    t) {
      t = s
      sub(/[^ ].*$/, "", t)
      return length(t)
    }
    {
      line = $0
      if (line ~ /^[[:space:]]*#/) next
      if (!is_action && line ~ /^ {6}- /) {
        flush_step()
        in_step = 1
        step_indent = 6
      } else if (is_action && line ~ /^ {2,4}- /) {
        flush_step()
        in_step = 1
        step_indent = leading_spaces(line)
      } else if ((!is_action && line ~ /^ {2}[A-Za-z0-9_-]+:[[:space:]]*$/) || (is_action && line ~ /^(| {2})[A-Za-z0-9_-]+:[[:space:]]*$/)) {
        flush_step()
        in_step = 0
      }
      if (in_step && line ~ /uses:[[:space:]]*melodic-software\/ci-workflows\/\.github\/actions\/resolve-diff-base@/) {
        step_is_resolver = 1
      }
      if (line ~ /origin\/\$(\{)?BASE_REF([^A-Za-z0-9_]|$)/ || line ~ /origin\/\$\{\{[[:space:]]*github\.base_ref([^A-Za-z0-9_]|$)/) {
        printf "%s:%d: direct origin/$BASE_REF or origin/${{ github.base_ref }} use; read needs.select-tests.outputs.lane_base instead\n", rel, NR
      }
      if (in_step && step_indent >= 0 && line ~ /^ +BASE_REF:[[:space:]]/ && leading_spaces(line) == step_indent + 4) {
        n_base_ref++
        base_ref_lines[n_base_ref] = NR
      }
    }
    END { flush_step() }
  ' "$wf_path")"

  if [[ -n "$wf_findings" ]]; then
    printf '%s\n' "$wf_findings" >&2
    findings=1
  fi
done

helper_files=()
if [[ -d "$ROOT/scripts" ]]; then
  while IFS= read -r f; do
    [[ "$f" == *.test.sh ]] && continue
    helper_files+=("${f#"$ROOT/"}")
  done < <(find "$ROOT/scripts" -maxdepth 1 -type f -name 'run-*-hygiene.sh' | LC_ALL=C sort)
fi
if [[ -d "$ROOT/.github/scripts/pr-require-checks" ]]; then
  while IFS= read -r f; do
    [[ "$f" == *.test.sh ]] && continue
    helper_files+=("${f#"$ROOT/"}")
  done < <(find "$ROOT/.github/scripts/pr-require-checks" -maxdepth 1 -type f -name '*.sh' | LC_ALL=C sort)
fi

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
