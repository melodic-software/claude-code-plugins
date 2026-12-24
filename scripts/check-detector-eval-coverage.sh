#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2

PAIRS_DEFAULT=(
  "plugins/harness-config/skills/audit-permission-grants/scripts/permission-rule-check.sh|plugins/harness-config/skills/audit-permission-grants/evals/evals.json|P[0-9]+[a-z]?"
)

QUALIFYING_ID_ERE='[A-Z][A-Za-z]*[0-9]+[A-Za-z0-9]*'

mode="${1:-discover}"
if [[ "$#" -gt 1 || ("$mode" != discover && "$mode" != --check) ]]; then
  echo "usage: $(basename "$0") [--check]" >&2
  exit 2
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "check-detector-eval-coverage: jq not found; cannot read any eval suite" >&2
  exit 2
fi
if ! command -v shfmt >/dev/null 2>&1; then
  echo "check-detector-eval-coverage: shfmt not found; cannot read emit call sites (pin mvdan/sh v3.14.1, shfmt --to-json --language-dialect bash)" >&2
  exit 2
fi
shfmt_version="$(shfmt --version 2>/dev/null || true)"
shfmt_norm="${shfmt_version#v}"
IFS=. read -r shfmt_maj shfmt_min _ <<<"${shfmt_norm%%[^0-9.]*}"
if [[ -z "${shfmt_maj:-}" || -z "${shfmt_min:-}" ]] || ((shfmt_maj < 3 || (shfmt_maj == 3 && shfmt_min < 13))); then
  echo "check-detector-eval-coverage: shfmt ${shfmt_version:-unknown} is older than v3.13.0 and drops a call after a # that bash keeps; CI pins mvdan/sh v3.14.1" >&2
  exit 2
fi

scan_emits() {
  local file="$1" idre="$2" outfile="$3"
  # pipefail makes the pipeline fail when either shfmt or jq does.
  # shellcheck disable=SC2094  # "$file" is only read; "$outfile" is a separate temp file
  shfmt --language-dialect bash --filename "$(basename -- "$file")" --to-json <"$file" 2>/dev/null |
    jq -r --arg idre "$idre" -f "$SCRIPT_DIR/lib/emit-calls.jq" >"$outfile"
}

pairs=()
if [[ -n "${DETECTOR_EVAL_COVERAGE_PAIRS:-}" ]]; then
  while IFS= read -r line; do
    [[ -n "${line//[[:space:]]/}" ]] && pairs+=("$line")
  done <<<"$DETECTOR_EVAL_COVERAGE_PAIRS"
else
  pairs=("${PAIRS_DEFAULT[@]}")
fi

if [[ "${#pairs[@]}" -eq 0 ]]; then
  echo "check-detector-eval-coverage: no registered pairs; there is nothing this run could have inspected" >&2
  exit 2
fi

tmp_dir="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp_dir"' EXIT
emitted_tmp="$tmp_dir/emitted"
named_tmp="$tmp_dir/named"
covering_tmp="$tmp_dir/covering"
disclaimed_tmp="$tmp_dir/disclaimed"
scan_tmp="$tmp_dir/scan"
strings_tmp="$tmp_dir/strings"
report_tmp="$tmp_dir/report"
advisory_tmp="$tmp_dir/advisory"
: >"$report_tmp"
: >"$advisory_tmp"

errors=0
total_emitted=0
total_named=0
advisories=0

