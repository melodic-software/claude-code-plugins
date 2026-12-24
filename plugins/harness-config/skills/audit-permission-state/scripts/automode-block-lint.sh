#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
automode-block-lint.sh — lint the autoMode classifier block.

Usage: automode-block-lint.sh [--critique|--help]

  (no arg)    the mechanical checks: $defaults omissions, contradictions, shadowing,
              provenance text
  --critique  additionally surface `claude auto-mode critique`, wrapped in
              truncation and empty-output detection
  --help      this message

Requires python3 and claude for this lane only; absent, it prints a visible skip
notice and exits 0 so the rest of the skill still runs. Reads only — it never
runs 'claude auto-mode reset' and never writes any settings file.
EOF
}

critique=0
case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --critique) critique=1 ;;
  "") ;;
  *)
    echo "ERROR: unknown argument '$1'" >&2
    exit 2
    ;;
esac

note() { printf 'BLOCK-NOTE: %s\n' "$1"; }

end_lane() {
  note "$2"
  echo "automode summary findings=0 sections=0 status=$1"
  exit 0
}

PY=""
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1; then
    PY="$candidate"
    break
  fi
done
[[ -n "$PY" ]] || end_lane skipped "autoMode block lane SKIPPED: python3 is not on PATH. This lane needs a non-strict JSON parser because 'claude auto-mode config' emits raw control characters inside string values, which no line-oriented POSIX filter can repair. Every other stage of this skill is unaffected."

CONFIG_FIXTURE="${AUTOMODE_CONFIG_FIXTURE:-}"
DEFAULTS_FIXTURE="${AUTOMODE_DEFAULTS_FIXTURE:-}"

if [[ -z "$CONFIG_FIXTURE" || -z "$DEFAULTS_FIXTURE" ]] && ! command -v claude >/dev/null 2>&1; then
  end_lane skipped "autoMode block lane SKIPPED: 'claude' is not on PATH, so the classifier's own rule lists cannot be read. Every other stage of this skill is unaffected."
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/automode-lint.XXXXXX")" || {
  echo "ERROR: cannot create a scratch directory" >&2
  exit 2
}
trap 'rm -rf "$tmp"' EXIT

capture() {
  local out="$1" fixture="$2" sub="$3"
  if [[ -n "$fixture" ]]; then
    [[ -r "$fixture" ]] || return 1
    cat "$fixture" >"$out" 2>/dev/null
  else
    claude auto-mode "$sub" >"$out" 2>/dev/null
  fi
  [[ -s "$out" ]]
}

capture "$tmp/config.json" "$CONFIG_FIXTURE" config ||
  end_lane unavailable "autoMode block lane produced no usable output: 'claude auto-mode config' returned nothing readable. This is NOT a clean bill -- the block was not read. Exit status from that command is known to be 0 even when it produces nothing, so it is deliberately not consulted here."
capture "$tmp/defaults.json" "$DEFAULTS_FIXTURE" defaults ||
  end_lane unavailable "autoMode block lane produced no usable output: 'claude auto-mode defaults' returned nothing readable, so a \$defaults omission cannot be judged."

"$PY" -I "$SCRIPT_DIR/automode_block_lint.py" "$tmp/config.json" "$tmp/defaults.json"

[[ "$critique" == 1 ]] || exit 0

crit="$tmp/critique.txt"
if [[ -z "${AUTOMODE_CRITIQUE_FIXTURE:-}" ]]; then
  cat >&2 <<'EOF'
CRITIQUE COST NOTICE — nothing has been spawned yet.
  --critique runs `claude auto-mode critique`, a real session on this machine.
  That costs API tokens and leaves the state any session leaves behind. It reads
  your autoMode block and writes no settings file.
EOF
fi
if ! capture "$crit" "${AUTOMODE_CRITIQUE_FIXTURE:-}" critique; then
  note "critique returned nothing; run it yourself. Measured on 2.1.225, as of 2026-08-12 (recheck when a release changes critique's output or exit status): three consecutive runs on one unchanged config produced 3032 bytes, 991 bytes, and no output at all, each exiting 0 -- so an empty result here means nothing about your rules."
  exit 0
fi

echo "--- claude auto-mode critique ---"
cat "$crit"
echo "--- end critique ---"

last_char="$(tr -d '[:space:]' <"$crit" | tail -c 1)"
case "$last_char" in
  . | '!' | '?' | ')' | ']' | '`') ;;
  *)
    note "The critique above appears TRUNCATED -- it does not end on sentence-final punctuation, and truncation is not detectable from exit status (measured: 0 on every run, including an empty one). Treat it as partial and run 'claude auto-mode critique' yourself for the full text."
    ;;
esac
