#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'TXT'
Bare-code gate for a drafted /planning:interview round: flags each ledger id used with no name, and each term first used with none.

Usage: bash check-round-codes.sh --ledger <interview-checklist.md> [--pacing round|single] [--cap <n>] <round.md>
  --ledger  the interview ledger the codes and terms are read from
  --pacing  the round's question pacing (default round)
  --cap     the most questions the round may hold (the resolved questions_per_round, 1 or more)
  --help    print this help

Exit 0 no bare code and no structure failure; 1 at least one; 2 usage error, a missing or unreadable file, or an unterminated fence.

A person reading a round has none of the session's legend. A ledger id
(Q14, C3, F2, S1) or a session-shorthand term shown with nothing beside it
makes them ask what it means before they can answer. This gate reads the
ledger for every code and term, then flags each use of a ledger id, and the
first use in a question block of a term, that carries no name.

  code            a ledger row id (`- Q<N> |`, `- C<N> |`, `- F<N> |`,
                  `- S<N> |`), a `Q<N>` that opens a question in the round,
                  or a term in the ledger's `**Session shorthand:**` list
                  (`- <term>: <definition>`; matched case-insensitively,
                  with a plural `s` allowed)
  question block  the lines from one `Q<N>` question line (any leading
                  marker or markup, then `Q<N>` and `:`, `.`, `)` or
                  ` (<topic>):`) to the next; the lines before the first
                  are a block too
  named           the use is followed by `:`, `(`, `,`, ` - ` or a dash and
                  a word that is not itself a code nor, after a comma, a
                  connective such as `so` or `and` (`C3: scoped change`,
                  `question Q14, retry budget`, `lane (one builder
                  session)`), or sits in parentheses after words
                  (`scoped change (C3)`). A question's own `Q<N>` is named
                  by that question, anywhere in its block. `Checked against:
                  C1, C3` is bare twice, and so is a later `your answers to
                  Q3 and Q4`; a term's later uses in the same block are not
                  checked
  scenario id     a scenario walk's `S<N>` qualified by its question
                  (`Q17.S1`) is not a ledger code and is skipped; a line
                  opened by a bare `S<N>:` whose `S<N>` is a sweep row is
                  bare, since a reader cannot tell the scenario from the row

Lines inside fenced code blocks are ignored, in the ledger and the round; a
fence left open exits 2.

Output (stdout, greppable): one `bare=<round line>:<code>` line per bare
code, then a closing `codes=<n> bare=<n> status=<ok|fail>` line. On exit 1,
one `fix=<kind>: <what to change>` line follows per failure kind printed
(`missing` and `preview` keyed with their sub-kind, as `missing:scope-check`).

