# Interview loop: register, stop condition, and Brief

Companion to [`loop.md`](loop.md) (Step 1, ledger claim, engineering defaults, Step 1.5) and [`loop-decision-tree.md`](loop-decision-tree.md) (Step 2 decision tree, rounds, self-answer gate, constraint ledger, inline and page round formats).

## The open-question register

A question that was asked, went unanswered across a reply about something else, and was never re-surfaced is not an ergonomics problem. It is the skill reporting a locked contract over an input it had itself identified as consequential. The register is the durable record that makes that failure visible; it lives as the `## Open-question register` section of the topic's one ledger (`<memory_dir>/<topic-slug>/interview-checklist.md`), never a second file.

### Write at ask-time, not at answer-time

**The moment a round is asked, before any reply arrives, write one row per question at `open`.** This is the rule the register rests on and the reason it is worth anything: registering is a byproduct of *asking*, so an unanswered question is on disk whether or not the conversation ever returns to it. A register written when answers land can only record questions that were answered, which is precisely the set that never needed recording.

The register tracks the *asking*; the Brief draft tracks the answers, on the schedule Step 2 item 5 sets per mode.

**The acceptance-criteria coverage prompt is the one thing asked that gets no row at ask-time**, even inside a round, while every real question in that round is written at `open` exactly as this rule requires ([`coverage-prompt.md`](coverage-prompt.md)).

Because the register must exist before the first reply, a session that asks any round emits the ledger. SKILL.md "Emit checklist" creates it with `round.sh init`.

**Only a question put to the user takes a `Q<N>`, except an attended `ask_when: stop-list` Decided row (which takes a `Q<N>` answered register row per "Unattended path" item 2 below).** A fact the self-answer step finds, an evidence-settled single-option decision and a prior owner ruling are `F<N>` lines ([`loop-decision-tree.md`](loop-decision-tree.md) "Self-answer gate"); a held question takes its id in the round that asks it, never while it waits; an assumption-sweep item keeps its `S<N>` in `## Assumption sweep` and takes a `Q<N>` only when it becomes a question ([`assumption-sweep.md`](assumption-sweep.md) "Disposition").

**A run that asks nothing writes no register, but a run that fails to resolve cleanly does, whichever action it was.** `auto` routing to synthesize-directly with no open decision asks nothing; that is an ordinary outcome, not an edge case, and it is not exempt for being that action. `lock` always writes its problem row, so it always writes a register. `lock`'s stop-on-gap rule and the unattended ladder both produce questions the run could not resolve, and a question outside the register is a question outside the gate. So: a gap surfaced mid-synthesis is registered `open` when it goes to the user, and a genuine user decision reached with nobody to answer is registered `blocked`. The register exists whenever there is something unresolved to record, in every mode.

```text
- Q1 | answered | round 1 | Who can write comments? | enrolled + instructor + admin
- Q2 | open | round 1 | What content format? |
- Q3 | blocked | round 2 | Retention window? | named blocker: no interactive user
```

Fields: `Q<N> | status | round | question | resolution`; `question` is the question's title line as shown, without its markers. Statuses:

| Status | Means | Terminal? |
|---|---|---|
| `open` | asked, not yet resolved | no, it blocks the contract |
| `discussing` | the user asked to talk it through before answering; it is asked again, with the recommendation revised old → new → why, once the discussion ends | no, it blocks the gate like `open` |
| `answered` | the user answered it, an attended `ask_when: stop-list` decision was decided from evidence (`decided-by: agent`), or a quoted prior owner ruling settled a sweep item (`answered-from-decision:`); the answer is in the resolution field | yes |
| `deferred` | deferred-fully; recorded in the Brief's `### Deferred questions` | yes |
| `withdrawn` | the tree changed and the question no longer applies; say what pruned it | yes |
| `blocked` | no answer is reachable (see "Unattended path"); a named blocker in the Brief | yes |
| `superseded-by-plan` | a `/planning:plan` change after the Brief displaced the user's answer; resolution reads `plan proposes: <new>; was: <old>` | no, it blocks the gate like `open` |

