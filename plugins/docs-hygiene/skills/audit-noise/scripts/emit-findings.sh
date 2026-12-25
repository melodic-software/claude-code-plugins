#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"

FROM=""
OUT=""
BRANCH=""
CARVEOUT=""

usage() {
  cat <<'EOF'
emit-findings.sh — compose a review-findings file from detect.sh output.

Usage:
  emit-findings.sh --from <detect-output> --out <path> [--branch <b>]
                   [--declined-carveout <n>]

--from is detect.sh output (File:/Finding tier:/Finding shape:/Finding line:/
Finding excerpt: blocks). --out is the CONVENTION-RESOLVED destination; if it
exists, a -2/-3 suffix is appended (non-overwrite naming). --branch defaults to
the current git branch. --declined-carveout records how many negation
candidates the judgment lane dropped on a sanctioned dismissal ground before
this script ran, so that exclusion is counted in ## Surfaces instead of going
unrecorded.

Only `negation` rows are emitted (the one shape carrying a severity-crosswalk
row); all other shapes are counted as declined and left to the human report.

Exit: 0 written (also with zero emittable findings); 2 usage error; 3 --from holds no detect.sh blocks.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from)
      require_opt_value "emit-findings.sh" "$@"
      FROM="$2"
      shift 2
      ;;
    --out)
      require_opt_value "emit-findings.sh" "$@"
      OUT="$2"
      shift 2
      ;;
    --branch)
      require_opt_value "emit-findings.sh" "$@"
      BRANCH="$2"
      shift 2
      ;;
    --declined-carveout)
      require_opt_value "emit-findings.sh" "$@"
      CARVEOUT="$2"
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "emit-findings.sh: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

[[ -n "$FROM" && -n "$OUT" ]] || {
  usage >&2
  exit 2
}
[[ -f "$FROM" ]] || {
  echo "emit-findings.sh: --from file not found: $FROM" >&2
  exit 2
}

if [[ -z "$BRANCH" ]]; then
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || {
    echo "emit-findings.sh: no --branch and no current git branch" >&2
    exit 2
  }
fi

if [[ -n "$CARVEOUT" && ! "$CARVEOUT" =~ ^[0-9]+$ ]]; then
  echo "emit-findings.sh: --declined-carveout takes a non-negative integer" >&2
  exit 2
fi

if ! LC_ALL=C grep -qE '^File: .' "$FROM"; then
  echo "emit-findings.sh: $FROM has no detect.sh blocks; not scanner output" >&2
  exit 3
fi

if [[ -e "$OUT" ]]; then
  n=2
  while [[ -e "${OUT%.md}-$n.md" ]]; do n=$((n + 1)); done
  OUT="${OUT%.md}-$n.md"
fi
mkdir -p "$(dirname "$OUT")"

DATE_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
REPO_ROOT_ALT=""
REPO_ROOT_PWD=""
if [[ -n "$REPO_ROOT" ]]; then
  REPO_ROOT_ALT="$(cd "$REPO_ROOT" 2>/dev/null && pwd)" || REPO_ROOT_ALT=""
  git_prefix="$(git rev-parse --show-prefix 2>/dev/null || true)"
  git_prefix="${git_prefix%/}"
  cwd_now="$(pwd)"
  if [[ -z "$git_prefix" ]]; then
    REPO_ROOT_PWD="$cwd_now"
  elif [[ "$cwd_now" == */"$git_prefix" ]]; then
    REPO_ROOT_PWD="${cwd_now%/"$git_prefix"}"
  fi
fi

LC_ALL=C awk \
  -v branch="$BRANCH" -v date_utc="$DATE_UTC" -v repo_root="$REPO_ROOT" \
  -v repo_root_alt="$REPO_ROOT_ALT" -v repo_root_pwd="$REPO_ROOT_PWD" -v carveout="$CARVEOUT" \
  -f "${SCRIPT_DIR%/*/*/*}/lib/review-findings-emit.awk" -f "$SCRIPT_DIR/emit-findings.awk" -- "$FROM" >"$OUT"

echo "emit-findings.sh: wrote $OUT"
