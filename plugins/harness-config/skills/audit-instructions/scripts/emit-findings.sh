#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FROM=""
FROM_LANE=""
OUT=""
BRANCH=""
CARVEOUT=""
RESIDENCY=""

usage() {
  cat <<'EOF'
emit-findings.sh — compose a review-findings file from instruction-scan.sh
output and model-lane findings.

Usage:
  emit-findings.sh [--from <scan-output>] [--from-lane <lane-rows>] --out <path>
                   [--branch <b>] [--declined-carveout <n>]
                   [--declined-residency <n>]

At least one of --from and --from-lane is required. --from is
instruction-scan.sh output (`file:line:check-id` rows); run it with
--body-only. --from-lane is the lane findings for I30, I31, I32, and I33 that
survived Phase C, one `file:line:check-id` row each, the line being the
flagged sentence's first line. I31 and I33 rows must sit in a skill directory or
a context/, reference/, or references/ directory (I33 not in SKILL.md). --out is the CONVENTION-RESOLVED destination; if it exists, a
-2/-3 suffix is appended (non-overwrite naming). --branch defaults to the
current git branch. --declined-carveout records how many I28/I29 candidates the
model lane dropped for a criteria carve-out before this script ran, so that
exclusion is counted in ## Surfaces instead of going unrecorded.
--declined-residency records how many I28/I29 candidates the report holds as
RESIDENCY-UNRESOLVED (their surface's residency was never established), which
propose no applicable edit and so are held out of --from the same way.

Only I28-a / I28-b / I29-a / I29-b rows (from --from) and I30 / I31 / I32 /
I33 rows (from --from-lane) are emitted, the families carrying
severity-crosswalk rows; all other check ids are counted as declined and left
to the human report.
EOF
}

# shellcheck source=plugins/harness-config/lib/opt-value.sh
source "${SCRIPT_DIR%/*/*/*}/lib/opt-value.sh"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from | --from-lane | --out | --branch | --declined-carveout | --declined-residency)
      require_opt_value emit-findings.sh "$@"
      case "$1" in
        --from) FROM="$2" ;;
        --from-lane) FROM_LANE="$2" ;;
        --out) OUT="$2" ;;
        --branch) BRANCH="$2" ;;
        --declined-carveout) CARVEOUT="$2" ;;
        --declined-residency) RESIDENCY="$2" ;;
        *) ;;
      esac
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

[[ (-n "$FROM" || -n "$FROM_LANE") && -n "$OUT" ]] || {
  usage >&2
  exit 2
}
if [[ -n "$FROM" && ! -f "$FROM" ]]; then
  echo "emit-findings.sh: --from file not found: $FROM" >&2
  exit 2
fi
if [[ -n "$FROM_LANE" && ! -f "$FROM_LANE" ]]; then
  echo "emit-findings.sh: --from-lane file not found: $FROM_LANE" >&2
  exit 2
fi
if [[ -n "$FROM" && "$FROM" == "$FROM_LANE" ]]; then
  echo "emit-findings.sh: --from and --from-lane name the same file; the paths admit different rules" >&2
  exit 2
fi
if [[ -z "$BRANCH" ]]; then
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || {
    echo "emit-findings.sh: no --branch and no current git branch" >&2
    exit 2
  }
fi

ROW_ERE='^.+:[0-9]+:I[0-9]+(-[a-h])?$'
INPUTS=()
[[ -n "$FROM" ]] && INPUTS+=("$FROM")
[[ -n "$FROM_LANE" ]] && INPUTS+=("$FROM_LANE")
if ! LC_ALL=C sed $'s/\r$//' "${INPUTS[@]}" | LC_ALL=C grep -E "$ROW_ERE" >/dev/null; then
  echo "emit-findings.sh: ${INPUTS[*]} carries no instruction-scan.sh or lane rows" >&2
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
CALLER_PWD="$(pwd)"
if [[ -n "$REPO_ROOT" ]]; then
  REPO_ROOT_ALT="$(cd "$REPO_ROOT" 2>/dev/null && pwd)" || REPO_ROOT_ALT=""
  [[ "$REPO_ROOT_ALT" == "$REPO_ROOT" ]] && REPO_ROOT_ALT=""
  git_prefix="$(git rev-parse --show-prefix 2>/dev/null || true)"
  git_prefix="${git_prefix%/}"
  if [[ -z "$git_prefix" ]]; then
    REPO_ROOT_PWD="$CALLER_PWD"
  elif [[ "$CALLER_PWD" == */"$git_prefix" ]]; then
    REPO_ROOT_PWD="${CALLER_PWD%/"$git_prefix"}"
  fi
  [[ "$REPO_ROOT_PWD" == "$REPO_ROOT" || "$REPO_ROOT_PWD" == "$REPO_ROOT_ALT" ]] && REPO_ROOT_PWD=""
fi

if [[ -n "$CARVEOUT" && ! "$CARVEOUT" =~ ^[0-9]+$ ]]; then
  echo "emit-findings.sh: --declined-carveout takes a non-negative integer" >&2
  exit 2
fi
if [[ -n "$RESIDENCY" && ! "$RESIDENCY" =~ ^[0-9]+$ ]]; then
  echo "emit-findings.sh: --declined-residency takes a non-negative integer" >&2
  exit 2
fi

CYGPATH_BIN="$(command -v cygpath 2>/dev/null || true)"
CYGPATH_IO=""
if [[ -n "$CYGPATH_BIN" ]]; then
  CYGPATH_IO="$(mktemp 2>/dev/null || true)"
  [[ -n "$CYGPATH_IO" ]] || CYGPATH_BIN=""
fi

IDMAP="$(mktemp)"
trap 'rm -f "$IDMAP" ${CYGPATH_IO:+"$CYGPATH_IO"}' EXIT
LC_ALL=C sed $'s/\r$//' "${INPUTS[@]}" |
  LC_ALL=C grep -E ':I(28-[ab]|29-[ab]|3[0-3])$' |
  bash "$SCRIPT_DIR/finding-ids.sh" >"$IDMAP" 2>/dev/null || true

LC_ALL=C awk \
  -v branch="$BRANCH" -v date_utc="$DATE_UTC" -v repo_root="$REPO_ROOT" \
  -v repo_root_alt="$REPO_ROOT_ALT" -v repo_root_pwd="$REPO_ROOT_PWD" \
  -v caller_pwd="$CALLER_PWD" -v carveout="$CARVEOUT" -v residency="$RESIDENCY" \
  -v cygpath_bin="$CYGPATH_BIN" -v cygpath_io="$CYGPATH_IO" \
  -v idmap="$IDMAP" -v lane_file="$FROM_LANE" -v have_scan="${FROM:+1}" \
  -f "${SCRIPT_DIR%/*/*/*}/lib/review-findings-emit.awk" -f "$SCRIPT_DIR/finding-rules.awk" -f "$SCRIPT_DIR/repo-paths.awk" -f "$SCRIPT_DIR/instruction-source.awk" -f "$SCRIPT_DIR/emit-findings.awk" -- "${INPUTS[@]}" >"$OUT"

echo "emit-findings.sh: wrote $OUT"
