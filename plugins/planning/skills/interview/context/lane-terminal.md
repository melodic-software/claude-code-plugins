# Inline lane

The surface registry routes here when it resolves the terminal: rounds asked in this conversation.
Read it before round 1, with [`question-shape.md`](question-shape.md). `<plugin-root>` is the
placeholder SKILL.md "Spoke paths" defines; each setting is the value SKILL.md "Settings" resolved.

**Question surface: inline prose by default.** Each round is one numbered set of question blocks,
the recommendation, its reasoning and the probe readable together. `AskUserQuestion` cards only when
`use_ask_user_question` is `true`, and only for a round of mutually independent simple selections or
binary confirms that fits one call ([per-call limit](https://code.claude.com/docs/en/agent-sdk/user-input#limitations)).
Use prose when the round is over that limit, a question depends on another, needs more than a pick,
needs its basis argued, cites a constraint, or carries `Commits you to:`. When in doubt, prose.

**The round header.** Under `Round <N>`, in this order, each only when it has something to say:
`Scope check:` (always, as `round.sh` printed it); `Open:`, each question held for a running lookup
in plain words with what it waits on (`Open: the alert threshold, waiting on the principle map`);
`Next round (over the cap of <n>):`, the ready questions the cap left out (never under `single`);
`Later:`, the questions not ready yet (`Later: interface shape, test plan, migration order`). The
round file holds the last two as its held-back block, `~~~held-back` fencing a JSON list of
`{"title", "waits"}` (`waits` `next` or `later`; `[]` when none), which `round.sh show` prints as
the two lines; a title is the one the question is later asked under. These lines name topics, never
`Q<N>` ids, and a topic leaves once asked or made moot. The header restates no earlier decision and
holds no other label line (`Held:` and `Settled by evidence:` fail the check). A held question the
reply does not address is restated by `Open:`, not a separate drift line.

**Pacing.** `single` sends one question per message, each carrying the header (its `Scope check:`
from `round.sh`, no `Next round` line, a `Later:` naming only topics outside this round) and that
question's block from the `show` output. Never name, count or preview the round's other questions,
in the header, above the round or in an alternative. It is still one round: one number, one
`round-<N>.md`. Register each question in the message that asks it and recompute the ready questions
after each answer. A round fired from inside another workflow's phase ignores `single`.

**Rounds fire at phase boundaries.** Reached from inside another workflow's phase, emit the whole
open set where the caller hands over, not partway through its phase; a mid-phase blocking question
states its justification in one line ([`loop.md`](loop.md) "Where a round may fire").

**Write, check, register, send.** For each round:

1. Write the drafted round to `<memory_dir>/<topic-slug>/round-<N>.md` (one kept file per round;
   `/planning:audit-answers` reads it). Read each recommendation's reason against its Context: a
   fact no Context line sources, or a deciding step resting only on `judgment`, is researched to a
   source or the question goes out withheld.
2. `bash "<plugin-root>/surface/round.sh" fmt --ledger <memory_dir>/<topic-slug>/interview-checklist.md --round <N> <memory_dir>/<topic-slug>/round-<N>.md`
   (add `--pacing single` under single pacing): it fixes what a script can decide and prints one
   `fixed=` line each.
3. `bash "<plugin-root>/scripts/check-round-codes.sh" --ledger <memory_dir>/<topic-slug>/interview-checklist.md --cap <questions_per_round> <memory_dir>/<topic-slug>/round-<N>.md`
   (`--pacing single` before the file when paced so). Exit 1 prints each failure with a `fix=` line
   saying what to change; fix each, save, rerun until it passes. Each `check=<line>:<name>` is a
   self-check that never fails the round: answer it against the round and fix a no
   (`own-context-terms`: does this question's own Context define every term it relies on, as
   [`question-shape.md`](question-shape.md) "Read each question alone" lists them?
   `flips-if-fact`: does `Flips if:` name a fact the user can confirm? `existing-control`: is the
   existing control covering this answer's added mechanism named, and the mechanism dropped when it
   does? `single-pacing`: does the message name, count or preview no other question of the round?).
   Exit 2, or no Bash, is named in one line and the round still goes out.
4. `bash "<plugin-root>/surface/round.sh" register --ledger <memory_dir>/<topic-slug>/interview-checklist.md --round <N> <memory_dir>/<topic-slug>/round-<N>.md`
   writes one `open` row per new question, commitment part and decided line before any reply
   (under `single`, per message); it skips a re-asked one. Never edit a row by hand.
5. Send `bash "<plugin-root>/surface/round.sh" show --level "<question_detail>" --links "<citation_links>" <memory_dir>/<topic-slug>/round-<N>.md`, pasted verbatim, as the last
   message of the turn: in the first decision round with a criterion known, the unnumbered coverage
   prompt ([`coverage-prompt.md`](coverage-prompt.md)), then the note that the user may answer in
   any order, then one closing probe as
   its last line, "Is there something else that would change these recommendations?" ("something
   else", never "anything else"). Call no tool after it, and wait for the answers before computing
   the next round.

**Detail levels.** The round file always holds the full block (`Origin:`, `Basis:`,
`Checked against:`, the `Source:` quote). `full` prints every line; `standard` drops `Origin:`,
`Basis:`, `Checked against:` and the `Source:` quote's body (its link stays) and puts each
alternative on one line; `lightning` prints condensed entries ([`lightning.md`](lightning.md)).
`--links` prints each ending `(path:line)` label in the `citation_links` form (`plain` `file.md:48`,
`vscode` or `file` links). No level hides the recommendation with its `Why:` and `Evidence:`, a
reused literal, `Withheld:`, `No recommendation:`, `Your answer settles:`, `Departs from:`,
`Flips if:` or a `Commits you to:` part. "The whole question layout" means a block printed at the
resolved level. "more `Q<N>`" prints that question's full block; "full round" prints `--level full`.
With no Bash, print the `standard` block yourself.

**A correction re-sends one question.** A correction that changes a question already shown re-sends that question alone, in full,
with `(changed)` after its title and the note above it; the rest of the round is not re-sent. The
other questions get at most one plain line ("Q4, Q5 and Q7 stand as asked."), never a title,
recommendation or bold label; any other note, such as the correction's effect on another question,
waits for the top of the next round.

**Emoji anchors.** `use_emoji_question_markers` (default on) prefixes the title with `❓` and the
recommendation with `➡️`; off, or when the user objects to emoji, the plain shape, and the page
start then passes `--emoji-markers false`.
