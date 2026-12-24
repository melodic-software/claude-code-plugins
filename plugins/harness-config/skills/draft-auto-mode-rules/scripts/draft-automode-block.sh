#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
draft-automode-block.sh — compose an autoMode block from interview answers.

Usage: draft-automode-block.sh < answers
       draft-automode-block.sh [--help]

Answer records, one per line:
  section <environment|allow|soft_deny|hard_deny>
  label   <short subject>
  covered <what IS covered>          repeatable
  not     <what is NOT covered>      repeatable
  why     <one line of rationale>

Prints a JSON object to stdout. Writes nothing, anywhere, under any flag —
paste the output into your own settings file yourself.

Every emitted section opens with "$defaults": a customized section REPLACES the
built-in rule list rather than adding to it, so omitting the token would discard
every shipped rule in that section.
EOF
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  "") ;;
  *)
    echo "ERROR: unknown argument '$1'" >&2
    exit 2
    ;;
esac

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required" >&2
  exit 2
fi

answers="$(cat)"
if [[ -z "${answers//[[:space:]]/}" ]]; then
  echo "ERROR: no answer records on input — nothing to draft" >&2
  exit 2
fi

printf '%s\n' "$answers" | jq -Rn -f "$SCRIPT_DIR/draft-automode-block.jq"
