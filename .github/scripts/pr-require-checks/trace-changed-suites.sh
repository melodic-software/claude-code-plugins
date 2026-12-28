#!/usr/bin/env bash
set -euo pipefail

SHARD="${SHARD_INDEX:?SHARD_INDEX is required}"
RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"

shards=$(jq length <<<"${TRACE_PARTITIONS:-[]}")
((shards > 0)) || {
  echo "::error::select-tests lists suites to trace but gave no trace partition."
  exit 1
}

mapfile -t suites < <(jq -r '.[]' <<<"${SUITES:-[]}")
if [[ "${#suites[@]}" -eq 0 ]]; then
  echo "::error::select-tests gave this job no suites; it runs only to trace some."
  exit 1
fi

rc=0
scripts/selection-audit.sh trace --strict --shard "$SHARD/$shards" --jobs 3 --budget 720 \
  --out "$RUNNER_TEMP/selection-audit" "${suites[@]}" || rc=$?
case "$rc" in
  0) ;;
  1)
    awk -F'\t' '
      !($1 in reads) { order[++n] = $1 }
      { reads[$1] = reads[$1] (count[$1]++ ? ", " : "") $2 " (" $3 ")" }
      END {
        for (i = 1; i <= n; i++) {
          s = order[i]
          printf "::error file=%s,title=Undeclared suite reads::%s reads %d file(s) whose change does not select it: %s. Declare each in a leading # test-scope: <glob>... (or // test-scope:) header comment on the suite (rule R8; see scripts/affected-tests.sh --help).\n", s, s, count[s], reads[s]
        }
      }' "$RUNNER_TEMP/selection-audit/gaps.tsv"
    awk -F'\t' '$2 == "not-traced" { printf "::error file=%s,title=Suite not traced::%s was not traced inside the budget, so it is not checked.\n", $1, $1 }' \
      "$RUNNER_TEMP/selection-audit/suites.tsv"
    grep -q $'\tnot checked' "$RUNNER_TEMP/selection-audit/verdicts.tsv" &&
      echo "::error::some files the suites read were not checked against the selector; see the job summary."
    ;;
  *) echo "::error::scripts/selection-audit.sh could not run the trace (exit $rc); see the log above." ;;
esac
exit "$rc"
