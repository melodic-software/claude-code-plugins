# Interview loop: driving the decision tree

Companion to [`loop.md`](loop.md) (Step 1, ledger claim, engineering defaults, Step 1.5) and [`loop-closeout.md`](loop-closeout.md) (open-question register, drift checks, unattended path, Step 3, Step 4, Brief template).

## Step 2. Drive the decision tree

Take a team adding rate limits to a public API. Whether limits count per key or per account rests on no other open decision, so it is **ready** and goes out in the first **round**. The numeric limit rests on that choice and is not ready until the reply arrives; the same reply can delete questions outright (per-account limits make the key-rotation question moot). Open decisions with these dependencies form a tree, not a flat list, and each step below works on that tree.

### Rounds

Run rounds until the stop condition is met. Each round:

1. **Write the round header** ([`lane-terminal.md`](lane-terminal.md) "The round header"): the `Scope check:` line `round.sh` prints ([`question-shape.md`](question-shape.md) "Ids and the scope check"), then the `Open:` line when it has something to say, and the held-back block that `round.sh show` prints as the `Next round` and `Later:` lines. It restates no earlier decision: after a handoff, resume or long gap, the ledger holds the decided set and each question's own Context carries what it rests on. When a question is held for a running lookup ([`lookups.md`](lookups.md) "Held questions"), the `Open:` line names it in plain words with what it waits on. A decision the evidence leaves one viable answer is a fact, not a header line ("Self-answer gate" below)
2. **Pick the ready questions:** list the open decisions and drop any that is not ready by [the readiness test](../../../context/frontier.md); a dropped question comes back once its input is answered. Order the round: questions a returned fact reopened first ([`lookups.md`](lookups.md) "A returned fact that contradicts an answer"), then questions unanswered from the previous round, labeled as such, then held questions a returned lookup released, then new questions by blast radius, so the answer that would change the most downstream work goes first. In a round grouped by topic, these classes order the questions inside each group, and the groups go in order of the earliest class each holds, then by the largest blast radius each holds. The round takes the first `questions_per_round` questions in that order (SKILL.md "Variables", under Settings); the rest wait for the next round, which takes them first among the new questions, and the header's `Next round` line names their topics. This is the one statement of round order: every other rule about where a question sits in a round points here
3. **Self-answer gate per ready question:** run the self-answer step ([`self-answer.md`](../../../context/self-answer.md)) over prior owner decisions, codebase, docs and history, connected tools, and research. A fact a source answers is stated with its source tag, not asked, and its dependents become ready now (see "Self-answer gate" below). A fact that needs more than a quick read is a lookup: when it runs and which questions it holds are in [`lookups.md`](lookups.md)
4. **Ask them as one numbered set:** each question opening with its Context block and carrying a recommended answer whose facts you checked before the round goes out ([`question-shape.md`](question-shape.md) "Check each recommendation's facts before the round goes out"; a discovery question carries its `No recommendation:` and `Your answer settles:` lines instead), and its evidence: each fact it rests on, in the Context block with its source (a `file:line`, a URL fetched this session, a session-transcript finding, or tool output), the recommendation's `Why:` line saying why those facts together lead to this answer for this user and its `Evidence:` line giving its evidence label and source, and, in the saved round file, a `Basis: verified` line naming the sources the answer rests on ([`question-shape.md`](question-shape.md) "Recommended answers"); and, when a condition would change this recommendation, one `Flips if:` line naming it, checkable against a fact the user can confirm ("Flips if: partners share keys across regions"), in addition to the round's closing probe (eval evidence: `<plugin-root>/evals/interview-recommendation-basis-and-flip/`). A `judgment` label alone is no basis here, consequential or not: a question with no fact to cite is researched first (the self-answer gate in item 3, and [`question-shape.md`](question-shape.md) "Ground before recommending" for a consequential one), and one research cannot settle is asked open with a `Withheld:` line naming the evidence that would settle it instead of a recommendation. After the intake round, a choice with live alternatives stays a
decision question even when only the user holds the deciding fact (an accounting rule, a time
zone): it carries a recommendation from the stated facts or a `Withheld:` line, plus
`Alternatives:`; `No recommendation:` is for discovery questions about the problem, users, scope,
start or direction. Unattended, a choice whose deciding fact only the user holds takes rung 3 ([`loop-closeout.md`](loop-closeout.md) "Unattended path"). Order the round as item 2 says. Each recommendation and alternative names its origin: the user, a named source with its link, or new (ours). Each question's title names its topic. Under `single` pacing the same ordered questions go out one per message ([`question-shape.md`](question-shape.md) "Name each question's topic in its title"; [`lane-terminal.md`](lane-terminal.md) "Pacing")
5. **Capture the answers.** When the Brief is written, in each mode, is [`confirm.md`](confirm.md) "When the Brief is persisted". The open-question register is written earlier still, at ask-time, in every mode (in the terminal lane by `round.sh register`, and each reply's changes by `round.sh answer`: [`lane-terminal.md`](lane-terminal.md) "Write, check, register, send" and [`replies.md`](replies.md) "Record each reply through the register"), except for the acceptance-criteria coverage prompt, which gets no row ([`coverage-prompt.md`](coverage-prompt.md)). Partial replies are normal: resolve what was answered, keep the rest `open`, and never default an unanswered question to its recommendation. Honor accept-shorthands ("accept all recommendations", "yes to Q5 to Q7"); a hedged reply is not an accept-shorthand (see [`loop-closeout.md`](loop-closeout.md) "Hedged flag")
6. **Recompute the tree.** What subtrees did these answers eliminate? What new branches opened? Which blocked questions just became ready? Name what was pruned
7. **Domain check:** when the task touches domain concepts, run the glossary challenge (its two triggers, any domain term the user uses two ways and any term that collides with an existing definition, each get a probe) and scenario exploration (a made-up concrete case that tests where one concept stops and the next starts). Restate each term this round's answers settled, as a registered question, and mark it `agreed` once the user confirms the restatement ([`domain.md`](domain.md) "Agree a term where it first appears"; which glossary each term goes to: [`domain.md`](domain.md) "Three glossaries, and who writes each"). **Engineering sessions only, per `domain_docs` (`ask`, the default, asks first; `off` or unattended records instead of writing):** for each agreed term, invoke `/domain-driven-design:ubiquitous-language curate` via the Skill tool for the inline vocabulary update if that plugin is enabled, else the ledger's `## Terminology matrix` keeps it, since a general session writes no repo docs ([`domain.md`](domain.md) "Probes during the rounds")
8. **Decision record** *(engineering sessions only)*: for each decision this round resolved about the system being built (not the task's scope or process) where a real alternative was weighed, read `domain_docs` first. Under `off`, in an unattended run, or without the `architecture` plugin, never invoke `/architecture:adr`: record the decision as an ADR candidate for owner sign-off in the resolution field of the register row that resolved it. Under `ask` (default), ask first as a registered question before invoking `/architecture:adr`. Under `auto` (attended only), invoke `/architecture:adr` via the Skill tool, passing the decision, its rationale and the alternatives from the question's `Alternatives:`, and asking it to name the part of its admission test a recorded decision passes, for the decision's ADR outcome line. That skill owns and applies the admission test; the interview neither restates nor pre-applies it. When the skill offers to skip a decision that plainly fails the test, that offer is a question: in `auto`, register and ask it like any other; in `lock`, take the skip and note it in the resolution field of the register row that resolved the decision. Either way, write the decision's line under the ledger's `## ADR outcomes` ([`confirm.md`](confirm.md) "ADR outcome lines"), adding that section with its first line. Done when every such decision has an invocation result or a register note and an `## ADR outcomes` line ([`domain.md`](domain.md) "Probes during the rounds")
9. **No ready question left: sweep.** In `auto` with a register, run the assumption sweep before Step 3 ([`assumption-sweep.md`](assumption-sweep.md)): it reports every finding, and its disposition pass filters them; an `open` row it adds starts another round

### Self-answer gate

The sources, order, framing and outcomes are in [`self-answer.md`](../../../context/self-answer.md). In this skill:

- **Answered:** no `Q<N>` and no register row, since only a question put to the user takes one (except an attended `ask_when: stop-list` Decided row, which takes a `Q<N>` answered register row per [`loop-closeout.md`](loop-closeout.md) "Unattended path" item 2). Write `- F<N> | answered-from-<tag> | <question> | <fact> | <basis>` into the ledger's `## Self-answered facts` section (adding the section with its first line) and keep it out of the round header: the confirmation summary lists it, under the topic Other, where the user can reopen it by name. A sweep item answered the same way gets the same line. A contact address or identity is the exception: the found literal is the recommendation of an `open` row, never an `F<N>` line ([`question-shape.md`](question-shape.md) "Recommended answers").
- **Needs access:** the offer to connect is asked in the round, and each question it would settle is registered `open` at ask-time with the resolution `awaiting access: <system>`; on the page, hold it with `wait` and `by: user` ([`surface-events.md`](surface-events.md)). Once the system is connected, look each one up and resolve it `answered` with `answered-from-mcp:<server>: <fact>` (or `cli:<tool>`) and its basis. A contact address or identity is the exception here too: the row stays `open`, with the found literal as its recommendation, until the user confirms it. A question the user answers by hand resolves as usual.
- **Unattended:** each question that needs access is `blocked` with `named blocker: no access to <system>; connect via <route>`, written to the Brief's `### Deferred questions` under its `Q<N>` with its arbiter tag, and named as a blocker in the output. Never wait for access.
- **Answered by a prior decision:** an `F<N>` line, `- F3 | answered-from-decision | <question> | "<the ruling>" | <record and location>`. Reopened by the user, it is asked in full in the next round and takes its `Q<N>` then. A sweep `decision` item a prior ruling covers is the exception: it keeps its register row ([`assumption-sweep.md`](assumption-sweep.md) "Disposition").
- **Settled by evidence:** a decision whose evidence leaves only one viable answer is an `F<N>` line too, `- F4 | answered-from-evidence | Log format? | JSON lines | verified, src/log.ts:12`, and leaves the round header. Reopened by the user, it is asked in full in the next round and takes its `Q<N>` then. (A decision with a live alternative decided from evidence under attended `ask_when: stop-list` is not an `F<N>` line: it takes a `Q<N>` answered register row per [`loop-closeout.md`](loop-closeout.md) "Unattended path" item 2.)
- **A decision with a live alternative stays a decision.** The gate never resolves one; the auto-guard (SKILL.md Step 1.5) is unchanged.

### Constraint ledger

The ledger's `## Constraint ledger` section sits above `## Open-question register` in `interview-checklist.md`. One row per constraint, `- C<N> | confirmed|inherited | <constraint> | <source>`, numbered contiguously:

```text
- C1 | confirmed | V1 ships without SSO | user, round 1
- C2 | inherited | no new runtime dependencies | .work/exports/PLAN.md Brief
```

- **`confirmed`:** written the moment the user states a constraint, in any reply, not only in an answer.
- **`inherited`:** written for each constraint read from an upstream artifact (a prior Brief, a PRD, a design resolution). One the Brief relies on is asked as a register row at ask-time; the answer flips the tag to `confirmed`, or drops the constraint and says so in the row's resolution. Unattended it takes the ladder in [`loop-closeout.md`](loop-closeout.md) "Unattended path". In `lock` it is a gap (stop and surface); in `auto` direct synthesis it makes the path Mixed.
- **A PRD is more than constraints:** its Problem becomes the Brief's `### Problem`, its Goals `Vision:` line the Goal's `- Vision (where this heads):` line, its reason the `- Intent (why, in the user's words):` line only when the PRD quotes the user (else `none stated`), and each item in its `## Assumptions` goes under `### Captured assumptions` with its source (`- <assumption> (from PRD): revisit if <trigger>`), never as a constraint row.
- **Citations:** every recommendation carries `Checked against:` with each constraint named in words (or `Checked against: none`) on one line under its `My recommendation:` line; the `C<N>` ids stay in the ledger. The page and card encodings: [`question-shape.md`](question-shape.md) "Keep a running constraint ledger".
- **Re-check:** a new `confirmed` row re-checks the `Checked against:` line of every open and answered recommendation; a recommendation it changes is revised (old, new, why) before the next round is shown, and an answered row whose recommendation changed goes back to the user to re-confirm. Until each row is revised or reconfirmed against the new constraint, the exported ledger tags it `stale:: C<N>` and the gate's verdict carries `stale=<n>`.
- **Backstop:** the assumption sweep lists any relied-on `inherited` row left unasked.

### Composed artifacts and historical evidence

Rules: [`question-shape.md`](question-shape.md) "Composed artifacts are candidates", "Label evidence by when it was true", and "What, not how: the mechanism tripwire". A process change is one the survey finds (a changelog, commit, ticket, or user statement dated after the evidence window) or cannot rule out.

### Where a round may fire

A `/planning:interview` reached from inside another workflow's phase must not meter its questions out mid-phase: a gate that fires once the phase is already underway blocks a running lane on a human who is not watching, and the lane sits idle until they return. Emit the whole open set at the **phase boundary**, the point where the caller hands control over, and treat a mid-phase blocking question as the exception, allowed when proceeding without it would produce work that has to be thrown away, and stated in one line when it happens ("asking now because the next step writes the schema").

A consumer batching questions on its own side does not make this unnecessary: a caller that lists the phase's open questions up front still needs the interview to ask them together rather than one at a time. When a question surfaces mid-phase and does not meet the exception, register it `open` and carry it to the next round boundary rather than stopping the lane for it.

### Decision dependencies

Track which open questions block other questions. When presenting remaining branches, name the dependency: "We can't decide the caching strategy until we resolve the read/write ratio question." This gives the user structural awareness of what their answer unlocks.

Branch pruning is the tree model's biggest win: resolving one high-level decision can eliminate 3-5 downstream questions entirely. Name what was pruned: "Since we're going single-tenant, we can skip tenant isolation, data partitioning, and tenant-scoped auth."

### Categorization

Each open item is one of:

- **Resolvable:** the user can answer it now. Ask with recommended answer
- **Blocked:** depends on another unresolved decision. Name the blocker
- **Needs-an-artifact:** asking cannot settle it. The answer only arrives once the user reacts to something concrete (a look, a feel, a behavior), and another round of framing will not produce it. Not a deferral: route it to a throwaway prototype now, then answer it in one line. The detour and the skills that own it: [`composition.md`](composition.md) "Mid-interview composition"
- **Defer-with-assumption:** the user can pick a working assumption, with a known recheck trigger. Capture the assumption and the trigger
- **Defer-fully:** out of scope for this task; record in **Deferred questions** so it doesn't silently become a hidden assumption later

**On the Q&A path**, "Defer-with-assumption" is not available for a *consequential* branch. Drive it to a decision (which may be an explicit "defer to post-V1", recorded as a surfaced decision, not a silent assumption). Defer-with-assumption stays valid only for genuinely non-consequential items.

### Highest-value question shapes

Targets that catch the most rework downstream:

| Shape | Why it matters | Example (with recommended answer) |
|---|---|---|
| Goal phrased as solution | Locks implementation before problem is named | "If we ignore the implementation, what changes for the user? I'd guess: users can reset passwords via email, based on the `ForgotPassword` endpoint stub I found." |
| Acceptance criterion not testable | "Works correctly" is not a contract | "How would we know this is working? I'd suggest: `GET /api/users/me` returns 401 when session token missing. Verifiable?" |
| Implicit constraint | Stack, timing, untouchable area | "Anything we should not touch? I see `LegacyAuthMiddleware` hasn't changed in 6 months. Off limits?" |
| Unstated scale assumption | Drives architecture | "Roughly how many per day? Your current table has 12K rows. Expecting 10x growth, or staying in that range?" |
| Domain term used two ways | Will collide later | "When you say 'Order', do you mean the cart or the placed-and-paid order? Your vocabulary file doesn't have this term yet." |
| Scope creep | One PR vs three | "Is X part of this task, or its own follow-up? I'd recommend splitting, since X touches a different module." |
| NFRs missing | Functional vs non-functional unclear | "Beyond the feature: constraints on latency, reliability, cost? Your current p99 is 45ms per the middleware logs." |
| Domain boundary unclear | Concept overlap between contexts | "What happens when a Customer cancels half an Order? Partial cancellation or two separate ones? Let's probe the edge case." |

### Inline round format

Each round is one numbered set in prose (surface rules: [`lane-terminal.md`](lane-terminal.md) "Question surface: inline prose by default"; [`SKILL.md`](../SKILL.md) "Question lanes"); its header, topics and origin labels follow Rounds items 1 and 4. **Per-question template + partial-round resolution: [`question-shape.md`](question-shape.md) "The shape"** is the single source; it is not duplicated here. The fields every lane's question carries: [`question-shape.md`](question-shape.md).

`Q<N>` is the topic's one counter ([`question-shape.md`](question-shape.md), the `id` row), each new id taken from `round.sh next-id` ([`question-shape.md`](question-shape.md) "Ids and the scope check"). Wait for the round's answers before computing the next round. The closing probe is what invites the user to surface a hidden constraint that would flip a recommendation. Most answers come back as a one-line "all as recommended". That is the format working, not under-questioning.

### Page surface

When the surface resolves to `page`, or the user asks for it, the round renders on a local page the session watches ([`lane-page.md`](lane-page.md)). Only the input surface differs: the round still holds at most `questions_per_round` questions (`add-round --cap` refuses more), split only under `single` pacing; the recommendation+basis+probe contract of an inline round holds per question. The round's first question carries its header card, which names the questions on hold; the rail's Groups view shows the topic groups. Protocol: [`surface.md`](surface.md).

- **Delivery:** `ensure-running`, then `add-round --cap <questions_per_round>` with the round's questions (under `single` pacing, its first question, then one `add` per later question); the register's `open` rows are written in the same step.
- **Per-question contract on the page:** the recommendation first, its 2-3 sentence codebase-grounded basis behind Why (never a terse label), each option under the one label the page shows (`Rec` for the recommendation, `(a)`, `(b)` for the alternatives), each commitment as its own unchecked row, and the constraint probe as the round's closing note, sent with `note-reply` (no `--seq`) so it lands in Notes to Claude, or as a Claude thread line on the round's first question.
- **Answer path:** the page. Every save is one event the watcher delivers; the terminal stays a valid input and is mirrored onto the page with `record-terminal`, and so is a decision this session records or revises in the ledger.
- **Degrade:** when the page cannot start (a missing prerequisite, a port that cannot bind, a remote host the browser cannot reach), render the read-only decision table below, same columns and grounding, and say in one line which prerequisite failed.

The read-only decision table (the degrade):

- **Medium:** resolve `medium` first per [`reference/rendered-view.md`](../../../reference/rendered-view.md) "Other optional views": `terminal` renders the table the "No HTML" way below, and the output names the source of `medium`.
- **Delivery:** write a **self-contained** HTML file under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp via `mktemp -d "${TMPDIR:-/tmp}/interview-XXXXXX"` on Unix or `%LOCALAPPDATA%\Temp` on Windows when unset), never the memory slice or session scratchpad. Nothing downstream reads a round table again, and the ledger and terminal stay the tracked record. Create one run subdirectory per interview run and write `interview-round-<n>.html` inside it; prune older views in `${CLAUDE_PLUGIN_DATA}/views/` to keep the newest 10 entries, never deleting the current run's directory. Give the user the file's path and do **not** delete the current run's view before returning. A resumed interview starts a new run directory; the ledger and Brief carry every resolved answer, and no view path is recorded in the memory slice. Rules: [`reference/artifact-protocol.md`](../../../reference/artifact-protocol.md).
- **Columns:** `Q` (the question's `Q<N>`) | `Question` | `Recommendation`, the answer **with its 2-3 sentence codebase-grounded basis**, the same grounding an inline round carries, never a terse label | `Alternatives` (the other options, one line each) | `Deciding what` (the stakes, meaning what this answer changes downstream).
- **Constraint probe kept:** render the round's closing probe (the invitation to surface a constraint that would flip a recommendation) with the table, in the terminal residue or beneath the table, so the challenge mechanism the inline contract requires is not lost.
- **Answer path:** the row's `Q` is the question's `Q<N>`, so the user answers in the terminal by number ("Q7 = b", "accept all") exactly as with an inline round; the table is read-only scanning, not an input surface.
- **Terminal residue:** the terminal keeps a one-line summary (how many questions, what the round turns on), the file path, and the closing probe, never a silent hand-off to the artifact.
- **No HTML:** when HTML rendering is unavailable, render the same columns (with the same grounded basis) and the probe as a fenced markdown table inline.

### Session-shorthand glossary

When a round coins or leans on session-local shorthand, a label, abbreviation, or cross-repo term the user may not share, record it here, so later rounds and a resumed session have its definition, and define it inline in each question that uses it ([`question-shape.md`](question-shape.md) "Name every code; define every term where it is used"); `check-round-codes.sh` flags a use with no name beside it. It is the session shorthand of [`domain.md`](domain.md) "Three glossaries, and who writes each".

A code-like coined label (`R-cap`, `S2-path`) is a code in a question: write its plain name
(`rerun cap`) at every use, in the round, its `Later:` line and the lines around it; the label
stays in the ledger and this glossary.

A question whose recommendation, option or `Commits you to:` part coins a name writes its glossary line to the ledger in the same step as its register row at ask-time, on every surface (on the page, also send the `glossary` op, [`surface-events.md`](surface-events.md)), and defines the name in the question itself. The assumption sweep reports a coined name missing from the glossary as a `coined-term` item ([`assumption-sweep.md`](assumption-sweep.md)).

```markdown
**Session shorthand:**
- lane: one parallel builder session working an isolated slice
- gate vacuity: an acceptance gate that always passes, so it checks nothing
```

### Terminology matrix

The ledger's `## Terminology matrix` holds one row per sourced term the rounds rely on, added when the round that first relies on it is written ([`domain.md`](domain.md) "Agree a term where it first appears"):

```markdown
| Term | Definition | Source | Status |
|---|---|---|---|
| head SHA | the commit the PR branch points at | user, round 1 | agreed |
| cluster step | upstream's grouping of reports that share a fingerprint | vendor/upstream-triage/README.md:8 | proposed |
```

Status is `proposed` until the user confirms the term's restatement, then `agreed`; the restatement is registered like any other question, so the gate holds a term still being agreed; only an `agreed` row is written to the glossary, and without the glossary skill the matrix is where the agreed term stays. A term the user redefines keeps its row with the user's definition and source `user, round <N>`. The shorthand glossary above holds the session's own coinages; the matrix holds every sourced term a reader must share to answer. A coinage gets no row; [`domain.md`](domain.md) "Agree a term where it first appears" says how it is agreed, in a withheld question whose resolution names the definitions it agreed; a definition the user corrects takes a row with source `user, round <N>`.

### Dialogue + recommendation revision

The user drives too. When they push back or reframe a decision on a new axis, most often **reversibility** ("what's hardest to roll back from?"), re-rank the options on that axis and revise your recommendation out loud. Worked example: recommend one-level reply threading → user asks what's irreversible → re-rank by reversibility (flat→one-level trivial; one-level→nested easy; nested→simpler hard) → flip the recommendation to pure-flat as the most reversible V1 start. The flip is the dialogue working, not indecision.

### Reversibility lens (V1 default)

For V1 / ship-fast tasks, lead with the most *reversible* option and defer the irreversible/expensive as an explicit out-of-scope decision:

| Decision kind | Reversible later? | V1 pick |
|---|---|---|
| schema / data shape | hard once data exists | shape that adds columns later, not one that migrates meaning |
| scope (feature in/out) | easy to add | defer non-essential to post-V1 explicitly |
| UI surface | easy | simplest that ships |

### Commitment rows written after later ids exist

When a commitment row is registered after rows with higher ids already exist (the page degrading to the terminal, a sweep item that turns out to be a part), it takes the next free `Q<N>` and names its headline in the question field: `- Q14 | open | round 4 | (part of Q5) token scope for the review step |`. For a late row, "numbered after their headline" in [`loop-closeout.md`](loop-closeout.md) "Commitment rows" means the next free id, naming the headline, never an id squeezed in beside the headline, which would duplicate or gap the register and halt the gate.

### Incremental persistence + branch-out

- **Persist per lock-in.** The moment a question resolves, write the answer to its register row + the relevant Brief section, so resolved answers survive a crash, context clear, or overflow.
- **Continue on signal, never on self-estimate.** The ledger and partial Brief are already on disk after every lock-in, so nothing needs flushing first. When the user or the harness asks for a pause or branches outgrow the session (never because the conversation feels long), recommend routing the next step with `/session-flow:workflow` (if enabled), handing it the ledger and Brief paths and the register's `open` rows, which survive a clear that the transcript does not; without session-flow, see [when your context fills up](https://code.claude.com/docs/en/context-window#when-your-context-fills-up). Before the first resumed round, resolve the surface again through the start command in [`lane-page.md`](lane-page.md) (never an absolute path copied from a save-point) and run `round.sh --dir '<memory_dir>/<topic-slug>/interview-surface' doctor --ledger <ledger>`.
  - **Pointer**: when session-flow is not enabled, fetch <https://code.claude.com/docs/en/context-window#when-your-context-fills-up> live.
- **Branch out to ground a recommendation, without blocking the round.** If a question needs more than the lightweight codebase gate, such as external best-practice, library API surface, or deeper exploration, run it as a lookup ([`lookups.md`](lookups.md)). When the result lands, the unblocked questions become ready for the next round, grounded in code read this session or an official source fetched this session. Never recommend a consequential technical choice from training recall.
