#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/../check-open-questions.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
fails=0

printf '{\n  "dependencies": {\n    "bullmq":  "^5.1.0",\n    "zod": "^4.0.0"\n  }\n}\n' >"$TMP/package.json"

check() {
  local name="$1" want_rc="$2" want_err="$3" basis="$4" rc err
  cat >"$TMP/ledger.md" <<LEDGER
# /interview Checklist

- [x] Step 2: rounds
- [x] Step 2 exit: Assumption sweep

## Open-question register

- Q1 | answered | round 1 | Who writes? | admin

## Self-answered facts

- F1 | answered-from-codebase | Which queue library? | BullMQ 5 | $basis

## Assumption sweep

- S1 | sweep 1 | undecided | fact | Q1, queue library | F1
LEDGER
  err="$(bash "$GATE" --ledger "$TMP/ledger.md" --procedure 2>&1 >/dev/null)"
  rc=$?
  if [[ "$rc" -eq "$want_rc" && "$err" == *"$want_err"* ]]; then
    echo "ok   - $name"
  else
    echo "FAIL - $name (rc=$rc, stderr: '$err')"
    fails=$((fails + 1))
  fi
}

wrong="quotes text that is not at the line it names"
check "a quote the file holds, whitespace aside" 0 "" "$TMP/package.json:3 \"bullmq\": \"^5.1.0\""
check "a quote that crosses a line break" 0 "" "$TMP/package.json:3 \"\"^5.1.0\", \"zod\": \"^4.0.0\"\""
check "a quote the file does not hold" 1 "$wrong" "$TMP/package.json:3 \"bullmq\": \"^9.0.0\""
check "a quote far from the line it names" 1 "$wrong" "$TMP/package.json:90 \"bullmq\""
check "a quote from a missing file" 1 "names a file that cannot be read" "$TMP/gone.json:3 \"bullmq\""
check "a web quote is left to the quote-check agent" 0 "" 'https://example.com/a:8 "bullmq"'

if [[ "$fails" -ne 0 ]]; then
  exit 1
fi
