#!/usr/bin/env bash
# test-scope: plugins/verification/skills/confirm/SKILL.md plugins/verification/skills/confirm/context/outcome.md
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$PLUGIN_DIR/skills/confirm/SKILL.md"
OUTCOME="$PLUGIN_DIR/skills/confirm/context/outcome.md"
PASS=0
FAIL=0

section() {
  START="$2" STOP="$3" awk '$0 ~ ENVIRON["START"] { on = 1 } on && $0 ~ ENVIRON["STOP"] && !($0 ~ ENVIRON["START"]) { exit } on' "$1"
}

pin() {
  local label="$1" text="$2" phrase="$3"
  if grep -qF -- "$phrase" <<<"$text"; then
    echo "ok: $label"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — phrase not found: \"$phrase\"" >&2
    FAIL=$((FAIL + 1))
  fi
}

for f in "$SKILL" "$OUTCOME"; do
  [[ -f "$f" ]] || {
    echo "FAIL: missing $f" >&2
    exit 1
  }
done

step7="$(section "$SKILL" '^7\. \*\*Report, verdict' '^   - \*\*Record verdict')"
pin "Stage 2 step 7 applies the native_suggestions off rule while the report is written" "$step7" \
  "no report line (gaps and not-run items included) names"
pin "Stage 2 step 7 says the withheld offer is not a skipped check" "$step7" \
  "or its offer; it is not a skipped check."

template="$(section "$OUTCOME" '^\*\*Native suggestions off\.\*\*' '^$')"
pin "outcome.md keeps the withheld offer out of the gap tables when off" "$template" \
  "row in **Not proved by these checks** or any gap list"

echo "passed: $PASS, failed: $FAIL"
((FAIL == 0))
