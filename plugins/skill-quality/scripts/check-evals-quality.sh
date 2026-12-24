#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Deterministic eval-quality lint for skill evals/evals.json files: checks Q1-Q4 FAIL, Q5-Q11 WARN.

Usage:
  bash check-evals-quality.sh <evals.json> [<evals.json> ...]
  bash check-evals-quality.sh --help

  <evals.json>  an evals file; fixtures resolve against its skill directory, then the evals directory
  --help, -h    print this help

Exit 0 = no FAIL findings (WARNs allowed); 1 = one or more FAIL findings;
2 = usage/environment error (no jq, missing file, unparsable JSON).
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

if ! command -v jq >/dev/null 2>&1; then
  printf 'Error: jq is required (quality lint is jq-based; schema validation is a separate step)\n' >&2
  exit 2
fi

if [[ $# -lt 1 ]]; then
  printf 'Usage: check-evals-quality.sh <evals.json> [<evals.json> ...] (run with --help)\n' >&2
  exit 2
fi

for f in "$@"; do
  if [[ "$f" == -* && ! -f "$f" ]]; then
    printf 'Error: unknown option: %s (run with --help)\n' "$f" >&2
    exit 2
  fi
  if [[ ! -f "$f" ]]; then
    printf 'Error: not a file: %s\n' "$f" >&2
    exit 2
  fi
done

EXPECTED_OUTPUT_MIN=40
VAGUE_RE='^(the )?(output|response|result|it) (is|looks|seems) (good|correct|right|fine|reasonable|appropriate|as expected)[.]?$|^(works( as expected| correctly| well)?|correct( behavior)?|looks good|handles it( gracefully| well)?|good (output|behavior|response)|behaves (correctly|properly|well|as expected)|responds appropriately)[.]?$'
EVALUATIVE_RE='(?<![A-Za-z0-9_])(good|appropriate|reasonable|properly|correctly|useful|helpful|adequate|sensible)(?![A-Za-z0-9_])'
NEGATIVE_RE='refus|declin|must not|does not|doesn.t|never|reject|block|anti-pattern|antipattern|not |guardrail|instead of|rather than|without'
PROSE_PATH_RE='(?:\./)?(?:[A-Za-z0-9_.@+-]+/)+[A-Za-z0-9_.@+-]+\.(?:md|json|ts|tsx|js|jsx|mjs|cjs|py|sh|bash|zsh|yml|yaml|toml|txt|html|htm|css|scss|rs|go|java|rb|php|c|h|cpp|hpp|cc|cs|sql|xml|svg|png|jpg|jpeg|gif|webp|pdf|lock|env|cfg|ini|conf)'

FAILED=0
WARNINGS=0

err() {
  printf 'FAIL: %s\n' "$*" >&2
  FAILED=$((FAILED + 1))
}

warn() {
  printf 'WARN: %s\n' "$*" >&2
  WARNINGS=$((WARNINGS + 1))
}

US=$'\x1f'
LINT_OUT="$(jq -r --arg u "$US" --arg vague "$VAGUE_RE" --arg evaluative "$EVALUATIVE_RE" --arg neg "$NEGATIVE_RE" \
  --arg prose_path "$PROSE_PATH_RE" --argjson min "$EXPECTED_OUTPUT_MIN" \
  -f "$SCRIPT_DIR/evals-quality.jq" "$@" 2>&1)"
JQ_RC=$?
LINT_OUT="${LINT_OUT//$'\r'/}"

if [[ $JQ_RC -ne 0 ]]; then
  printf 'Error: jq failed (unparsable JSON or internal error) — run schema validation on the input first:\n%s\n' "$LINT_OUT" >&2
  exit 2
fi

strip_trailing_punct() {
  local s="$1"
  while [[ "$s" == *[[:punct:]] ]]; do
    s="${s%?}"
  done
  printf '%s' "$s"
}

roots_for=""
set_fixture_roots() {
  [[ "$1" == "$roots_for" ]] && return 0
  roots_for="$1"
  evals_dir="$(dirname "$1")"
  skill_dir="$(dirname "$evals_dir")"
}

fixture_missing() {
  [[ ! -e "$skill_dir/$1" && ! -e "$evals_dir/$1" ]]
}

while IFS="$US" read -r kind a b c; do
  [[ -z "$kind" ]] && continue
  case "$kind" in
    FAIL) err "$a" ;;
    WARN) warn "$a" ;;
    FILE)
      if [[ "$c" == /* || "$c" =~ ^[A-Za-z]: || "/$c/" == *"/../"* ]]; then
        err "$a: $b: files entry \"$c\" escapes the documented fixture roots (absolute path or '..' component) — fixtures must live under the skill or evals directory (Q4)"
      else
        set_fixture_roots "$a"
        if fixture_missing "$c"; then
          err "$a: $b: files entry \"$c\" not found under $skill_dir/ or $evals_dir/ — a case whose fixtures cannot be found cannot be exercised (Q4)"
        fi
      fi
      ;;
    PROSE)
      c="$(strip_trailing_punct "$c")"
      [[ -z "$c" ]] && continue
      first="${c%%/*}"
      if [[ "$c" == *"://"* ]] ||
        [[ "$first" =~ ^[A-Za-z0-9-]+([.][A-Za-z0-9-]+)*[.][A-Za-z]{2,}$ ]]; then
        continue
      fi
      set_fixture_roots "$a"
      if [[ "/$c/" == *"/../"* ]] || fixture_missing "$c"; then
        warn "$a: $b: path-shaped token \"$c\" in prompt/expected_output resolves to no fixture under $skill_dir/ or $evals_dir/ while files is empty — add it to files, ship a fixture, or set narration: true (Q4)"
      fi
      ;;
    *) err "internal: unrecognized lint line kind '$kind'" ;;
  esac
done <<<"$LINT_OUT"

if [[ $FAILED -gt 0 ]]; then
  printf 'check-evals-quality: FAIL (%d failure(s), %d warning(s) across %d file(s))\n' "$FAILED" "$WARNINGS" "$#"
  exit 1
fi
printf 'check-evals-quality: PASS (%d warning(s) across %d file(s))\n' "$WARNINGS" "$#"
exit 0
