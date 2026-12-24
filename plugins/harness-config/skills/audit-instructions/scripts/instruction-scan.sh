#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
instruction-scan.sh: mark I6/I8/I10/I23/I25/I27/I28/I38/I40 instruction candidates in given files.

Usage: instruction-scan.sh [--count | --i6-counts] [--body-only] [--help] FILE...

  FILE...       print one candidate row (file:line:check-id) per match; exit 0
  --count       print the integer candidate count only; exit 0
  --i6-counts   print `I6 raw=<n> surviving=<n>` only: raw is the per-line
                rule (prohibition token, no rationale marker on the line),
                surviving is what the I6 sentence gates emit; exit 0
  --body-only   skip YAML frontmatter, so no row can point at a description,
                when_to_use, or a trigger phrase quoted in one; exit 0
  --help        this message

I6 selects per sentence: the prohibition opens the sentence, no paired
positive or rationale marker sits in it, soft-wrapped lines are joined first,
and frontmatter, fenced code, table rows, and headings are never read.

I8 pattern families (model-era candidates; model lane adjudicates): I8-a
instructed self-check, I8-b conservative-reporting, I8-c don't-think /
don't-reason, I8-f think-carefully steer, I8-g keep-going exhortation. I23 marks self-estimated context-budget phrasing. I27 marks
effort-for-brevity candidates (effort-lowering directive paired with a brevity
token on one line). I28 families: I28-a forced-compliance emphasis
(case-sensitive), I28-b blanket tool defaults. I25: retired sampling
parameters. I38: progress-update suppressors. I40: own-repository history
references (#N, PR #N) in agents/*.md files, outside code spans, owner/repo#N,
TODO(#N), fenced or indented code, and pointer-record blocks.

Advisory: always exits 0 (candidates never fail the run). Requires grep, tr,
and awk (exit 2 when one is absent). Seeds the candidate set of the audit-instructions
skill; the per-surface lane refines every candidate against reference/criteria.md.
EOF
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  *) ;;
esac

for tool in grep tr awk; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: $tool required" >&2
    exit 2
  fi
done

mode="report"
body_only=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --count)
      mode="count"
      shift
      ;;
    --body-only)
      body_only=1
      shift
      ;;
    --i6-counts)
      mode="i6-counts"
      shift
      ;;
    *) break ;;
  esac
done

