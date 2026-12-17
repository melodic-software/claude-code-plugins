#!/usr/bin/env bash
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
  --before-model <id>      Explicit prior judge model ID (without catalog files)
  --after-model <id>       Explicit candidate judge model ID (without catalog files)
  --rubric <path>          Rubric file hashed into rubricHash metadata
  --rubric-hash <hash>     Explicit rubricHash override
  --model-snapshot <id>    Explicit modelSnapshot override
  --work-type <type>       Filter catalog profile checks (e.g. review)
  --capability-tier <tier> Filter catalog profile checks
  --workload <name>        Filter catalog profile checks (unfiltered defaults to judge)
  --all-workloads          Inspect all catalog workloads without defaulting to judge
  --min-kappa <float>      Override minimum Cohen's kappa (default: 0.60)
  --min-sensitivity <f>    Override minimum sensitivity (default: 0.85)
  --min-specificity <f>    Override minimum specificity (default: 0.85)
  --min-agreement <f>      Override minimum raw agreement (default: 0.90)
  --allow-single-class     Waive NA metrics on single-class holdout splits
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
has_model_flags=0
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
    --before-model | --after-model)
      (($# >= 2)) || {
        usage
        exit 2
      }
      has_model_flags=1
      passthru+=("$1" "$2")
      shift 2
      ;;
    --holdout | --baseline-holdout | --rubric | --rubric-hash | --model-snapshot | \
      --work-type | --capability-tier | --workload | \
      --min-kappa | --min-sensitivity | --min-specificity | --min-agreement)
      (($# >= 2)) || {
        usage
        exit 2
      }
      passthru+=("$1" "$2")
      shift 2
      ;;
    --detect-only | --json | --allow-single-class | --all-workloads)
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
    resolved="$(command -v "$cand" 2>/dev/null)" || continue
    lower="$(printf '%s' "$resolved" | tr '[:upper:]' '[:lower:]')"
    if [[ "$lower" == *windowsapps* && ! -s "$resolved" ]]; then
      continue
    fi
    if "$cand" -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)" 2>/dev/null; then
      PYTHON="$cand"
      break
    fi
  done
fi
if [[ -z "$PYTHON" ]]; then
  echo "judge-promotion-hook: Python 3.9+ not found" >&2
  exit 2
fi

if [[ -n "$before_catalog" || -n "$after_catalog" ]]; then
  if ((has_model_flags)); then
    echo "judge-promotion-hook: cannot combine catalog files with --before-model/--after-model" >&2
    exit 2
  fi
  if [[ -z "$before_catalog" || -z "$after_catalog" ]]; then
    echo "judge-promotion-hook: --before-catalog and --after-catalog must both be set" >&2
    exit 2
  fi
  exec "$PYTHON" "$RECALIBRATE" --before-catalog "$before_catalog" --after-catalog "$after_catalog" ${passthru[@]+"${passthru[@]}"}
fi

if ((has_model_flags)); then
  exec "$PYTHON" "$RECALIBRATE" ${passthru[@]+"${passthru[@]}"}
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

if git -C "$repo" cat-file -e "${base_ref}:${CATALOG_REL}" 2>/dev/null; then
  git -C "$repo" show "${base_ref}:${CATALOG_REL}" >"$tmp/before-catalog.json" || exit 2
else
  printf '{}\n' >"$tmp/before-catalog.json" || exit 2
fi

if [[ "$head_ref" == "WORKTREE" ]]; then
  if [[ -f "$repo/$CATALOG_REL" ]]; then
    cp "$repo/$CATALOG_REL" "$tmp/after-catalog.json" || exit 2
  else
    printf '{}\n' >"$tmp/after-catalog.json" || exit 2
  fi
else
  if ! git -C "$repo" rev-parse --verify "${head_ref}^{commit}" >/dev/null 2>&1; then
    echo "judge-promotion-hook: head ref '$head_ref' not found in '$repo'" >&2
    exit 2
  fi
  if git -C "$repo" cat-file -e "${head_ref}:${CATALOG_REL}" 2>/dev/null; then
    git -C "$repo" show "${head_ref}:${CATALOG_REL}" >"$tmp/after-catalog.json" || exit 2
  else
    printf '{}\n' >"$tmp/after-catalog.json" || exit 2
  fi
fi

"$PYTHON" "$RECALIBRATE" --before-catalog "$tmp/before-catalog.json" --after-catalog "$tmp/after-catalog.json" ${passthru[@]+"${passthru[@]}"}
