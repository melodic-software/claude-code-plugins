#!/usr/bin/env bash
# test-scope: plugins/planning/scripts/check-open-questions.sh plugins/planning/scripts/lib/fence.awk plugins/planning/scripts/open-questions/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-open-questions.sh"

# shellcheck source=../lib/test-pass-fail.sh
source "$SCRIPT_DIR/../lib/test-pass-fail.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

crlf_fence="$TMP/crlf-fence.md"
# shellcheck disable=SC2016 # false-positive: the backticks are literal fence markers
printf '%s\r\n' '```' '- Q9 | open | round 1 | an example |' '```' '' '## Open-question register' '' '- Q1 | answered | round 1 | a | x' >"$crlf_fence"
if bash "$SUT" --ledger "$crlf_fence" >/dev/null 2>&1; then
  pass "a fence in a CRLF ledger closes"
else
  fail "a fence in a CRLF ledger closes"
fi

cd "$SCRIPT_DIR" || exit 2
programs=(lib/fence.awk open-questions/*.awk)
for missing in "${programs[@]}"; do
  copy="$TMP/without-${missing##*/}"
  mkdir -p "$copy/lib" "$copy/open-questions"
  cp "$SUT" "$copy/"
  cp lib/*.sh "$copy/lib/"
  for program in "${programs[@]}"; do
    [[ "$program" == "$missing" ]] || cp "$program" "$copy/$program"
  done
  err="$(bash "$copy/check-open-questions.sh" --ledger "$crlf_fence" 2>&1 >/dev/null)"
  rc=$?
  if [[ "$rc" -eq 2 && "$err" == "error: cannot read $copy/$missing" ]]; then
    pass "a copy without $missing grades nothing and names it"
  else
    fail "a copy without $missing grades nothing and names it (exit $rc, stderr: '$err')"
  fi
done

if [[ "$fails" -ne 0 ]]; then
  printf '\n%d test(s) failed.\n' "$fails" >&2
  exit 1
fi