WB_L="(^|[^[:alnum:]_])"
WB_R='([^[:alnum:]_]|$)'
RATIONALE_ERE="because|${WB_L}since${WB_R}|${WB_L}so that${WB_R}|${WB_L}so it${WB_R}|${WB_L}so the${WB_R}|${WB_L}to avoid${WB_R}|${WB_L}otherwise${WB_R}|${WB_L}in order to${WB_R}|${WB_L}rationale${WB_R}|${WB_L}reason${WB_R}"
I6_CUE_ALT="never|do not|don('|’)?t|must ?not|mustn('|’)?t|should ?not|shouldn('|’)?t"
I6_PAIRED_ERE="${WB_L}(instead|rather than|prefer(s|red|ring)?|in place of|in favou?r of)${WB_R}"
I6_CLAUSE_STOPWORDS=" the a an and or but nor so yet if unless until when while where which who whose that this these those it its they their them we our us you your he she his her i is are was were be been being as at by for from in into of on onto to with without not no never nor don't do does did doing ever even because since though although however therefore thus hence per via plus minus other others such same both all any each every more most less least than there here what how why "
I6_CLAUSE_TRANSPARENT=" just simply always then also still only first next now again finally "
I10_ERE="(show|explain|reproduce|echo|transcribe|verbalize|narrate|share|describe) (your |the )?(thinking|reasoning|thought process|chain of thought)"
I10_ERE="${I10_ERE}|think out loud|walk (me|us) through your (thinking|reasoning)|reasoning_extraction|chain[- ]of[- ]thought"
I10_ERE="${I10_ERE}|<scratchpad>([^/]|\$)|(think|reason|work (it |this |things )?out|work through)[^.]{0,40}scratchpad|scratchpad[^.]{0,40}(think|reason|work (it |this |things )?out|work through)"
I10_ERE="${I10_ERE}|<(thinking|reasoning)>|\"(reasoning|thinking|trace)\"[[:space:]]*:|${WB_L}\`?(reasoning|thinking)\`? (field|key)s?${WB_R}"
I10_ERE="${I10_ERE}|running log of (your |its )?(reasoning|thinking)|${WB_L}(your|its) private notes|(reasoning|thinking) (verbatim|in full)"
I38_ERE="hold (all |any |your |the )?(findings|results|updates|output)( until| for)|(don('|’)?t|do not|never) narrate"
I38_ERE="${I38_ERE}|no (interim|intermediate|progress) (updates|messages|output|status|notes)|(stay|remain|work) silent(ly)? until"
I38_ERE="${I38_ERE}|(don('|’)?t|do not|never) (send|give|post|write) (any )?(interim|intermediate|progress) (updates|messages|notes|status)"
I8_A_ERE="double[- ]check|${WB_L}re[- ]?verif|final verification step|(sub)?agent to verify|have (a |an )?(sub)?agent verify|verifier (sub)?agent|verify your (own )?work"
I8_B_ERE="be conservative|(only report|report only) (the )?(high|critical)|(don('|’)?t|do not) nitpick"
I8_C_ERE="(do not|don('|’)?t) (think|reason)|without thinking|skip the reasoning"
I8_F_ERE="think (very |really )?(carefully|hard|harder|deeply|thoroughly|step[- ]by[- ]step)|${WB_L}ultrathink${WB_R}"
I8_G_DONE="(it('|’)?s |you('|’)?re |everything is |the (task|work) is )?(done|finished|complete)${WB_R}"
I8_G_ERE="(keep going|keep working|continue|loop) until ${I8_G_DONE}|keep going( no matter what|[.!])|(don('|’)?t|do not|never) (be lazy|give up)"
I23_ERE="context (is |gets |getting |grows )?(heavy|tight|saturated|exhausted)|heavy context"
I23_ERE="${I23_ERE}|(running|runs|run) (out of|low on) context|low on context"
I23_ERE="${I23_ERE}|remaining[- ](context|window|tokens)|context[- ](budget|percentage|occupancy|countdown)|token[- ](budget|countdown)"
I23_ERE="${I23_ERE}|(check|checking|watch|watching|monitor|monitoring) (the |your )?/context|/context output"
I23_ERE="${I23_ERE}|(final|last) (third|quarter|half) of (the|your|its) window|window position"
I23_ERE="${I23_ERE}|(nearing|approaching) (the )?(context|token)[- ](limit|cap|budget|window)"
I27_EFFORT_ERE="(lower|reduc|decreas|dropp?)(e|ed|es|ing|s)? (the |your )?effort" # spellchecker:disable-line
I27_BREVITY_ERE="${WB_L}short|${WB_L}brief|${WB_L}concise|${WB_L}terse|${WB_L}length|verbos|${WB_L}wordy"
I28_A_ERE="CRITICAL:|IMPORTANT:|(You|you) MUST|MANDATORY|ALWAYS use|NEVER skip"
I28_B_ERE="${WB_L}default to (using|running|calling)${WB_R}|if in doubt,? use|${WB_L}always use${WB_R}|use even when"
I25_ERE="${WB_L}temperature${WB_R}|${WB_L}top_p${WB_R}|${WB_L}top_k${WB_R}"
I40_REF_ERE="(^|[^[:alnum:]_&/.#-])#[0-9]+([^[:alnum:]_]|\$)|${WB_L}(pr|pull request)s? #?[0-9]+${WB_R}"
I40_ASOF_ERE="as[- ]of[^0-9]{0,24}[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
I40_RECHECK_ERE="${WB_L}re-?check"

files=()
for file in "$@"; do
  [[ -f "$file" ]] && files+=("$file")
done