Structure checks run beside the bare-code check:

  answer line     each question block holds exactly one `My recommendation:`,
                  `Withheld:`, `Discovery:`, `No recommendation:` or (the
                  product action) `Strong answer:` line
  answer settles  a `No recommendation:` line is followed in its question by
                  a `Your answer settles:` line; else it prints
                  `missing=<no-recommendation line>:answer-settles`
  scope check     the lines before the first question hold exactly one
                  `Scope check:` line
  question cap    with `--cap <n>`, a round of more than n questions prints
                  `over-cap=<count>`
  ledger terms    each term in the ledger's `## Terminology matrix` table
                  (first column) or defined in another question's `Context:`
                  that a question uses is also defined in that question's own
                  Context (from its `Context:` line to its answer line): a
                  use there that opens its line, after an optional article
                  or possessive, or is followed by `:`, ` is `, ` are `,
                  ` means `, `, a` or a `(a`, `(the` or `("` parenthetical;
                  a use with no such Context definition prints
                  `undefined=<question line>:<term>`. Another question's
                  Context defines a term with `<term>: ...`, a line-opening
                  `<term> means` or `A <term> is`, or mid-line after an
                  article or possessive: `<term> is a|an|the`,
                  `<term> (a|an|the` or `<term>, a|an` (not after a
                  preposition), where the term is one to three lower-case
                  words with no stop word, no header label word
                  (`default`, `problem`) and no generic last word (`line`,
                  `issue`, `step`), or one backticked span
  why cost        a `Why:` line (a `- Why:` bullet included) under a
                  `My recommendation:` line, before `Alternatives:`, states
                  the recommendation's cost with `cost`, `costs`, `costly`,
                  `price`, `expensive`, `overhead`, `trade-off`, `downside`,
                  `drawback`, `at the expense of`, `gives up`, `but`,
                  `though`, `however` or `slower` outside inline code and
                  parentheses, or a `Costs:` line (older rounds) sits there
                  too; else it prints `missing=<why line>:why-cost`
  basis and flip  each `My recommendation:` question carries a checkable basis
                  (a file:line, URL, user-stated fact, session tool check with
                  what it showed, or a sourced Context reference — never bare
                  `judgment`, a vague check such as `I checked` or `nothing
                  relevant`, a self-reference like `as established in Q2
                  above`, or a `(judgment)` Context line), failing with
                  `basis=<line>:missing` or `basis=<line>:uncheckable`; a
                  `Flips if:` or `Would change if:` line names a confirmable
                  condition (`flips-if=<line>:uncheckable`), and a Context
                  line naming an open/unknown fact on a recommended question
                  requires one (`missing=<line>:flips-if`)
  header          a header line shaped like a label (up to four words, then
                  `:`) other than `Scope check:`, `Open:`,
                  `Next round:` (`Next round (over the cap of N):` too),
                  `Later:` and `Term:` prints `extra=<line>:header`, so a
                  `Held:` or `Settled by evidence:` line fails
  single header   with `--pacing single`, the header holds only the round
                  title (`Round <N>`, as a heading or not), one restate line
                  as the first non-blank line after it, and those allowed
                  label lines; any other line prints
                  `extra=<line>:single-header`. Each `Later:` topic must not
                  match another question title in the round or open in the
                  ledger (`preview=<line>:later:<Qid>`), and a shown
                  question's `Context:` or `Alternatives:` line must not
                  preview another question's title
                  (`preview=<line>:overlap:<Qid>`)

A list item (`- Q4: ...`, `1. Q4: ...`) never opens a question.

A label may follow a marker (any run of characters outside printable ASCII,
such as an emoji) and sit in bold; round.py show reads labels the same way.
Each failure prints `missing=<line>:<what>` (`recommendation` or
`single-recommendation` at the question line, `scope-check` or
`single-scope-check` at line 1, `flips-if` at the recommendation line,
`why-cost` at the `Why:` line), and
the closing line gains ` structure=<n>`, which also counts the `undefined=`,
`extra=`, `over-cap=`, `emphasis=`, `preview=`, `basis=` and `flips-if=`
lines.

Emphasis prints `emphasis=<line>` and fails the round: bold outside a
question line and an answer line, italics (`*x*`, `_x_`) and `~~`, inline
code skipped.

Self-checks need judgment, so they print a `check=<line>:<name>` line and
never change the exit code:

  own-context-terms  at each question after the first
  flips-if-fact      at each `Flips if:` line, a `- Flips if:` bullet included
  existing-control   at each `My recommendation:` line
  single-pacing      at line 1, with `--pacing single`
  today-line         at each `My recommendation:` question with a `Context:`
                     block whose Context holds none of `today`, `currently`,
                     `at present`, `as it stands`, `right now`, `already`,
                     `existing`, `exist(s)`, `there is no`, `has no`, `have no`
                     or `nothing`, other than one asking what a term means or
                     to agree a term
TXT
}

die() {
  echo "error: $1" >&2
  exit 2
}

