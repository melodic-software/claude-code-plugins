#!/usr/bin/env bash
# Exit 0 = the plan is ready to implement
# Exit 1 = at least one readiness criterion fails
# Exit 2 = usage or environment error (missing or unreadable file, ...)

set -uo pipefail

usage() {
  cat <<'TXT'
Readiness gate run before implementation starts against a PLAN.md.

Usage: bash check-plan-ready.sh [--ledger <interview-checklist.md>] <PLAN.md>
  --ledger  the interview ledger; default: interview-checklist.md beside PLAN.md, when present
  --help    print this help

Exit 0 ready; 1 not ready; 2 usage or environment error.

Criteria, each run whatever the others report:
  approval        check-plan-outcome.sh --approval-only passes (a recorded `Approval:` line)
  open-questions  check-open-questions.sh --ledger exits 0 (open=0, nothing superseded or stale);
                  passes with ledger=none when no ledger exists
  outcome         check-plan-outcome.sh passes
  review          the blast radius (the first level its section names) is below MEDIUM,
                  or the plan records no unfenced `Reviewer: skipped` line

Output (stdout, greppable): one criterion=<name> status=<pass|fail> ... line per criterion,
then ready=<yes|no> and, when not ready, failing=<name>[,<name>...].
TXT
}

die() {
  echo "error: $1" >&2
  exit 2
}

plan=""
ledger=""
ledger_named=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --ledger)
      [[ $# -ge 2 && -n "$2" ]] || die "--ledger needs a value"
      ledger="$2"
      ledger_named=1
      shift 2
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$plan" ]] || die "exactly one PLAN.md path is expected"
      plan="$1"
      shift
      ;;
  esac
done

[[ -n "$plan" ]] || die "a PLAN.md path is required (see --help)"
[[ -f "$plan" ]] || die "not a file: $plan"
[[ -r "$plan" ]] || die "not readable: $plan"

here="$(dirname "${BASH_SOURCE[0]}")"
outcome_sh="$here/check-plan-outcome.sh"
questions_sh="$here/check-open-questions.sh"

if [[ "$ledger_named" -eq 1 ]]; then
  [[ -f "$ledger" ]] || die "--ledger not found: $ledger"
else
  ledger="$(dirname "$plan")/interview-checklist.md"
  [[ -f "$ledger" ]] || ledger=""
fi

failing=""
report() {
  printf 'criterion=%s status=%s %s\n' "$1" "$2" "$3"
  [[ "$2" == pass ]] || failing="${failing:+$failing,}$1"
}

out="$(bash "$outcome_sh" --approval-only "$plan" 2>&1)"
case $? in
  0) report approval pass "(check-plan-outcome.sh --approval-only)" ;;
  1) report approval fail "(no 'Approval:' line with a recorded value; record who approved and when, or the unattended mandate)" ;;
  *) report approval fail "(check-plan-outcome.sh --approval-only could not run: $(tail -n 1 <<<"$out"))" ;;
esac

if [[ -z "$ledger" ]]; then
  report open-questions pass "ledger=none"
else
  out="$(bash "$questions_sh" --ledger "$ledger" 2>/dev/null)"
  status=$?
  verdict="$(tail -n 1 <<<"$out")"
  case "$status" in
    0) report open-questions pass "ledger=$ledger $verdict" ;;
    1) report open-questions fail "ledger=$ledger $verdict (resolve or reconfirm every open, superseded or stale question)" ;;
    *) report open-questions fail "ledger=$ledger $verdict (ungradeable; run check-open-questions.sh --ledger for the reason)" ;;
  esac
fi

out="$(bash "$outcome_sh" "$plan" 2>&1)"
case $? in
  0) report outcome pass "(check-plan-outcome.sh)" ;;
  1)
    names="$(sed -n 's/^criterion=\([^ ]*\) status=fail.*/\1/p' <<<"$out" | paste -sd, -)"
    report outcome fail "failed=${names:-unknown} (run check-plan-outcome.sh for each failure)"
    ;;
  *) report outcome fail "(check-plan-outcome.sh could not run: $(tail -n 1 <<<"$out"))" ;;
esac

review="$(
  tr -d '\r' <"$plan" | awk '
    function take(line) {
      if (level == "" && match(line, /(LOW|MEDIUM|HIGH|CRITICAL)/)) level = substr(line, RSTART, RLENGTH)
    }
    match($0, /^[ \t]*(```+|~~~+)/) {
      fence = substr($0, RSTART, RLENGTH)
      sub(/^[ \t]*/, "", fence)
      bare = (substr($0, RSTART + RLENGTH) ~ /^[ \t]*$/)
      if (!in_fence) { in_fence = 1; fence_ch = substr(fence, 1, 1); fence_len = length(fence); next }
      if (substr(fence, 1, 1) == fence_ch && length(fence) >= fence_len && bare) in_fence = 0
      next
    }
    in_fence { next }
    tolower($0) ~ /^[ \t>*_-]*reviewer[*_]*:[*_ \t]*skipped/ { skipped = 1 }
    /^#+[ \t]/ {
      window = 0
      if (tolower($0) ~ /blast[- ]radius/) { take($0); window = 4 }
      next
    }
    tolower($0) ~ /^[ \t*_-]*blast[- ]radius[ \t*_]*:/ { take($0); window = 1; next }
    window > 0 && /[^ \t]/ { take($0); window-- }
    END { printf "%s %d\n", (level == "" ? "none" : level), skipped }
  '
)"
level="${review% *}"
skipped="${review#* }"
reviewer=not-skipped
[[ "$skipped" -eq 1 ]] && reviewer=skipped
case "$level" in
  MEDIUM | HIGH | CRITICAL)
    if [[ "$skipped" -eq 1 ]]; then
      report review fail "blast=$level reviewer=skipped (a MEDIUM or higher plan needs the plan review; run it and record 'Reviewer: ran')"
    else
      report review pass "blast=$level reviewer=$reviewer"
    fi
    ;;
  *) report review pass "blast=$level reviewer=$reviewer" ;;
esac

if [[ -z "$failing" ]]; then
  echo "ready=yes"
  exit 0
fi
echo "ready=no failing=$failing"
exit 1