**Superseded by plan.** `/planning:plan` moves an `answered` row here when a plan change made after the Brief (a reviewer fix, a research update, a stress-test mitigation) replaces the user's answer. The plan's approval request lists each such row, so one "approve" reconfirms every row it listed; a reply naming a row reconfirms or rejects that row alone. Reconfirm: `answered` with `proposal:: <new>; was:: <old>; answer:: accepted: <new>`, each value escaped as the exporter escapes it (a literal `;`, `\` or `|`; see [Ledger resolution grammar](../../../surface/README.md#ledger-resolution-grammar)). Reject: the row returns to its original `answered` text and the plan drops the change. This is neither the page's `supersededBy` (a question replaced by a newer one, exported as `withdrawn`) nor the superseded recommendation of "Out-of-band drift" (an interview recommendation replaced before the user answered).

`Q<N>` matches the terminal numbering, runs continuously across rounds, and never has an undeclared gap. Every new id comes from `round.sh next-id` ([`question-shape.md`](question-shape.md) "Ids and the scope check"), so no id is reused, no gap is filled and no row is renumbered. A `- gap | Q<a>-Q<b> | <why>` line in this section declares ids that intentionally have no row (written by hand for a legacy ledger or a shared session whose ids ran ahead, or by `export-ledger` for ids never assigned); any other gap means a row was dropped after it was written, and the gate refuses to grade a register with one.

**Register tags.** A resolution may end in a tail of tags, after the answer and before any `stale::`, each set off by a semicolon and a space, in this order: `kind:: discovery` on a discovery question (a row without it is a decision question); `problem:: P<n>`, the `## Problems` row the question serves ([`question-shape.md`](question-shape.md) "Problems"); `depends:: Q<a>, Q<b>`, the earlier questions its framing or options rest on, written when it is registered so a reopen can find it; `reopened:: round <N>` and `recheck:: Q<a>`, which `round.sh reopen` writes ([`lookups.md`](lookups.md) "A returned fact that contradicts an answer"); and `topic:: <plain words>`, the topic its title names, which the confirmation recap groups the summary by. Every row carries `topic::`, written when it is registered. A row with no answer yet starts its tail at once: `- Q2 | open | round 1 | Who is this for? | kind:: discovery; topic:: users`. The ledger's `## Problems` section holds `- P<n> | <one-line problem> | proposed|agreed`, and its `## Reopened answers` section holds what `reopen` moved; neither is a register row.

**Write each row in the shape the gate grades.** In the terminal lane, `round.sh register` writes each row this way and `round.sh answer` keeps its round field and tags ([`lane-terminal.md`](lane-terminal.md) "Write, check, register, send" and [`replies.md`](replies.md) "Record each reply through the register"), so the gate passes without a repair:

- The round field reads `round <N>` and nothing else, `<N>` being the round in which the row was first written. Asking the question again (unanswered from last round, after a discussion, after a correction) leaves the field as it is. `--procedure` fails any other text in the field, apart from the page export's `round <N> (added in round <M>)`, and needs a row in every round from 1 to the highest round a row names.
- A round that only re-asks earlier rows writes no row, so it takes no new round number: write its draft below the round it follows, in that round's `round-<N>.md`. The next round that writes a new row takes the number after the highest round a row names.
- Append each new row at the end of the register, a late commitment row and a sweep item's row included ([`loop-decision-tree.md`](loop-decision-tree.md) "Commitment rows written after later ids exist"); never insert one between existing rows. A row whose `Q<N>` is lower than the row above it makes the register ungradeable (exit 2) with or without `--procedure`.

**Free-text flag, a resolution-field convention.** When a reply resolves its question but arrives as free text rather than a pick from the authored options, whether through the escape hatch, a complete answer in the user's own words, or an explicit "you pick" (which resolves to the recommendation), lead the resolution field with `free-text:` before the answer. Downstream passes (answer audits, plan formulation) treat flagged rows as deserving scrutiny rather than as settled picks: a free-text answer is where a misread lands silently. The flag never launders a non-answer into `answered`: a partial or non-resolving reply keeps its row `open` under the drift check below, exactly as if the reply had changed the subject. This lives inside the free-form resolution field; `check-open-questions.sh` grades statuses, not resolutions, so the flag is invisible to the gate and downstream passes read it from the row text.

**Commitment rows.** A recommendation's `Commits you to:` parts ([`question-shape.md`](question-shape.md) "The shape") are rows of their own, written `open` at ask-time and numbered after their headline, so the ids stay contiguous and the gate grades each one. The question field names the headline: `- Q6 | open | round 2 | (part of Q5) token scope for the review step |`. An explicit acceptance of the headline resolves each to `answered` with `accepted via Q5: <value>`; choosing an alternative or rejecting the headline sets each to `withdrawn` with `pruned by Q5 = <answer>`. The read-only decision table gives each part its own row number. Unattended, each part takes the ladder on its own: a codebase-resolvable headline does not make its parts resolvable, and a part that is the user's decision is `blocked` like any other row.

**Commitment parts on the page.** On the page surface a recommendation's parts are the question's `commits` entries ([`surface-verification.md`](surface-verification.md) R1 and R3), never rows of their own: `export-ledger` rewrites the register one row per page question at wrap-up. The page is stricter than the terminal rule: accepting the headline confirms only the parts the user ticks, and an accepted or hedged row with an unticked part exports `open`, so the register gate holds it until each part is ticked or the decision changes. An alternative or an `own` answer replaces the recommendation and withdraws the parts, so they do not reach the Brief, ticked or not; a defer's open row covers them. An accept's and a hedged row's unticked parts reach the Brief as named risks through `export-brief`. When an `own` answer keeps a part, write that part into the answer's resolution, which the Brief carries. On its own, a terminal answer mirrored with `record-terminal` ticks none: after the user confirms parts in the terminal, tick them with a `confirm-commitments` op rather than leaving them unconfirmed. Commitment rows from earlier terminal rounds become page questions of their own under `import-ledger`: resolve or withdraw each by hand when its headline is answered. When the page degrades to the terminal, register each `commits` entry of a still-open question as a commitment row before the next round.

**Hedged flag.** A hedged reply ([`replies.md`](replies.md) "A hedged reply resolves only the headline") resolves at most its headline, which resolves to `answered` with `hedged: <answer>`; its commitment rows stay `open` under the drift check. Downstream passes treat a row carrying `hedged:` with the same scrutiny as a `free-text:` one. On the page, mirror a hedged terminal reply with `record-terminal` as `hedged`, the condition in `text`, never as `accept`, which records accept-all; it exports as `hedged: <answer>` with the condition in `note::`, and a legacy `free-text: hedged: <answer>` row still imports as `own`. A hedged "Own answer" typed on the page gets the same echo on its wake and exports as plain `free-text: <answer>`. The Step 3 confirmation restate lists every row carrying `hedged:`, and every `free-text:` row whose answer is hedged, for explicit confirmation.

### Drift check: a reply that does not answer is not an answer

**After every user reply, before doing anything else, check the reply against the register's `open` and `discussing` rows.** Any row the reply did not address keeps its status (an `open` row stays `open`, a `discussing` row stays `discussing` and is restated as still under discussion), and you restate it at the top of your next response, even when the reply changed the subject entirely, even when you are mid-answer to something else, and even when the reply reads as agreement. Conversational drift is never consent, and the user changing the subject is ordinary conversation, not a defect on their side.

The register, not the transcript, is the authority here. After a compaction the question may no longer be in context at all; the row still is.

Two shapes of restate, both one line: *"Still open: Q3 (content format)"* when the reply simply moved on, and *"Q3 is still open; your answer covered Q4"* when the reply addressed a different registered question. Cost is a line when the question was answered anyway; the alternative is the entire failure.

**Read back an answer that departs from the recommendation.** In the same check, an answer that departs from the recommendation, or that arrives dictated or unclear, is restated in your own words, one line per question, naming each interpretation you made (a misheard term, such as "fee chair flag" taken as "feature flag"), and its row stays `open` until the user confirms or corrects that restatement. An answer that accepts the recommendation, dictated or not, needs no read-back and resolves at once, and a hedged reply follows "Hedged flag" instead. This rule holds in every lane; R-D in [`surface-verification.md`](surface-verification.md) adds only how the page shows the read-back and takes the confirmation. Eval evidence: `interview-readback-dictated-answer`.

**Discussing.** A reply that asks to talk a question through ("let's discuss Q3", "can we go over Q3 first") is not an answer and not drift: move that row from `open` to `discussing` at once, before the discussion, so the register shows a discussion under way and a compaction cannot lose it. When the discussion ends, ask the question again in the whole question layout, the recommendation revised old → new → why (or stated unchanged, with why). Only an answer to that question moves the row on, to `answered` or another terminal status; a discussion that wanders off leaves it `discussing`, restated as *"Q3 is still under discussion"*. The gate holds a `discussing` row like an `open` one. `discussing` is a terminal-lane status: the page has no such state and syncs the ledger from page state, so on `surface=page` a question under discussion keeps its `open` row and the discussion is tracked on the page. Before a ledger is loaded into the page (start or resume), set each `discussing` row back to `open`; it is asked again there.

`superseded-by-plan` rows get the same check and the same restate as `open` rows, with the proposed and displaced answers: *"Q11 still superseded by plan: plan proposes a rollback tag; was: redeploy previous artifact"*.

### Out-of-band drift: a return that lands before the reply

The drift check above fires on a user reply. A round can also be overtaken by output the user did not write: a dispatched sub-agent's return, a background task notification, an agent-team member's report, a Monitor firing, a permission prompt raised by a sub-agent. The list is open, because the test is *non-user content reaching the transcript while a round is open*, not membership of a named set. This is the ordinary consequence of the non-blocking dispatch rule ([`loop-decision-tree.md`](loop-decision-tree.md) "Self-answer gate" and "Incremental persistence + branch-out"), so it is expected traffic, never an anomaly.

**When such output lands, check it against the register's `open`, `discussing` and `superseded-by-plan` rows, and its `answered` rows, before continuing.** A `superseded-by-plan` row it touches is restated, never resolved by the return. A `discussing` row it touches stays `discussing`: a contradicted recommendation is restated as revised, and the discussion is never read as an answer. The trigger is relevance, not arrival. Four outcomes, and most returns take the first:

1. **It touches no open row.** Say so in one line and leave the round alone. The questions stand as asked.
2. **It contradicts a recommendation under a question already asked.** Restate that question, naming the superseded recommendation as superseded and giving the replacement its own basis. A recommendation the session has since disproved is worse than no recommendation, because the user is answering against it.
3. **It answers an open row from the environment.** Resolve it and state the answer; do not leave it standing as a question. "Facts are yours; decisions are the user's" does not stop applying because the fact arrived late.
4. **It contradicts an answered row.** Run `round.sh reopen` on that row, which reopens it under its own number and marks every row resting on it for recheck, and ask it first in the next round ([`lookups.md`](lookups.md) "A returned fact that contradicts an answer"). Never change the answer yourself.

**A waiting round is never re-sent.** While a round waits for the user's reply, a return that changes no question gets at most one line, and the questions stand as asked. A return that changes a question (outcome 2, 3 or 4, or a released held question) re-sends that question alone, in full (Context, recommendation with `Basis:`, alternatives), marked changed; the other questions are not shown again. A row still held for a pending result may be named in one line as waiting. After the user's reply, each question it left unanswered is asked again in full in the next round ([`replies.md`](replies.md) "Partial-round resolution"). This is the rule of `docs/contracts/async-round-presentation/README.md` in the marketplace, applied to interview rounds.

**This does not hold the round.** The scoped barrier stays exactly as it is ([`lookups.md`](lookups.md) "Held questions"): of the ready questions, those that need a pending result are held and the others are asked, and a question not yet ready keeps waiting on its unanswered input. Holding a round until every dispatch drains would trade this failure for a serialized interview.

**The floor is the next user reply.** Whether the harness gives you a turn when out-of-band output lands is not something to build correctness on. Acting the moment the output lands is the improvement, not the requirement.

**When a user reply and queued out-of-band output share a turn, process the queued output first.** Apply the four outcomes against the register as it stood before the reply, then apply the reply. If the queued output changed the recommendation under a question the reply just answered, revalidate that answer against the replacement; do not treat the row as settled on the superseded recommendation. Checking the reply first would mark the row `answered`, and the queued contradiction would then touch no open row, which is outcome 1 and the wrong one.

The rule is also surface-agnostic: it reads the register, so it does not care whether the round was asked as inline prose or through `AskUserQuestion`.

### Unattended path

`/planning:interview` can be reached with no human to answer, from a loop, a spawned worker, or another skill's chain. The caller knows whether a person is there to answer and the skill would only be guessing, so the trigger is **declared, never sniffed**: the caller says it is unattended, or the round has been emitted and the run has no user turn to wait for.

The ladder, in order:

1. **Facts stay facts.** Resolve from the environment exactly as always; this path changes nothing about the self-answer gate, except that a fact behind access the run lacks is `blocked` and named, never offered or waited on ([`loop-decision-tree.md`](loop-decision-tree.md) "Self-answer gate").
2. **Codebase-resolvable or unambiguous-conventional decisions** resolve as they would interactively. Record the row `answered` with the basis in the resolution field, marked `auto-resolved (unattended)`, and end its answer, before any tag tail, with `; decided-by: agent`; the confirmation recap gives each its own Decided line ([`confirm.md`](confirm.md) "The confirmation's parts, in order", part 3). The `auto-resolved (unattended)` marker belongs to this path only: an attended `ask_when: stop-list` row's resolution reads `<answer> (<fact>, <source>); decided-by: agent; topic:: <topic>`. `- Q4 | answered | round 2 | Retry ceiling? | auto-resolved (unattended): 3, the sender's current config value; decided-by: agent; topic:: retry ceiling`.
3. **A decision that is genuinely the user's**, with real tradeoffs and no codebase answer, is never assumed, because the user owns decisions. Record the row `blocked`, write the question into the Brief's `### Deferred questions` led by its `Q<N>` id and tagged **arbiter: USER-RESERVED**, and name it as a blocker in the run's output.
4. **Never idle-wait.** A run with nobody to answer stops on its blockers rather than holding the lane.
5. **The confirmation gate cannot be satisfied unattended.** Report the contract as unconfirmed with its blocker list; absence of objection is not confirmation.

**This preserves the auto-guard rather than carving an exception in it.** SKILL.md Step 1.5's guard forbids *silently* folding a user decision into the Brief as an assumption, because the failure it exists to prevent is the choice disappearing. A named blocker is the opposite: the choice is surfaced, attributed to the user, and blocks the Brief until they make it. The sibling `plugin-quality:audit` resolves its Step 4 lock decisions the same way: safe defaults resolve silently and are recorded; anything without a safe default becomes a named blocker.

**The acceptance-criteria coverage prompt is exempt from this ladder**: unattended it is skipped and reported unexamined, never a `blocked` row, a `### Deferred questions` entry or a blocker, and a decision genuinely the user's still takes rung 3 exactly as written ([`coverage-prompt.md`](coverage-prompt.md)).

**The problem confirmation takes rung 3.** Unattended, `### Problem` opens `- Status: unconfirmed`, and the confirmation, with any rethink-or-accept question, is a `blocked` row, **arbiter: USER-RESERVED**; the Brief still locks and the run names the blocker. A pre-confirmed item instead writes no status and an `answered` row citing the label, per [`problem-framing.md`](../../../context/problem-framing.md) "Pre-confirmed".

**An open discovery question takes rung 3.** Unattended, a row with `kind:: discovery` that is still `open` is `blocked`, written into the Brief's `### Deferred questions` led by its `Q<N>` id and tagged **arbiter: USER-RESERVED**, and named as a blocker: its answer is the user's alone, and no recommendation exists to resolve it with. A discovery item the request or a recorded Intent already answers is settled by the self-answer step and is not blocked.

**The quality bar takes rung 3 in either form.** Unattended, a quality-bar row still `open` is `blocked`, written into the Brief's `### Deferred questions` led by its `Q<N>` id and tagged **arbiter: USER-RESERVED**, and named as a blocker, even when the survey's evidence gave it a recommendation ([`question-shape.md`](question-shape.md) "Ask the quality bar in round 1"); that recommendation goes into the deferred question's text, and the row is never `auto-resolved (unattended)`. A bar the request states is settled and is not blocked.

**The instance question and the Finish line stop only for a human's call.** At these two steps, or wherever the run first finds it (`lock`'s problem restatement included), the run stops when the item contradicts a recorded Intent or Vision (the Goal lines of a confirmed Brief or PRD, or of the item itself) or raises a critical security issue. It exits the way rung 3 records a blocker: it writes the Brief with a `blocked` row, **arbiter: USER-RESERVED**, naming the reason, and the Goal line `- Finish line: not settled yet`; it runs neither the Step 4 lock nor the Step 4 gate; and its last line reads `Stopped: needs a human: <reason>`. Only these two classes write a `Stopped:` line; every other blocker keeps rung 3 and its own last line. An intent nobody recorded is no contradiction; it takes rung 3. Any other item skips the instance question ([`problem-framing.md`](../../../context/problem-framing.md) "Unattended") and its Goal reads `- Finish line: merged — checked by <check> via the pull request's checks (filled automatically: unattended)`, `<check>` being the resolved `unattended_finish_check` ([`config.md`](../../../reference/config.md)). Only an item that names a release or use in production as its outcome reads `- Finish line: not settled yet` instead, with a rung 3 `blocked` USER-RESERVED row asking for it, and exits the same way as a stop: no Step 4 lock or gate, ending on its `Blocked:` line. Basis for the two stop classes: judgment.