qualifying_detectors() {
  local evals_path skill script count
  for evals_path in plugins/*/skills/*/evals/evals.json; do
    [[ -f "$evals_path" ]] || continue
    skill="${evals_path%/evals/evals.json}"
    for script in "$skill"/scripts/*.sh; do
      [[ -f "$script" && "$script" != *.test.sh ]] || continue
      grep -q emit -- "$script" || continue
      if scan_emits "$script" "$QUALIFYING_ID_ERE" "$scan_tmp"; then
        count="$(sed -n 's/^ID //p' "$scan_tmp" | sort -u | grep -c .)" || count=0
      else
        count=0
      fi
      [[ "$count" -ge 2 ]] && printf '%s\n' "$script"
    done
  done
}

for row in "${pairs[@]}"; do
  detector="${row%%|*}"
  rest="${row#*|}"
  evals="${rest%%|*}"
  id_re="${rest#*|}"

  if [[ -z "$detector" || -z "$evals" || -z "$id_re" || "$evals" == "$rest" ]]; then
    echo "check-detector-eval-coverage: malformed registry row: $row" >&2
    exit 2
  fi
  if [[ ! -r "$detector" ]]; then
    echo "check-detector-eval-coverage: detector not readable: $detector" >&2
    exit 2
  fi
  if [[ ! -r "$evals" ]]; then
    echo "check-detector-eval-coverage: eval suite not readable: $evals" >&2
    exit 2
  fi

  if ! jq -e . "$evals" >/dev/null 2>&1; then
    echo "check-detector-eval-coverage: $evals is not valid JSON; the eval-named id set cannot be read" >&2
    exit 2
  fi
  if ! jq -e 'type == "object" and (.evals | type) == "array" and (.evals | length) > 0 and ([.evals[] | type] | all(. == "object"))' \
    "$evals" >/dev/null 2>&1; then
    echo "check-detector-eval-coverage: $evals is not a suite this gate can read coverage out of; it must be a JSON object whose 'evals' is a non-empty array of objects" >&2
    exit 2
  fi

  if ! scan_emits "$detector" "$id_re" "$scan_tmp"; then
    echo "check-detector-eval-coverage: $detector has an emit call site shfmt could not parse; the emitted id set cannot be read" >&2
    exit 2
  fi
  sed -n 's/^ID //p' "$scan_tmp" | sort -u >"$emitted_tmp"
  candidate_count="$(sed -n 's/^CANDIDATES //p' "$scan_tmp" | tail -n 1)"
  resolved_count="$(grep -c '^ID ' "$scan_tmp")"

  if [[ "$candidate_count" != "$resolved_count" ]]; then
    {
      echo "check-detector-eval-coverage: $detector has $candidate_count emit call site(s) but only $resolved_count resolved to a check id under /${id_re}/; the emitted id set is incomplete, so no verdict is available"
      sed -n 's/^UNRESOLVED /  unparsed: /p' "$scan_tmp"
    } >&2
    exit 2
  fi

  jq -r '.evals[] | (.expected_output, .expectations) | .. | strings | @json' "$evals" >"$strings_tmp"
  awk -v idre="$id_re" -f "$SCRIPT_DIR/lib/eval-rule-id-mentions.awk" "$strings_tmp" >"$scan_tmp" || {
    echo "check-detector-eval-coverage: scripts/lib/eval-rule-id-mentions.awk failed on $evals, so no verdict is available. Fix the error that awk printed above." >&2
    exit 2
  }
  sed -n 's/^NAMED //p' "$scan_tmp" | sort -u >"$named_tmp"
  sed -n 's/^COVERING //p' "$scan_tmp" | sort -u >"$covering_tmp"
  sed -n 's/^DISCLAIMED //p' "$scan_tmp" | sort -u >"$disclaimed_tmp"

  emitted_count="$(grep -c . "$emitted_tmp")"
  named_count="$(grep -c . "$named_tmp")"

  if [[ "$emitted_count" -eq 0 ]]; then
    echo "check-detector-eval-coverage: no check ids extracted from $detector with /${id_re}/; the extraction, not the eval suite, is broken" >&2
    exit 2
  fi

  total_emitted=$((total_emitted + emitted_count))
  total_named=$((total_named + named_count))

  if [[ "$mode" == "discover" ]]; then
    {
      echo "$detector"
      echo "  evals:          $evals"
      echo "  id pattern:     $id_re"
      echo "  emitted ids:    $emitted_count"
      echo "  eval-named ids: $named_count"
      while IFS= read -r id; do
        if grep -Fxq -- "$id" "$covering_tmp"; then
          printf '    COVERED    %s\n' "$id"
        elif grep -Fxq -- "$id" "$disclaimed_tmp"; then
          advisories=$((advisories + 1))
          printf '    DISCLAIMED %s\n' "$id"
        else
          printf '    UNCOVERED  %s\n' "$id"
        fi
      done <"$emitted_tmp"
      while IFS= read -r id; do
        grep -Fxq -- "$id" "$emitted_tmp" || printf '    UNEMITTABLE %s\n' "$id"
      done <"$named_tmp"
    } >>"$report_tmp"
  else
    while IFS= read -r id; do
      if grep -Fxq -- "$id" "$covering_tmp"; then
        continue
      fi
      if grep -Fxq -- "$id" "$disclaimed_tmp"; then
        printf 'DISCLAIMED CHECK ID: %s is emitted by %s and named in %s only inside a negated clause, so nothing there exercises it (advisory, not a finding)\n' \
          "$id" "$detector" "$evals" >>"$advisory_tmp"
        advisories=$((advisories + 1))
        continue
      fi
      echo "UNCOVERED CHECK ID: $id is emitted by $detector and covered by no case in $evals" >&2
      errors=$((errors + 1))
    done <"$emitted_tmp"

    while IFS= read -r id; do
      if ! grep -Fxq -- "$id" "$emitted_tmp"; then
        echo "UNEMITTABLE CHECK ID: $id is named in $evals and $detector cannot emit it" >&2
        errors=$((errors + 1))
      fi
    done <"$named_tmp"
  fi
done

registered_detectors=""
for row in "${pairs[@]}"; do
  registered_detectors+="${row%%|*}"$'\n'
done
while IFS= read -r candidate; do
  [[ -n "$candidate" ]] || continue
  if ! grep -Fxq -- "$candidate" <<<"$registered_detectors"; then
    if [[ "$mode" == "discover" ]]; then
      printf 'UNREGISTERED PAIR: %s emits check ids beside an eval suite and has no registry row\n' \
        "$candidate" >>"$report_tmp"
    else
      echo "UNREGISTERED PAIR: $candidate emits check ids beside an eval suite and has no registry row, so nothing compares them; add a row" >&2
      errors=$((errors + 1))
    fi
  fi
done < <(qualifying_detectors)

denominator="${#pairs[@]} pair(s), $total_emitted emitted id(s), $total_named eval-named id(s)"
if [[ "$advisories" -gt 0 ]]; then
  denominator+=", $advisories disclaimed-only id(s)"
fi

if [[ "$mode" == "discover" ]]; then
  cat "$report_tmp"
  echo "check-detector-eval-coverage: $denominator"
  exit 0
fi

cat "$advisory_tmp"

if [[ "$errors" -gt 0 ]]; then
  echo "check-detector-eval-coverage: FAILED — $errors gap(s) across $denominator" >&2
  exit 1
fi

if [[ "$advisories" -gt 0 ]]; then
  echo "check-detector-eval-coverage: passed with advisories — every emitted check id is named by an eval case ($advisories only inside a negated clause, which exercises nothing) and every eval-named id is emittable ($denominator)"
  exit 0
fi

echo "check-detector-eval-coverage: passed — every emitted check id is covered by an eval case and every eval-named id is emittable ($denominator)"
exit 0
