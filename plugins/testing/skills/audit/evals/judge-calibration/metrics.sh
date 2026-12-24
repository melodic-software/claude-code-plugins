#!/usr/bin/env bash
# metrics.sh: the task-end judge's calibration numbers, from labels.tsv, its
# columns read by header name (calibration.md, beside it).
#
#   metrics.sh [labels.tsv]          per stratum, then pooled as "all", against
#                                    the user's labels (reference_label, the ground
#                                    truth): Cohen's kappa of each model rater
#                                    (every other *_label column holding a
#                                    label) and of the judge, each with
#                                    coverage and raw
#                                    agreement, a rater under 0.6 pooled marked
#                                    failed; the judge's confusion matrix; FLAG
#                                    precision and recall with Wilson 95%
#                                    intervals; prevalence; the achieved FLAG
#                                    n; the judge on rows the user labeled
#                                    UNKNOWN
#   metrics.sh --check [labels.tsv]  exit 1 unless every row has a reference_label,
#                                    a stratum, a split and a label from every
#                                    configured rater (one whose column is
#                                    non-empty on any row); holdout is at least
#                                    a third of each stratum; and every commit
#                                    to the judge prompt (test-judge-prompt.md,
#                                    or section 1 of test-value/SKILL.md, which
#                                    judge::run appends) is an ancestor of the
#                                    first commit to labels.tsv, or
#                                    calibration.md carries a `holdout-only:
#                                    <sha>` line for it. While calibration.md
#                                    carries any such line, the report and
#                                    --table score holdout rows only
#   metrics.sh --sweep [labels.tsv]  run the judge over every row for 10 arms,
#                                    sonnet at low, medium, high and xhigh,
#                                    opus at low, medium and high, and haiku
#                                    at low, medium and high, through
#                                    judge::run and judge::validate (the judge
#                                    run and its verdict checks); keep each
#                                    arm's verdicts in
#                                    sweep/<model>-<effort>.tsv and each run's
#                                    cost and wall seconds in
#                                    sweep/<model>-<effort>.runs.tsv beside the
#                                    labels; then print --table
#   metrics.sh --table [labels.tsv]  the sweep table from the kept sweep/ files:
#                                    per arm accuracy, FLAG precision and recall
#                                    with Wilson intervals, coverage, cost per
#                                    row, wall time per run (median, p95 by
#                                    nearest rank) and per arm, and the exact
#                                    McNemar p against the most accurate arm;
#                                    then the chosen arm and the fallback
#   metrics.sh --rerun <model> <effort> [labels.tsv]
#                                    two more runs of a swept arm over every
#                                    row (sweep/<model>-<effort>.rerun<n>.tsv);
#                                    prints the share of rows whose verdict
#                                    differs between any two of the three runs
#
# Labels are FLAG, PASS or UNKNOWN. A judge or rater UNKNOWN on a row the user
# labeled FLAG or PASS is an abstention: left out of kappa, precision and
# recall, and counted against coverage, whose denominator is the rows the user
# labeled FLAG or PASS. On a row the user labeled UNKNOWN, a judge UNKNOWN is
# correct and a FLAG or PASS is over-reach; a FLAG there counts against FLAG
# precision. Kappa is three-class over the rows where neither side abstained,
# and prints NA when no row qualifies or chance agreement is 1. Intervals use
# z = 1.959964 and print to 4 decimals.
#
# Selection: a verdict is correct when it equals the user's label, so an
# UNKNOWN on a FLAG or PASS row is wrong. Arms whose two-sided exact McNemar
# test (binomial on the discordant rows) against the most accurate arm is not
# significant at 0.05 tie with it; among tied arms sonnet wins, then the lower
# p95 wall time per run, then the lower cost per row. The fallback is the best
# arm of the other class by the same rule, tested against that class's most
# accurate arm. Ties for most accurate break the same way.
#
# A case is a directory cases/<id>/ holding the test file and the code it
# tests, each at its repository path plus `.fixture`. The sweep copies that
# directory, suffixes stripped, into an empty temporary repository, so the
# judge can read the code under test and sees no id, label or other case.
# TEST_JUDGE_CMD (the hooks' seam) replaces `claude`.
set -uo pipefail