### Gate before locking

The register is bookkeeping, so it gets a mechanical check rather than a promise. It runs **twice**, because the two things it proves become checkable at different moments. Both runs carry `--procedure`, which checks what the ledger file can show about the procedure (contiguous rounds, a resolution on every retired row) and, with `--brief`, that the Brief has its nine template headings, Problem and Work size among them:

```bash
# Step 3, before the Brief is persisted. It does not exist yet.
# --engineering: each answered row needs an ADR outcome line; a general session drops it.
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure --engineering

# Step 4, immediately after writing the Brief (engineering sessions only).
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure \
  --brief <memory_dir>/<topic-slug>/PLAN.md

# Step 4 on a page-surface run: the same, plus the page's data dir.
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure \
  --brief <memory_dir>/<topic-slug>/PLAN.md --surface '<data_dir>'
```

`--surface` checks the Brief against the page's export; [`surface-verification.md`](surface-verification.md) "Wrap-up" lists what it fails.

Passing `--brief` at Step 3 would name a file Step 4 has not written yet, and the gate exits 2 on a named-but-missing `--brief`, so a first-time interview would deadlock before it could persist anything. A general session writes no Brief and runs only the first form, without `--engineering`.

Exit 0 = clean; exit 1 = a row is `open`, `discussing` or `superseded-by-plan` (do not lock the Brief or summary, do not hand off; resolve or explicitly retire an `open` row; a `superseded-by-plan` row leaves only on the user's reply to it, an "approve" of the approval request that listed it included, see "Superseded by plan"), or the verdict carries `stale=<n>` (a row of any status whose resolution ends `stale:: C<N>` was not checked against that constraint: revise or reconfirm it, see [`loop-decision-tree.md`](loop-decision-tree.md) "Constraint ledger" Re-check, then export the ledger again), or `--procedure` found a defect (a round missing from the register, a retired row with no resolution, or on the Step 4 run a missing Brief template heading; stderr names each one, so fix the ledger or Brief and re-run), or `--brief` names a Brief stamped `Restatement: UNCONFIRMED` (`brief=unconfirmed`: the user confirms the latest `restate`, then the Brief is exported again; the gate reads only the stamp, so it cannot see a Brief edited after a Confirm, and after such an edit you post a new `restate`, get a fresh Confirm and export again); exit 2 = ungradeable (missing ledger, missing register, malformed row, unknown status, duplicate or gapped `Q<N>`, or a `deferred`/`blocked` row the Brief never records), which is treated as a halt, never as a pass. On the Step 4 run a missing question means the **Brief** is incomplete: fix the Brief, never retire the row to quiet the gate.

**The acceptance-criteria coverage prompt writes no row and never reaches this gate**, so a run whose only question was that prompt skips the gate, while a real question asked beside it still brings the gate into scope ([`coverage-prompt.md`](coverage-prompt.md)).

What the gate cannot prove: it grades the interview's own record, so a question never registered is invisible to it. The ask-time write rule is what keeps the record independent of the answer; the contiguity and duplicate checks are what catch a row dropped after it was written.

## Step 3. Recognize the stop condition

Stop when all hold:

- No question is left to ask: every unknown the task depends on is **resolved** or **explicitly captured as a named assumption** with a recheck trigger
- The user can describe the goal in one paragraph without contradicting the constraints or acceptance criteria
- Acceptance criteria are testable: each points at a check, observation, or measurement
- **Confirmation gate** (`auto`): the shared understanding is restated as an outcome list ([`confirm.md`](confirm.md) "The confirmation's parts, in order"), opening with the one-line problem, and the user explicitly confirms it. Do not persist the contract or hand off only because no question is left to ask. `lock` confirms the problem with one question, registered like any row; its invocation confirms the rest (its stop-on-gap rule still applies)

Do not stop early because the user gets impatient, since an unknown the task depends on outlives the impatience. If a real unknown the task depends on remains, name it ("one open item: X. Willing to ship as an assumption?") and let them choose. Do not keep asking past the stop condition; that is its own anti-pattern.

**On the Q&A path** the stop condition is no consequential question left open (every consequential branch decided) plus the confirmation gate, never a question count.

## Step 4. Section guidance for the Brief

Each section in the PLAN.md Brief captures a specific shape. Keep tight.

**Problem:** one line per field, each evidence item rated, `unknown` where nothing shows it, per [`problem-framing.md`](../../../context/problem-framing.md) "Problem fields". No solution in it.

**Goal:** one paragraph. What success looks like in plain language. Describe the outcome, not the implementation:

- ✅ "Users can reset their password via email" (outcome)
- ❌ "Add PasswordResetHandler with IDispatcher" (implementation)

**Work size:** appetite (asked, never derived; under `ask_when: stop-list`, from the request only), size, uncertainty and split signals, `not assessed` where unassessed, per [`problem-framing.md`](../../../context/problem-framing.md) "Work size" and "Large size".

**Constraints:** bullet list. What the solution must respect or avoid. Sub-categories worth probing:

- **Non-goals:** explicitly out of scope (often surfaces during interview)
- **Untouchable code/areas:** don't modify X, don't break Y
- **Performance / API contracts:** e.g. "must stay under 200ms p99", "must not break existing webhook clients"
- **Ecosystem / stack constraints:** e.g. "no new languages", "no new mapping library"
- **Timeline constraints:** e.g. "must ship before mobile release freeze"

**Acceptance criteria:** bullet list, each opening with its id (`AC1:`, `AC2:`, ...). How to verify done. Each criterion must map to a test or verifiable observation:

- ✅ "`GET /api/users/me` returns 401 when the session token is missing" (testable)
- ❌ "Authentication works correctly" (fuzzy)

Ask the acceptance-criteria coverage prompt once while these criteria are captured, never as a register row ([`coverage-prompt.md`](coverage-prompt.md)).

Under the `ears` convention each criterion takes a bracketed pattern prefix, per [`ears.md`](ears.md).

**Captured assumptions:** what was deferred-with-assumption. Each captures the assumption and the trigger forcing a revisit. The point of the section: what would otherwise be silent becomes explicit, and `/planning:devils-advocate` and `/planning:plan` can attack it later. A commitment the user confirmed is a decision, not an assumption: it stays with its decision, and only an unconfirmed one lands here, as a named risk.

**Out-of-scope:** things raised during the interview and explicitly excluded. Distinct from non-goals (constraints up-front); these surfaced in conversation.

**Deferred questions:** questions deferred-fully, plus the `blocked` ones an unattended run could not put to anybody. Out of scope for this task but recorded so they don't silently become hidden assumptions. **Each entry leads with its `Q<N>` id.** That id is what ties the contract entry back to its register row, and the Step 4 gate greps this section for it; an entry written without one reads as a question the ledger retired and the contract never recorded, and halts the gate.

**General sessions** write no Brief; their shared-understanding summary opens with the problem and scales work size to the decision's stakes, per [`problem-framing.md`](../../../context/problem-framing.md) "General sessions".

### Brief template (the literal shape)

Write this into `<memory_dir>/<topic-slug>/PLAN.md` (default `.work/`; the topic's memory slice). `/planning:interview` writes only `## Brief` and leaves `## Plan` empty for `/planning:plan`.

```markdown
## Brief

### TLDR
<≤5 bullets: what's shipping. This is the scope-review surface a reviewer of a dense brief (>100 lines) reads first. A reviewer reading only TLDR + Goal must know scope. If the summary grows beyond 5 bullets, the brief is too sprawling; surface back to the user and ask which items to defer. A page export writes the confirmed restatement's `tldr` bullets here, ahead of its counts and stamp lines>

### Problem
<gap, who / how many, frequency, trend, cost, evidence (rated), one line each, per ../../../context/problem-framing.md "Problem fields">

### Intent
<the user's goal in one paragraph, in their own words, or none stated>
- Q<N> asked: <a question the user put to Claude, verbatim>
- note: <a note the user wrote, verbatim>
- Q<N> own answer: <an answer the user wrote in place of the options, verbatim>

### Goal
<one paragraph: outcome, not implementation>
- Intent (why, in the user's words): <the user's reason, quoted, or none stated>
- Vision (where this heads): <where the user wants this to go, or none stated>
- When goals conflict, prefer: <the user's tiebreak, or none stated>
- Finish line: <merged | released | in use> — checked by <who> via <observable check>

### Work size
<appetite, size, uncertainty, split signals, one line each, per ../../../context/problem-framing.md "Work size">

### Constraints
- <untouchable code, deadline, contract, stack, performance budget>
- Quality requirement: <prompt>: <requirement>[; target: <measurable target>]

### Acceptance criteria
- AC1: <testable criterion>

### Captured assumptions
- Quality bar: prototype | internal | production
- Variation intent: second variant = known | category | speculative; existing structure: <summary>; upstream: <summary or none>
  (bug fix or refactor: Variation intent: not applicable (confirmed))
- Overrides bundled default <principle> per <standards file> (only when a consumer standard won)
- <assumption>: revisit if <trigger>

### Out-of-scope
- <thing the user raised and explicitly excluded>

### ADR verdicts
- Q<N> <decision in a few words>: <verdict>; <the admission-test part it passes or fails, or why it was never handed over>

### Deferred questions
- Q<N>: <question>, defer until <when>; **arbiter: /planning:plan** (the default, where /planning:plan resolves unilaterally during planning) or **arbiter: USER-RESERVED** (user must re-confirm at /planning:plan approval gate; /planning:plan proposes, user resolves) or **arbiter: /planning:design** (an interface-level question, such as a setting key or a file format another skill reads; a sweep decision item below this skill's level; or one a quoted owner ruling routed to design; [`assumption-sweep.md`](assumption-sweep.md) "Disposition")

## Plan
<empty, populated by /planning:plan>
```

**The Brief is the spec.** This template owns the Goal, the acceptance criteria and the deferred questions; `/planning:plan` points at these sections and writes no copy of them into PLAN.md.

**A hand-written Brief carries no stamp lines.** The TLDR's `- Restatement:` and `- Page title:` lines mark a page export, and the `--brief` gate grades them only when present, so a Brief written from this template leaves both out.

**The Intent line keeps the user's own words.** Quote the user's stated reason, never a paraphrase, and write `none stated` on any of the three Goal lines the user gave nothing for.

**The Finish line says when the whole effort is done and who checks it.** Propose it with a `Basis:` in the restatement's goal section; the Confirm covers it, with no register row. An `in use` checker is a person or an existing scheduled check, never the session that did the work. A Goal with no settled Finish line reads `- Finish line: not settled yet`, which the `--procedure --brief` gate rejects.

**The Intent section is the user's words, unedited.** Before the confirmation restate, ask the user for the goal in one paragraph in their own words and write their reply as the section's paragraph (`none stated` when they give none). Then list, in the order they were said, each question the user asked, each note (other than the reply that gave the paragraph), each own answer and each note typed on an accepted, alternative or hedged choice, verbatim, the question-tied ones under their `Q<N>`; leave out anything they withdrew. The Goal paragraph is Claude's outcome statement and its Intent line the user's reason; neither repeats this section. A page export writes this section itself.

**The ADR verdicts section keeps the decisions no ADR records.** It holds one line per decision the Decision record step (item 8) saw, in any action, copied from the ledger's `## ADR outcomes` lines ([`confirm.md`](confirm.md) "ADR outcome lines"), with a user's overrule written as the final verdict; `lock` and an unattended run, which show no confirmation recap, write the same lines from that step's results. A page export takes them from the restatement's `adrVerdicts` section ([`surface-events.md`](surface-events.md) and [`surface-verification.md`](surface-verification.md) "Confirmation gate"). A decision that fails the admission test has no other record past the branch, so `/planning:plan close-out` posts these lines with the Brief and checks they arrived. Leave the section out when the step saw no decision; the `--brief` gate does not require it.

**The criteria bullet stays a plain bullet, never a checkbox,** in the shape [`ears.md`](ears.md) sets for each format. `AC<n>` is the criterion's id, numbered from `AC1` in order and never reused: `/planning:plan` maps each id to the phases that satisfy it and `/work-items:decompose` to the slices that carry it.

**The arbiter tag decides who resolves the question.** Default `/planning:plan` is fine for execution-shape decisions (orchestration shape, agent rosters, phase nesting) within already-approved scope. Use `USER-RESERVED` for any deferred question whose resolution could change the brief's acceptance criteria, out-of-scope list, or constraints. When in doubt, mark `USER-RESERVED` and let `/planning:plan` surface it at approval time. `/planning:design` marks an interface-level question (a public setting key, a file format another skill reads), which design settles before planning, and a design-level choice the sweep routed to the design step instead of asking it.