ledger=""
round=""
pacing="round"
cap=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --ledger)
      [[ $# -ge 2 && -n "$2" ]] || die "--ledger needs a value"
      ledger="$2"
      shift 2
      ;;
    --pacing)
      [[ $# -ge 2 && ("$2" == round || "$2" == single) ]] || die "--pacing needs round or single"
      pacing="$2"
      shift 2
      ;;
    --cap)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "--cap needs a whole number, 1 or more"
      cap="$2"
      shift 2
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$round" ]] || die "exactly one round file is expected"
      round="$1"
      shift
      ;;
  esac
done

[[ -n "$ledger" ]] || die "--ledger is required (see --help)"
[[ -n "$round" ]] || die "a round file is required (see --help)"
for f in "$ledger" "$round"; do
  [[ -f "$f" ]] || die "not a file: $f"
  [[ -r "$f" ]] || die "not readable: $f"
done
[[ "$ledger" != "$round" ]] || die "the round file and the ledger are the same file"

script_dir="$(dirname "${BASH_SOURCE[0]}")"
round_codes="$script_dir/round-codes"

fix_hint() {
  case "$1" in
    bare) echo "give each listed code its name beside it (\`C3: scoped change\`)" ;;
    missing:scope-check) echo "add the header's one \`Scope check:\` line as round.sh printed it" ;;
    missing:single-scope-check) echo "keep one \`Scope check:\` line in the header and drop the rest" ;;
    missing:recommendation) echo "give the question its one answer line (\`My recommendation:\`, \`Withheld:\` or \`No recommendation:\`)" ;;
    missing:single-recommendation) echo "keep one answer line in the question and drop the rest" ;;
    missing:answer-settles) echo "add the \`Your answer settles:\` line after \`No recommendation:\`" ;;
    missing:flips-if) echo "add a \`Flips if:\` line naming the open fact its Context names" ;;
    missing:why-cost) echo "say what the recommended answer costs in its \`Why:\` line (question-shape.md \"The shape\")" ;;
    undefined) echo "define the term in that question's own Context, even when another question defines it; \`check-round-codes.sh --help\`, \"ledger terms\", lists the definition shapes that count" ;;
    extra) echo "move the line out of the header, which holds only the round title, round 1's Problem line, Scope check, Open, Next round, Later and Term lines (under single pacing, one restate line after the title too)" ;;
    over-cap) echo "move the questions past the cap to the next round and name them on the \`Next round\` line" ;;
    emphasis) echo "keep bold only on the title and answer lines; drop italics and strikethrough" ;;
    preview:later) echo "drop that topic from \`Later:\`: it is another question of this round or open in the ledger" ;;
    preview:overlap) echo "reword the line to this question's decision alone" ;;
    basis) echo "cite a sourced fact for the deciding step (a file:line, URL, the user's words, a tool check with what it showed, or a sourced Context line); else research it or ask the question withheld" ;;
    flips-if) echo "make the \`Flips if:\` line name a fact the user can confirm" ;;
    *) echo "see --help" ;;
  esac
}

out="$(LC_ALL=C awk -f "$script_dir/lib/fence.awk" \
  -f "$round_codes/labels.awk" -f "$round_codes/codes.awk" -f "$round_codes/terms.awk" \
  -f "$round_codes/question-overlap.awk" -f "$round_codes/basis.awk" -f "$round_codes/grade.awk" \
  ledger_file="$ledger" pacing="$pacing" cap="$cap" "$ledger" pass=1 "$round" pass=2 "$round")"
status=$?
[[ -z "$out" ]] || printf '%s\n' "$out"
if [[ $status -eq 1 ]]; then
  printf '%s\n' "$out" |
    sed -n -E 's/^(bare|undefined|extra|over-cap|emphasis|basis|flips-if)=.*/\1/p; s/^missing=[0-9]+:([a-z-]+)$/missing:\1/p; s/^preview=[0-9]+:([a-z]+):.*/preview:\1/p' |
    awk '!seen[$0]++' |
    while IFS= read -r kind; do
      printf 'fix=%s: %s\n' "$kind" "$(fix_hint "$kind")"
    done
fi
case $status in
  0 | 1) exit "$status" ;;
  4) die "unterminated fenced block (every line after it is hidden; close the fence)" ;;
  *) die "could not grade: $round" ;;
esac