if [[ -n "${CAL_JUDGE_INNER:-}" ]]; then
  out="$("$CAL_JUDGE_INNER" "$@")"
  rc=$?
  printf '%s\n' "$out"
  jq -r '.total_cost_usd? // 0' <<<"$out" >>"$CAL_COST_LOG" 2>/dev/null
  exit "$rc"
fi

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/${BASH_SOURCE[0]##*/}"
HOOKS="${SELF%/*/*/*/*/*}/hooks"
PROMPT=plugins/testing/hooks/test-judge-prompt.md
SKILL=plugins/testing/skills/test-value/SKILL.md
CALMD=plugins/testing/skills/audit/evals/judge-calibration/calibration.md
ARMS="sonnet-low sonnet-medium sonnet-high sonnet-xhigh opus-low opus-medium opus-high haiku-low haiku-medium haiku-high"

PROGRAMS="${SELF%/*}/metrics"

marks() {
  local top
  top="$(git -C "$(cd "$(dirname "$1")" && pwd -P)" rev-parse --show-toplevel 2>/dev/null)" || return 0
  grep -E '^holdout-only: [0-9a-f]+$' "$top/$CALMD" 2>/dev/null
}

holdout() {
  [[ -n "$(marks "$1")" ]] || return 0
  echo "holdout rows only: calibration.md has a holdout-only line" >&2
  echo 1
}

section1() {
  git -C "$1" show "$2:$SKILL" 2>/dev/null | awk '/^## 1\. /{f=1} f&&/^## /&&!/^## 1\. /{exit} f'
}

prompt_commits() {
  local c
  git -C "$1" log --format=%H -- "$PROMPT"
  git -C "$1" log --format=%H -- "$SKILL" | while read -r c; do
    [[ "$(section1 "$1" "$c")" == "$(section1 "$1" "$c^")" ]] || echo "$c"
  done
}

report() {
  awk -v ho="$(holdout "$1")" -f "$PROGRAMS/label-stats.awk" -f "$PROGRAMS/report.awk" -- "$1"
}

check() {
  local labels="$1" bad=0 top abs first p s marked out
  out="$(awk -f "$PROGRAMS/label-stats.awk" -f "$PROGRAMS/label-problems.awk" -- "$labels")" || return 2
  [[ -n "$out" ]] && printf '%s\n' "$out" && bad=1
  abs="$(cd "$(dirname "$labels")" && pwd -P)/${labels##*/}"
  top="$(git -C "${abs%/*}" rev-parse --show-toplevel 2>/dev/null)"
  [[ -n "$top" ]] && first="$(git -C "$top" log --format=%H -- "${abs#"$top"/}" 2>/dev/null | tail -n 1)"
  if [[ -z "${first:-}" ]]; then
    echo "labels.tsv has no commit, so the prompt freeze cannot be checked"
    bad=1
  else
    while read -r p; do
      git -C "$top" merge-base --is-ancestor "$p" "$first" && continue
      marked=0
      while read -r _ s; do
        [[ ${#s} -ge 7 && "$p" == "$s"* ]] && marked=1
      done < <(marks "$labels")
      ((marked)) && continue
      echo "${p:0:12} changed the judge prompt after labels.tsv was first committed, and calibration.md has no 'holdout-only: <sha>' line for it"
      bad=1
    done < <(prompt_commits "$top")
  fi
  return "$bad"
}

now() {
  local t="${EPOCHREALTIME:-$(date +%s)}"
  printf '%s' "${t/,/.}"
}

arm() {
  local labels="$1" dir="$2" runs="$3" fx id t target s n rows names lines info r tid test ord name kh o hit t0
  while IFS= read -r fx <&3; do
    t="$TMPD/repo"
    rm -rf "${t:?}" "$DATA/verdicts"
    mkdir -p "$t"
    git -C "$t" init -q
    id="${fx#cases/}" && id="${id%%/*}"
    while IFS= read -r -d '' s; do
      n="${s#"$dir/cases/$id/"}" && n="${n%.fixture}"
      mkdir -p "$(dirname "$t/$n")" && cp "$s" "$t/$n"
    done < <(find "$dir/cases/$id" -type f -name '*.fixture' -print0)
    target="${fx#cases/"$id"/}" && target="$t/${target%.fixture}"
    rows="$(awk -F'\t' -v f="$fx" 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next }
      $c["file"] == f { print $c["id"] "\t" $c["test"] "\t" $c["note"] }' "$labels")"
    names="$(cut -f2 <<<"$rows" | sed -E 's/^(.*) #([0-9]+)$/\2 \1/; t; s/^/1 /' | jq -Rsc 'split("\n") | map(select(. != ""))')"
    lines="$(cut -f3 <<<"$rows" | sed -nE 's/.*changed ([0-9,-]+).*/\1/p' | head -n 1 | tr ',' '\n' |
      awk -F- 'NF { for (i = $1; i <= ($2 == "" ? $1 : $2); i++) print i }' | jq -sc .)"
    info="$(jq -cn --arg f "$target" --arg r "$t" --argjson names "$names" --argjson lines "$lines" \
      '{file: $f, repo: $r, whole: false, names: $names, base_ok: 0, lines: $lines, writers: [], owner: ""}')"
    git -C "$t" add -A && git -C "$t" -c user.name=calibration -c user.email=calibration@localhost commit -qm case
    judge::derive "$info"
    if [[ -n "$KEYS" ]] && judge::reserve_run; then
      : >"$CAL_COST_LOG"
      t0="$(now)"
      judge::run "$info" "$KEYS" "$JUDGE_RUN_TIMEOUT" "$HINT" "$RUNRES"
      awk -v t0="$t0" -v t1="$(now)" '{ s += $1 } END { printf "%.6f\t%.3f\n", s, t1 - t0 }' "$CAL_COST_LOG" >>"$runs"
    fi
    while IFS=$'\t' read -r tid test _; do
      ord=1 name="$test"
      [[ "$test" =~ ^(.*)\ \#([0-9]+)$ ]] && name="${BASH_REMATCH[1]}" ord="${BASH_REMATCH[2]}"
      hit=""
      while read -r kh o _ r; do
        [[ "$o" == "$ord" && "$r" == "$name" && -f "$DATA/verdicts/$PKEY/$SID/$kh.json" ]] && hit="$kh"
      done <<<"$KEYS"
      if [[ -z "$hit" ]]; then
        printf '%s\tUNKNOWN\t-\t-\tno verdict for this block\n' "$tid"
        continue
      fi
      judge::relay_reset
      judge::validate "$DATA/verdicts/$PKEY/$SID/$hit.json" "$target"
      jq -r --arg id "$tid" '[$id, .verdict, .model, .effort, (.reason // "" | gsub("[\t\n]"; " "))] | @tsv' <<<"$RELAY"
    done <<<"$rows"
  done 3< <(awk -F'\t' 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next } !seen[$c["file"]]++ { print $c["file"] }' "$labels")
}

judge_env() {
  TMPD="$(mktemp -d)" || return 2
  trap 'rm -rf "${TMPD:?}"' EXIT
  mkdir -p "$TMPD/data"
  HOOK_DIR="$(cd "$HOOKS" && pwd -P)" DATA="$TMPD/data" PKEY=calibration SID=sweep TPATH="$TMPD/none.jsonl"
  # shellcheck source=plugins/testing/hooks/scanner-run.sh
  source "$HOOK_DIR/scanner-run.sh"
  # shellcheck source=plugins/testing/hooks/judge-lib.sh
  source "$HOOK_DIR/judge-lib.sh"
  unset CLAUDE_PLUGIN_OPTION_TEST_JUDGE_SESSION_RUNS
  export CAL_JUDGE_INNER="${TEST_JUDGE_CMD:-claude}" CAL_COST_LOG="$TMPD/cost"
  TEST_JUDGE_CMD="$SELF"
}

run_arm() {
  local labels="$1" m="$2" e="$3" swdir
  swdir="$(cd "$(dirname "$labels")" && pwd -P)/sweep"
  mkdir -p "$swdir"
  CLAUDE_PLUGIN_OPTION_TEST_JUDGE_MODEL="$m" CLAUDE_PLUGIN_OPTION_TEST_JUDGE_EFFORT="$e"
  : >"$swdir/$4.runs.tsv"
  arm "$labels" "${swdir%/*}" "$swdir/$4.runs.tsv" >"$swdir/$4.tsv"
  awk -F'\t' -v m="$m" -v e="$e" '$3 != "-" && ($3 != m || $4 != e) { print $1 ": the judge ran as " $3 " " $4 ", not " m " " e > "/dev/stderr"; bad = 1 } END { exit bad }' "$swdir/$4.tsv"
}

sweep() {
  local labels="$1" a bad=0
  judge_env || return 2
  for a in $ARMS; do run_arm "$labels" "${a%-*}" "${a#*-}" "$a" || bad=1; done
  table "$labels" || bad=1
  return "$bad"
}

rerun() {
  local m="$1" e="$2" labels="$3" swdir i bad=0
  swdir="$(cd "$(dirname "$labels")" && pwd -P)/sweep"
  [[ -f "$swdir/$m-$e.tsv" ]] || {
    echo "metrics.sh: no sweep/$m-$e.tsv to compare with; run --sweep first" >&2
    return 2
  }
  judge_env || return 2
  for i in 1 2; do run_arm "$labels" "$m" "$e" "$m-$e.rerun$i" || bad=1; done
  printf '| run | model | effort | rows whose verdict changed |\n|---|---|---|---|\n'
  awk -F'\t' -v m="$m" -v e="$e" '
    FNR == 1 { k++ }
    { v[k, $1] = $2; if (k == 1) id[++n] = $1 }
    END {
      for (i = 1; i <= n; i++) if (v[1, id[i]] != v[2, id[i]] || v[1, id[i]] != v[3, id[i]]) c++
      printf "| rerun | %s | %s | %s |\n", m, e, (n ? sprintf("%.4f (%d/%d)", c / n, c, n) : "NA (0/0)")
    }' "$swdir/$m-$e.tsv" "$swdir/$m-$e.rerun1.tsv" "$swdir/$m-$e.rerun2.tsv"
  return "$bad"
}

table() {
  local labels="$1" swdir a files=()
  swdir="$(cd "$(dirname "$labels")" && pwd -P)/sweep"
  for a in $ARMS; do
    [[ -f "$swdir/$a.tsv" ]] && files+=("$swdir/$a.tsv") && [[ -f "$swdir/$a.runs.tsv" ]] && files+=("$swdir/$a.runs.tsv")
  done
  printf '| model | effort | accuracy | FLAG precision [95%% CI] | FLAG recall [95%% CI] | coverage | cost per row | wall per run, median | wall per run, p95 | wall per arm | McNemar p vs most accurate |\n'
  printf '|---|---|---|---|---|---|---|---|---|---|---|\n'
  awk -v ho="$(holdout "$labels")" -f "$PROGRAMS/label-stats.awk" -f "$PROGRAMS/sweep-table.awk" -- "$labels" "${files[@]}"
}

mode=report
case "${1:-}" in
  --check | --sweep | --table) mode="${1#--}" && shift ;;
  --rerun)
    [[ $# -ge 3 ]] || {
      echo "metrics.sh: --rerun <model> <effort> [labels.tsv]" >&2
      exit 2
    }
    mode=rerun m="$2" e="$3" && shift 3
    ;;
  -h | --help)
    sed -n '2,/^set -uo/p' "$SELF" | sed '$d; s/^# \{0,1\}//'
    exit 0
    ;;
  *) ;;
esac
labels="${1:-${SELF%/*}/labels.tsv}"
[[ -f "$labels" ]] || {
  echo "metrics.sh: no labels file at $labels" >&2
  exit 2
}
if [[ "$mode" == rerun ]]; then rerun "$m" "$e" "$labels"; else "$mode" "$labels"; fi
