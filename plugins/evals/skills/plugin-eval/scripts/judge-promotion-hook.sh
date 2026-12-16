#!/usr/bin/env bash
# Detect judge-model promotions in standards/components/model-routing/catalog.json
# and gate them on offline holdout recalibration (Cohen's kappa, sensitivity,
# specificity) via recalibrate-judge.py. Zero live model/API calls.
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RECALIBRATE="$SCRIPT_DIR/recalibrate-judge.py"
CATALOG_REL="standards/components/model-routing/catalog.json"

usage() {
  cat >&2 <<'EOF'
usage: judge-promotion-hook.sh [options]

Inspect standards/components/model-routing/catalog.json across two refs or snapshots
and gate judge promotions on deterministic offline holdout recalibration.

  --repo <dir>             Repository containing standards catalog (default: git root or cwd)
  --base <ref>             Base git ref for catalog comparison (default: origin/main)
  --head <ref>             Head git ref or WORKTREE for working tree (default: HEAD)
  --before-catalog <path>  Explicit baseline catalog.json file
  --after-catalog <path>   Explicit candidate catalog.json file
  --holdout <path>         Holdout {human, judge} pairs JSON/JSONL file
  --baseline-holdout <p>   Optional prior judge holdout pairs for delta reporting
  --rubric <path>          Rubric file hashed into rubricHash metadata
  --work-type <type>       Filter catalog profile checks (e.g. review)
  --capability-tier <tier> Filter catalog profile checks
  --workload <name>        Filter catalog profile checks
  --min-kappa <float>      Override minimum Cohen's kappa (default: 0.60)
  --min-sensitivity <f>    Override minimum sensitivity (default: 0.85)
  --min-specificity <f>    Override minimum specificity (default: 0.85)
  --min-agreement <f>      Override minimum raw agreement (default: 0.90)
  --detect-only            Report promotion status without requiring --holdout
  --json                   Emit JSON report from recalibrate-judge.py
  -h, --help               Show this help text
EOF
}

repo=""
base_ref="origin/main"
head_ref="HEAD"
before_catalog=""
after_catalog=""
passthru=()

while (($# > 0)); do
  case "$1" in
    --repo)
      (($# >= 2)) || {
        usage
        exit 2
      }
      repo="$2"
      shift 2
      ;;
    --base)
      (($# >= 2)) || {
        usage
        exit 2
      }
      base_ref="$2"
      shift 2
      ;;
    --head)
      (($# >= 2)) || {
        usage
        exit 2
      }
      head_ref="$2"
      shift 2
      ;;
    --before-catalog)
      (($# >= 2)) || {
        usage
        exit 2
      }
      before_catalog="$2"
      shift 2
      ;;
    --after-catalog)
      (($# >= 2)) || {
        usage
        exit 2
      }
      after_catalog="$2"
      shift 2
      ;;
    --holdout | --baseline-holdout | --rubric | --rubric-hash | --model-snapshot | \
      --work-type | --capability-tier | --workload | --before-model | --after-model | \
      --min-kappa | --min-sensitivity | --min-specificity | --min-agreement)
      (($# >= 2)) || {
        usage
        exit 2
      }
      passthru+=("$1" "$2")
      shift 2
      ;;
    --detect-only | --json | --allow-single-class)
      passthru+=("$1")
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "judge-promotion-hook: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

PYTHON="${PYTHON_BIN:-}"
if [[ -z "$PYTHON" ]]; then
  for cand in python3 python; do
    if command -v "$cand" >/dev/null 2>&1; then
      PYTHON="$cand"
      break
    fi
  done
fi
if [[ -z "$PYTHON" ]]; then
  echo "judge-promotion-hook: python3 not found" >&2
  exit 2
fi

if [[ -n "$before_catalog" || -n "$after_catalog" ]]; then
  if [[ -z "$before_catalog" || -z "$after_catalog" ]]; then
    echo "judge-promotion-hook: --before-catalog and --after-catalog must both be set" >&2
    exit 2
  fi
  exec "$PYTHON" "$RECALIBRATE" --before-catalog "$before_catalog" --after-catalog "$after_catalog" ${passthru[@]+"${passthru[@]}"}
fi

if [[ -z "$repo" ]]; then
  repo="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi

if ! git -C "$repo" rev-parse --verify "${base_ref}^{commit}" >/dev/null 2>&1; then
  echo "judge-promotion-hook: base ref '$base_ref' not found in '$repo'" >&2
  exit 2
fi

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

if ! git -C "$repo" cat-file -e "${base_ref}:${CATALOG_REL}" 2>/dev/null; then
  echo "judge-promotion-hook: ${CATALOG_REL} absent at ${base_ref}; no catalog diff"
  exit 0
fi

git -C "$repo" show "${base_ref}:${CATALOG_REL}" >"$tmp/before-catalog.json" || exit 2

if [[ "$head_ref" == "WORKTREE" ]]; then
  if [[ ! -f "$repo/$CATALOG_REL" ]]; then
    echo "judge-promotion-hook: missing $repo/$CATALOG_REL" >&2
    exit 2
  fi
  cp "$repo/$CATALOG_REL" "$tmp/after-catalog.json" || exit 2
else
  if ! git -C "$repo" cat-file -e "${head_ref}:${CATALOG_REL}" 2>/dev/null; then
    echo "judge-promotion-hook: ${CATALOG_REL} absent at ${head_ref}" >&2
    exit 2
  fi
  git -C "$repo" show "${head_ref}:${CATALOG_REL}" >"$tmp/after-catalog.json" || exit 2
fi

exec "$PYTHON" "$RECALIBRATE" --before-catalog "$tmp/before-catalog.json" --after-catalog "$tmp/after-catalog.json" ${passthru[@]+"${passthru[@]}"}