chunk_start=()
chunk_len=()
start=0
len=0
size=0
for ((i = 0; i < ${#files[@]}; i++)); do
  n=$((${#files[i]} + 3))
  if ((len > 0 && size + n > 24000)); then
    chunk_start+=("$start")
    chunk_len+=("$len")
    start=$i
    len=0
    size=0
  fi
  len=$((len + 1))
  size=$((size + n))
done
if ((len > 0)); then
  chunk_start+=("$start")
  chunk_len+=("$len")
fi

run_family() {
  local id="$1" flags="$2" ere="$3" c
  printf '\001%s\n' "$id"
  for ((c = 0; c < ${#chunk_start[@]}; c++)); do
    grep "$flags" --null -e "$ere" -- "${files[@]:chunk_start[c]:chunk_len[c]}" 2>/dev/null
  done
}

run_i40() {
  local c f agents
  printf '\001I40\n'
  for ((c = 0; c < ${#chunk_start[@]}; c++)); do
    agents=()
    for f in "${files[@]:chunk_start[c]:chunk_len[c]}"; do
      [[ "$f" =~ (^|[/\\])agents[/\\][^/\\]*\.md$ ]] && agents+=("$f")
    done
    [[ ${#agents[@]} -gt 0 ]] || continue
    LC_ALL=C awk -v ref="$I40_REF_ERE" -v asof="$I40_ASOF_ERE" \
      -v recheck="$I40_RECHECK_ERE" -f "$SCRIPT_DIR/agent-reference-scan.awk" -- "${agents[@]}" 2>/dev/null
  done
}

run_i6() {
  local file
  printf '\001I6\n'
  for file in "${files[@]}"; do
    LC_ALL=C awk \
      -v cue="^(${I6_CUE_ALT})_*([^[:alnum:]_]|\$)" \
      -v anycue="${WB_L}(${I6_CUE_ALT})${WB_R}" \
      -v paracue="(^|[^[:alnum:]_])_*(${I6_CUE_ALT})_*([^[:alnum:]_]|\$)" \
      -v paired="$I6_PAIRED_ERE" \
      -v rationale="$RATIONALE_ERE" \
      -v stopwords="$I6_CLAUSE_STOPWORDS" \
      -v transparent="$I6_CLAUSE_TRANSPARENT" -f "$SCRIPT_DIR/clause-scan.awk" -- "$file"
  done
}

i6_summary() {
  awk '
    substr($0, 1, 1) == "\004" { raw += substr($0, 2); next }
    index($0, "\003") { surv++ }
    END { printf "I6 raw=%d surviving=%d\n", raw + 0, surv + 0 }
  '
}

if [[ ${#files[@]} -eq 0 ]]; then
  case "$mode" in
    count) printf '0\n' ;;
    i6-counts) printf 'I6 raw=0 surviving=0\n' ;;
    *) printf 'No instruction candidates found.\n' ;;
  esac
  exit 0
fi

if [[ "$mode" == "i6-counts" ]]; then
  run_i6 | i6_summary
  exit 0
fi

{
  printf '\002%s\n' "${files[@]}"
  run_i6
  run_family I10 -nHiE "$I10_ERE"
  run_family I23 -nHiE "$I23_ERE"
  run_family I8-a -nHiE "$I8_A_ERE"
  run_family I8-b -nHiE "$I8_B_ERE"
  run_family I8-c -nHiE "$I8_C_ERE"
  run_family I8-f -nHiE "$I8_F_ERE"
  run_family I8-g -nHiE "$I8_G_ERE"
  run_family I27 -nHiE "$I27_EFFORT_ERE"
  run_family I28-a -nHE "$I28_A_ERE"
  run_family I28-b -nHiE "$I28_B_ERE"
  run_family I25 -nHiE "$I25_ERE"
  run_family I38 -nHiE "$I38_ERE"
  run_i40
} | tr '\000' '\003' | awk -v mode="$mode" -v body_only="$body_only" \
  -v brevity="$I27_BREVITY_ERE" -f "$SCRIPT_DIR/instruction-source.awk" -f "$SCRIPT_DIR/instruction-scan.awk"
exit 0
