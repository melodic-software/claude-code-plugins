# Handoff body sections (shape 2)

Companion to [`structure.md`](structure.md) (which owns [Shape 3](structure.md#shape-3-handoff-file-and-per-hop-archive), [Shape 4](structure.md#shape-4), role chains, [Shape 5: Reminders](structure.md#shape-5-reminders), [How this document is referenced elsewhere](structure.md#how-this-document-is-referenced-elsewhere), [Full-path write procedure](structure.md#full-path-write-procedure), and frontmatter shapes).

## Contents

- [Body sections (shape 2)](#body-sections-shape-2)
  - [Cumulative sections and provenance tags](#cumulative-sections-and-provenance-tags)
  - [Original goal](#original-goal)
  - [Resumption brief](#resumption-brief)
  - [Completion criteria](#completion-criteria)
  - [Constraints that must hold](#constraints-that-must-hold)
  - [Environment to re-establish](#environment-to-re-establish)
  - [Side effects already applied](#side-effects-already-applied)
  - [File roles in this work](#file-roles-in-this-work)
  - [Decisions already settled](#decisions-already-settled)
  - [Approaches tried and abandoned](#approaches-tried-and-abandoned)
  - [Findings that cost effort to discover](#findings-that-cost-effort-to-discover)
  - [Remaining actions, in order](#remaining-actions-in-order)
  - [Open questions to investigate](#open-questions-to-investigate)
  - [Blockers needing an outside decision](#blockers-needing-an-outside-decision)
  - [Suggested skills](#suggested-skills)
  - [This session](#this-session)
  - [Prior sessions](#prior-sessions)
  - [Resume prompt](#resume-prompt)
    - [New-session launch](#new-session-launch)

## Body sections (shape 2)

Ordered so the cheapest useful layer comes first. A reader can stop after **Original goal** plus
**Resumption brief** and still take the correct next action; everything below is there for the
reader who needs more.

| Order | Section | Owns |
|---|---|---|
| 1 | Original goal | what the work is for, in the user's own words, plus the opening ask |
| 2 | Resumption brief | the resumption decision |
| 3 | Completion criteria | what "done" means, observably |
| 4 | Constraints that must hold | invariants whose violation breaks the work (cumulative) |
| 5 | Environment to re-establish | machine and session state `/clear` destroyed |
| 6 | Side effects already applied | persistent effects that must not be repeated (cumulative) |
| 7 | File roles in this work | which file plays which role, and how far its change got |
| 8 | Decisions already settled | closed choices, with the reasoning that closed them (cumulative) |
| 9 | Approaches tried and abandoned | directions walked and rejected (cumulative) |
| 10 | Findings that cost effort to discover | non-obvious system facts, expensive to re-derive (cumulative) |
| 11 | Remaining actions, in order | every action still to take, sequenced |
| 12 | Open questions to investigate | unknowns the resuming session can resolve itself |
| 13 | Blockers needing an outside decision | work that cannot proceed without someone else |
| 14 | Suggested skills | which skills to invoke for the remaining work |
| 15 | This session | one past-tense `did: … · left: …` line about this hop, then its `Re-scan: …` attestation line |
| 16 | Prior sessions | one table row per prior hop, copied forward |
| 17 | Resume prompt | the rails block exactly as emitted on screen; always last |

**Every section is always present, in this order, and `## Resume prompt` is last.** The
validator checks all 17 headings by name and order. A section with nothing to report reads `None.`
plus a half-line of reason. A cold reader cannot otherwise tell "nothing to report" from "the
author forgot", and the absence carries information of its own: "no approaches abandoned" tells the
resumer the ground is untrodden. **`Original goal` is the one section `None.` never satisfies:** work with
no statable goal is the condition this document exists to surface, so an empty §1 is a defect to
raise with the user, not a box to tick. (Its `Amended:` line is the field that legitimately reads
`None.`)

**Emit body sections at `##`.** This document nests them under its own heading, so they appear here
one level deeper than they are written.

**Layering is not truncation.** No section carries a length budget except the brief. Progressive
disclosure governs the order facts are met in, never whether they survive. Sections 8, 9, and 10
exist specifically for what a summarizer discards first: rationale, negative knowledge, and
hard-won facts. Those read as "old" while being the most expensive to rediscover.

**Provenance: verified this session, or marked.** [`save-point.md`](save-point.md)'s "Claim
provenance" rule governs every body section here (and, per that rule, prompt-only's inline bullets
too): plain statement only for what this session itself verified, an explicit
`UNVERIFIED (<source>)` marker on anything inherited. The met/unmet marks in Completion criteria
carry the same rule, and every claim about code or state is dated (that rule's "Write history, not
the present").

### Cumulative sections and provenance tags

Five sections are **cumulative**: §4 Constraints, §6 Side effects, §8 Decisions, §9 Abandoned,
§10 Findings. They are never rewritten from memory; the script copies the predecessor's entries
forward verbatim off disk and the writer appends. Every other section is rewritten each hop (the
state of now).

- **Every entry carries an `[hN]` tag**, written `- [h3] …`, naming the hop that asserted it (`N` counts
  from the root of the chain; hop 1 is `[h1]`). The tag is this document's `UNVERIFIED (<source>)`
  marker for a carried entry: an entry tagged with an earlier hop was verified by that hop, not
  this one. **Re-verifying an entry this session re-tags it to the current hop**; leaving the
  old tag is the honest default when nothing re-checked it. `N` never exceeds the chain length.
- **Entries are never deleted.** A disproved or no-longer-binding entry moves under a
  `Superseded:` marker line at the end of the section, tag intact, so the chain shows what was
  believed and when it stopped being true. The validator fails a successor that drops a
  predecessor's entry outright. The one replacement it accepts is a promotion pointer, for a
  resolved entry moved into a committed doc: `- [hN] Promoted to <path or URL>: <opening words>`,
  keeping the entry's own tag and quoting at least its first 20 characters (or all of a shorter
  entry) verbatim. The pointer is then an ordinary entry that later hops carry.
- **A new entry never duplicates a carried one.** When the text matches an entry already in the
  section (ignoring the `[hN]` tag, an `UNVERIFIED` prefix, spacing and case), keep the oldest
  tagged entry, re-tagging it to the current hop if this session re-verified it, and write no
  second copy. `validate` warns on a duplicate.
- **One entry per line**, continuation lines indented. A section with nothing to carry and nothing
  new reads `None.` plus a half-line of reason; `None.` lines are exempt from the tag rule.
- Legacy (shape-1) predecessor entries arrive untagged; `new` tags them `[h1]`. A predecessor that
  itself failed validation has every carried entry prefixed
  `UNVERIFIED (predecessor failed validation):` after its tag.
- **Size.** `validate` warns when the file passes 300 lines, so one Read call returns the whole
  file. A measured chain ran about 70 tokens a line (425 lines, ~29.6k tokens), and 300 lines
  leaves margin under the Read tool's per-call cap. The warning does not fail the file.
  - **Pointer**: [Tools reference § Read tool behavior](https://code.claude.com/docs/en/tools-reference#read-tool-behavior),
    for the per-call cap.
  - **As of**: 2026-10-11
  - **Recheck trigger**: that section changes the per-call cap; re-derive the 300-line threshold.
- **`UNVERIFIED (predecessor failed validation)` entries do not expire.** Each hop carries
  them forward until the writer re-verifies and re-tags them or moves them under `Superseded:`.
- **A hop's re-scan attestation is not an entry.** It describes how this hop closed §4, so it
  lives in §15's `Re-scan:` line (see "Constraints that must hold" and "This session") and is
  never appended to a cumulative section. An attestation entry that an earlier chain wrote into
  §4 is an ordinary entry: it is carried, or moved under `Superseded:`, never deleted.

### Original goal

**The user's own words, quoted, and immutable across the chain.** This section owns the goal; every
other section is subordinate to it. It is the one thing a chain of save-points loses first, because
each writer serializes the machinery in front of them, the phase, the bundle, the checklist, and
machinery reads as mission to the session that inherits it.

- **Goal (verbatim):** the user's goal statement quoted as they wrote it, with the date they stated
  it. Quote it; never paraphrase, condense, or "clarify". A paraphrase is a re-derivation, and this
  section exists because re-derivation is what fails. Where the goal was never put in one sentence,
  quote the closest thing the user actually wrote and mark it `RECONSTRUCTED`: a reconstruction is a
  defect to settle with them, not a substitute for their words.
- **Amended:** `None.` until the goal changes. It changes only on an explicit statement from whoever
  set it, never because the work went somewhere else. Record an amendment as a new dated verbatim
  quote with the prior goal kept above it, so the chain shows what the goal was and when it stopped
  being that. A writer never amends the goal on its own authority.
- **Opening ask:** the user's opening message of the chain, the words the whole task started from.
  At hop 1 it is quoted verbatim (redacted, at most 15 lines, no bullets; the transcript is the
  full source, so a longer ask is cut, never summarized). At every later hop the line is a
  pointer the script writes: `Opening ask: see <root file> § Original goal`, naming `chain[0]`;
  when the root is a shape-1 file the pointer adds `(shape-1 root, no verbatim ask recorded)`.
  The ask is stored once and never re-derived.
- **Next action serves it by:** one sentence tying the first item of `Remaining actions, in order`
  back to the goal. This couples to §11 deliberately. A reader who stops here has to be able to
  tell whether the work is still pointed at the goal, and a pointer to another section cannot
  answer that.

**Cannot state that sentence? That is drift, and this is where it gets said.** Write what the next
action actually serves, then route it: re-derive an action that serves the goal, or ask whether the
goal has changed. Staying silent is what lets drift run. Nothing else in this document would have
caught it, because every other section describes the work faithfully.

**A successor handoff copies the goal and its amendments; it never restates them.** The write
procedure below makes that a disk read, not a recollection: `new --previous <file>` copies the
goal quote and every amendment off the predecessor unchanged and writes the `Opening ask:`
pointer. The drift-check line is the one part re-answered each hop, because it is about the next
action, which moved.

### Resumption brief

Six lines maximum. The one section a reader may stop at *after* the goal above it.

Carries: when it was written and against which branch or commit, where the work stands in one line,
and the single next concrete action. Name the section that governs that action so a reader wanting
more is routed rather than left searching. It does not restate the goal. §1 owns that, verbatim,
and a six-line onboarding surface is exactly where a goal gets compressed into the process that was
serving it.

The brief names the first action only. It always points at `Remaining actions, in order`, which owns
the full sequence. Otherwise a session that completes the one named action has nothing to go on.

This deliberately restates facts owned below, because it is an onboarding surface on a document read cold.
The six-line cap bounds the drift, and naming each owning section keeps the pointer honest.

Close it with the one obligation the brief cannot carry: an agent about to change anything reads
**Constraints that must hold** first.

### Completion criteria

One line of why the work exists, then each criterion as an observable test with a met/unmet mark.

A criterion nobody can check is not a criterion. Rewrite until a command or a diff settles it.

**Each criterion names the goal-state it establishes, and keeps its observable.** A criterion reads
as a condition the goal in §1 requires, "the repo's docs follow conventions X, Y, and Z", never as
the process step meant to produce it ("phase 3 done", "the bundle merged"). Process framing is what
turns a resumed session onto the machinery: it is satisfiable while the goal is no closer, and it
reports done when the process finished rather than when the work landed.

This stacks on the observability rule; it does not relax it. Goal-framed criteria are harder to
settle mechanically, which is why writers drift to process framing. So each criterion carries
both halves, the goal-state and the command or diff that settles it.

```markdown
- [x] the project's test command exits 0 on the affected projects
- [ ] the retry path is exercised by a test that fails without the fix
```

**Process milestones are recorded subordinate to the criteria, never as criteria.** They pace the
work and cannot define done. Put them under a `Process milestones` sub-heading one level below this
section's own emitted heading, each tied to the criterion it advances.

### Constraints that must hold

Invariants whose violation breaks the work. One testable assertion per line, each followed by the
consequence of violating it.

Only things that would actually break something. A preference is a decision, so it belongs in
section 8.

**A refusal or an owner reservation carries its evidence.** An entry saying a permission rule or
the auto-mode classifier refuses an action, or that the owner reserves a step, names the session it
was observed in, the date, and the denial text verbatim (or the owner's words, quoted). Without
that it is a habit, not a constraint. A resumed session retries a recorded refusal once, in its
documented required shape, before handing the action to the user, then re-tags the entry with the
result or moves it under `Superseded:`. A reservation the owner has since lifted in their own words
moves under `Superseded:` too.

Before closing the section, re-scan for *but*, *except*, *unless*, "the exception is", "the corner
case". Those words mark constraints that emerged mid-discussion and never rose to a top-line
bullet, and an omitted one is exactly what the resuming session ships as a bug. Record how the
re-scan was done on the `Re-scan:` line of section 15, never as a Constraints entry: the
attestation is about this hop alone, and an entry here would be copied forward by every later hop.

**Compaction changes what "the conversation" is.** Detect it from a concrete signal, a compaction
notice or summary turn actually present in this conversation, never inferred from the history
merely feeling short or discontinuous. Compaction can happen mid-session without being the reason
`/session-flow:handoff` was invoked, so check for the signal itself. Once that signal is present, the model-visible conversation is the
summarizer's output, not the original turns, and a scan of what remains cannot find a caveat the
summarizer already dropped. Exactly one of the following must be true when the section closes, and
the `Re-scan:` line of section 15 must say which. Silence on this point reads as the first, so it
is never a third option:

- The re-scan read the lossless on-disk transcript instead of, or in addition to, the model-visible
  conversation, which stays lossless across compaction (the same record the plugin's parser reads:
  `${CLAUDE_PLUGIN_ROOT}/scripts/parse_transcript.py`, paths resolved per retro's
  "Paths"; `/session-flow:running-retro`'s "2. Resolve inputs for the subagent" is a worked example
  of reading it without flooding the current context with the raw record).
- It did not, and the line states so explicitly: "Re-scan: visible conversation only; a
  compaction occurred this session, so pre-compaction turns were NOT re-scanned for buried
  constraints."

```markdown
- The public `IOrderReader` signature is frozen — three downstream repos compile against it.
- Migrations run forward-only; a down-migration corrupts the tenant partition key.
```

### Environment to re-establish

Machine and session state the previous session had and this one does not. One entry per item: what
was running, the exact command that restores it, and the observable that confirms it worked.

Covers branch and worktree, services and ports, environment variables, background tasks, and the
session's task list.

**Claude account.** On shape 3 and later, `new` writes the section's first line,
`- Claude account at handoff: orgId <id>`, from the `orgId` of `claude auth status --json`, or
`orgId unknown (<reason>)` when the read fails. It records that ID only, never the email.
`/session-flow:keep-going` compares it with the account active at resume. Leave the line as `new`
wrote it.

**Worktree claims.** A worktree lock names the session that holds it, and the resuming session has
a new session id, so its claim gate reads this session's lock as foreign. Read
`git worktree list --porcelain` this turn; each `locked` reason containing
`session <this session id> since` is a claim this session holds. Write one entry per such
worktree: its absolute path, this session's id as the old session id, the restore step (run
source-control's `worktree-claim.sh handover <path> --session-id <old> --to <new>` before
`check-enter`, `<new>` being the resuming session's own id, per `/source-control:worktree`), and
the observable (`check-enter <path> --session-id <new>` exits 0). Make the handover the first item
of `Remaining actions, in order` too, so its first words lead the resume prompt's `Next:`
headlines and the resuming session runs it before any write in the worktree. A closing handoff
carries no headlines, so the entry here is its only record. Carry forward a predecessor's entry
whose lock still names the older session id, since this session never took that claim over. No
such lock: say none is held.

**Recurring work and off-thread work.** One entry per item still running, so the resumed session
re-arms it without the user re-pasting a command
([resume procedure](resume.md), which the resume-context hook injects):

- `- [loop] every <interval|self-paced> · since <UTC ISO> · prompt (<L> lines):`, then the loop's
  prompt verbatim on exactly the next `<L>` indented lines (`lines` never inflects);
- `- [cron] <expression> · recurring|once · since <UTC ISO> · prompt (<L> lines):`, then the
  prompt the same way;
- `` - [monitor] <description> · since <UTC ISO> · command: `<cmd>` ``;
- `- [off-thread] <kind> <name>: <state read this turn> · kept because <why>` for each subagent,
  background command, peer session or lane still open, and for each workflow run this session
  dispatched (the handoff skill's `reference/settle-in-flight.md`), or the single line
  `- Off-thread work: none recorded.`, which lets the resumed session skip reconcile.

Enumerate the loops as the engine doc's "Loop-aware re-arm" bullet says (every surviving launch,
none stopped or past the recurring-task expiry). The redaction pass covers these entries; prefer an
environment-variable reference to a secret in a command. A command or prompt that lost text to
redaction ends with `· restore: manual (held a secret; re-create from <source>)`, and the resumed
session never re-arms it. `validate` fails an entry holding `<REDACTED` without that ending, and
warns on a `[loop]` or `[cron]` entry whose `<L>` does not match its indented lines. Keep an
entry's `since` from the hop that first recorded it: a `since` earlier than the `previous_handoff`
file name's `<TS>` marks the entry as carried across more than one hop, `validate` warns on it, and
the resumed session shows its command or prompt and re-arms it only after the user confirms. These
entries replace the below-rail `Re-arm <i> of <n>` block on the full path.

**Plugin changes.** `/clear` is not a plugin reload: a plugin installed, updated, enabled or
disabled during this session reaches the resuming session only after the user types
`/reload-plugins` (what each command does:
[Commands § All commands](https://code.claude.com/docs/en/commands#all-commands)). Write one entry
naming each changed plugin, its version and whether it should now be on or off, the restore step
(the user types `/reload-plugins` after `/clear` and before pasting), and the observable: for a
plugin installed, updated or enabled, a skill from it resolves instead of `Unknown skill`; for one
disabled or uninstalled, its skills no longer resolve. Give the user that step in the below-rail
note the engine doc's "Plugin reload" bullet prescribes. Never write that `/clear` or the resume prompt loads the new version.
Never tell the user to quit and relaunch Claude Code for it either: a skill loaded before
`/reload-plugins` keeps the hooks it registered until `/clear`
([Hooks in skills and agents](https://code.claude.com/docs/en/hooks#hooks-in-skills-and-agents)),
so the restore step's order already loads the new version and its hooks.
No plugin changed: say so.

**Plugin profile.** When `/plugin-profiles:profile` is among the available skills (enabled),
invoke `/plugin-profiles:profile status` via the Skill tool and write its "Start another session
here in this profile with:" line here as the restore entry, as given; with no such line, say no
profile is in force. Otherwise write nothing about plugin profiles.

For the line that reopens the producing session, invoke `/plugin-profiles:profile launch --json`
(if enabled) without a profile name. Pass its non-null `file` to `new --settings-file <file>`.
Use that same settings file on the prompt-only reopen line, including on a profile change.

For a separate session, use the selected profile's [new-session launch](#new-session-launch).

**TaskList.** Branch on which task tools this session has (read its tool list), never on the model
name:

- **`TaskList`:** call `TaskList` before writing this section and render live state, not remembered
  state, in the format below.
- **`TodoWrite` and no `TaskList`:** the checklist is the list in this session's latest
  `TodoWrite` call. Render that list in the format below.
- **Neither:** there is no live task list to capture. Write one line saying this session has no task
  tools, and point at the stage state the session already keeps (the `workflow-checklist.md` or the
  plan artifact) when there is one. Never rebuild a list from memory.

Which task tools exist and which sessions get them are upstream facts we do not restate.

- **Pointer**: when deciding which task tools a session (interactive, background, cloud, or a
  subagent) will have, fetch
  [Task tool availability](https://code.claude.com/docs/en/tools-reference#task-tool-availability)
  live.

Format when there is a list:

| Glyph | Status |
|-------|--------|
| `[x]` | completed |
| `[~]` | in_progress |
| `[ ]` | pending |
| `[!]` | blocked |

````markdown
- [x] Profile update — done; unclear handles investigated.
- [~] Full scan — wave 1 initialized (0/178 complete). Drive the loop in the fresh session.
- [ ] Full pipeline run — collection → dedup → ranking → synthesis.

Recreate before resuming. Run in this exact order (preserves numbering):

```text
TaskCreate(subject="Profile update", description="...")    → status=completed via TaskUpdate
TaskCreate(subject="Full scan", description="...")         → status=in_progress via TaskUpdate
TaskCreate(subject="Full pipeline run", description="...") → status=pending (default)
```
````

The writer cannot know which task tools the resuming session has, so the recreate calls are for a
reader with `TaskCreate`. A reader with `TodoWrite` instead recreates the glyph list in one
`TodoWrite` call; a reader with neither runs no calls: the glyph list is its record of the work,
tracked in the handoff file or a checklist file it already writes.

With 0 active tasks, or all `completed`, say so. There is nothing to recreate.

### Side effects already applied

Persistent, non-file effects a fresh session would otherwise repeat. One line each, and say plainly
that it must not be re-run.

The resuming session is exactly the reader that will re-run a migration because nothing told it not
to.

```markdown
- Migration `20260724_add_tenant_index` is APPLIED to the local database — do not re-run.
- PR #1204 is already open against this branch — push, do not create a second one.
```

### File roles in this work

The role each file plays, and how far its change got. One line per file: path, exactly one role, why
it matters, and a concise summary of the change in one clause, not a transcribed diff.

Roles: modified / still to modify / specification to obey / reference for understanding / test that
must pass / generated, do not hand-edit.

**Summarize; never transcribe.** For work already committed, the commit range is the diff. Name what
the change accomplishes in a clause and point at the branch or commit for the lines.

**Uncommitted or half-finished edits are the exception, and they are why this section carries state
at all.** There is no commit to point at, so say which part is already implemented and working and
which part is not. That state exists nowhere else, and a resuming session that has to re-derive it
from a working tree is doing the rediscovery this document exists to prevent. `Remaining actions, in
order` owns what to do next; this owns where the file currently stands.

```markdown
- `src/Ordering/OrderReader.cs` — modified; retry wrapper added and green (commit `a1b2c3d`).
- `src/Ordering/OrderWriter.cs` — modified (uncommitted, half-done); the retry wrapper is in place
  and passing, the cancellation-token pass-through is stubbed and does not compile yet.
- `tests/Ordering/OrderReaderTests.cs` — still to modify; edge cases uncovered.
- `docs/adr/0012-retry-policy.md` — specification to obey.
```

### Decisions already settled

Closed choices, so the next session does not relitigate them. One entry per decision: the decision
as a one-line claim, then its rationale and what it forecloses. Rationale is a field of the
decision, never a separate list.

If a contract or approved plan on disk already records a decision, reference it rather than
restating it.

```markdown
- Using `Result<T>` instead of exceptions for not-found → railway-oriented style is the project
  default per its CLAUDE.md. Forecloses the exception-filter approach in the handler.
```

### Approaches tried and abandoned

Directions walked and rejected. One entry per attempt: what was tried, what was observed to fail,
and why it cannot be salvaged.

Without this the next session repeats the dead end. Budget detail generously.

A fact about how the system behaves belongs in section 10; a path you walked belongs here.

```markdown
- Wrapping the call in `Polly` retry → the transport already retries, so failures multiplied to
  9 attempts and tripped the upstream rate limit. Not salvageable without disabling transport retry,
  which other callers depend on.
```

### Findings that cost effort to discover

Non-obvious facts about the system that would be expensive to re-derive, and that are neither a
decision nor a failed approach. One entry per finding: the fact as a one-line claim, then where it
was observed: a file, a command's output, an error string.

This is the section that beats compaction. Write it long.

```markdown
- 2026-11-24, as of owner/repo@a1b2c3d: the hook fires twice per Write on Windows, once with a
  normalized path and once raw — observed in `.claude/observability/hooks.jsonl` across 40 events.
```

### Remaining actions, in order

Every action still to take, sequenced. Not just the next one, the whole remainder, so finishing
the first action does not leave the resuming session guessing at the second.

An action is something to *do*. An unknown to resolve is section 12; something you cannot proceed
on is section 13. Cross-reference those rather than duplicating them: an action that waits on a
blocker is listed here in its sequence position, marked as waiting, and named once in section 13.

**When every action waits on a peer or the owner, list the prework that advances them** (review
the peer's PR, check a release's state, pre-verify the condition the wait is for), so the resumed
session does it before going idle. Never write a bare "no action owed" line.

The `Resumption brief` names only the first of these. This section owns the rest. It is the one
place the full sequence exists, so it survives when the brief's single action is done.

```markdown
1. Wire the retry policy into `OrderReader` (spec: `docs/adr/0012-retry-policy.md`).
2. Add the cancellation edge-case tests — the happy path is already covered.
3. Waiting on the staging credential grant: re-run the integration suite against staging (§13).
4. Update the module README once 1-3 land.
```

### Open questions to investigate

Unknowns the resuming session can resolve on its own. One question per entry, each with the probe
that answers it.

If the session cannot answer it alone it is not a question. It is a blocker.

```markdown
- Does the reader honor `CancellationToken` on the streaming path? Probe: cancel mid-enumeration in
  `OrderReaderTests` and assert the stream stops.
```

### Blockers needing an outside decision

Work that cannot proceed without a human, an access grant, or an upstream fix. One line per
blocker: what is stuck, who or what unblocks it, and what to do meanwhile.

```markdown
- Cannot verify the staging path — no credentials for the staging tenant. Unblocks: ops grant.
  Meanwhile: the local integration suite covers the same code path.
```

### Suggested skills

Which skills the resuming session should invoke for the remaining work, each tied to a concrete
remaining item, not generic recommendations.

Use fully-qualified names (`plugin:skill`) and qualify each with "if enabled": the resuming
session may run under a different plugin set, and a missing skill degrades to doing that work
inline.

When no skill maps to the remaining work, write `None — remaining work runs inline`.

### This session

One `did/left` line, about this hop only, in the past tense, then one `Re-scan:` line:

```markdown
did: wrote the re-run test and got it green · left: the staging migration and the double-run check
Re-scan: read the lossless on-disk transcript; no compaction occurred
```

The `Re-scan:` line is the hop's constraints re-scan attestation (the two statements are in
"Constraints that must hold"). It is rewritten each hop and never carried, so a chain holds one.

The separator is a middle dot, `·` (U+00B7), with a space either side; the validator matches
`did: … · left: …` literally. `did` is what landed, `left` is what is still open, both past
tense, no "next", no imperative: this line becomes the `did/left` cell of the successor's
`## Prior sessions` row, where it is read as a one-line record of a finished session, so a `|`
anywhere in it breaks that table and is refused. The current hop never carries a longer summary
of itself: beside the high-resolution sections above, a summary gets read instead of them.

### Prior sessions

One table row per prior hop, in chain order, copied forward verbatim by the script and appended
to, never authored:

```markdown
| date | session id | transcript | did/left | file |
|---|---|---|---|---|
| 2026-09-01T10:00:00Z | <UUID> | /home/<user>/.claude/projects/<slug>/<UUID>.jsonl | did: … · left: … | 20260901T100000Z-handoff-<topic>.md |
```

`new` copies the predecessor's rows unchanged (on shape 3 or later only the newest, so that with the
new row the table holds at most `PRIOR_ROWS_KEPT` rows, per `save_point_schema.py`; older rows stay in the
archive files) and appends the predecessor's own row: its `date`,
`session_id`, and `transcript` from its frontmatter, its `## This session` line as `did/left`, its
filename. A shape-1 predecessor has no `This session` line, so its cell reads
`UNVERIFIED (shape-1 predecessor; brief: <first line of its Resumption brief>)`. Hop 1 writes the
literal line `None (first hop).` instead of a table. The validator checks that the predecessor's
rows (its newest ones, on shape 3 or later) come first, verbatim, and that exactly one row was added.

This table plus the frontmatter `chain:` is how a fresh session sees the whole chain from one
file: high-resolution for the last session (the sections above), one pointer-backed line per
session before it (this table, each row naming the file and transcript to open for more).

### Resume prompt

The final section, always. A new-session handoff records its checkout and start command first.
Then come the copy instruction, the two U+2500 rails with the prompt between them, and the
below-rail lines; when a goal applies, also the goal region (its own instruction line and rail
pair, above or below the resume region). The on-screen rails block is this section, printed by
`save_point.py emit <file>`, never regenerated from the conversation. Every rule about what goes
between the rails (the directive, `Prior session:`, `Handoff origin:`, `Next:`, `Then:`, the
goal region) is owned by [`save-point-resume.md`](save-point-resume.md#emit-the-copypaste-resume-prompt) "Emit the copy/paste resume prompt",
full-path block. `new` writes every line of it except the `Next:` headlines and the optional
goal-region and below-rail slots.

#### New-session launch

A forked side task, a switch to another plugin profile, and a reminder handed to a new local
session at chain close each get one terminal command. For a closing reminder, start a follow-up
handoff with `new --no-previous` and record its trigger and action there. Print the command for
that follow-up. The original handoff keeps `Next: none (closed)`.

- Pass `--start-command` to `save_point.py new` on the handoff for the new session.
  With plugin-profiles (if enabled), pass its `command` as one argument, exactly as returned by
  `/plugin-profiles:profile launch --json`. Reuse the result for the producing profile unless
  the user named another one, in which case request `launch <next profile> --json`.
  Without the plugin, pass the flag alone for plain `claude` and say if a requested profile
  could not be applied. An ordinary same-session handoff keeps its `/clear` instruction.
- The checkout defaults to the producing checkout, or the session's working directory outside
  Git. Supply `--launch-dir <checkout>` when the work belongs in a different checkout. `new`
  records the checkout and command in the `launch` frontmatter list, or an empty list for a
  same-session handoff. `emit` reads that list and prints an error if the checkout is missing.
  Report that error to the user.
- `emit` writes `<handoff stem>.prompt.txt` beside the handoff file. It copies the resume
  region, or, for a goal in either position, `/goal`, one space, then the goal region. The command
  changes to the absolute checkout and passes the file's contents as one initial prompt. An
  unreadable prompt file stops the launch. The user pastes only that command. `fill` and `amend`
  refresh the prompt when they emit. `tidy_work.py clean` keeps or prunes it with its handoff.
- Use the printed form for the session's shell. `emit --shell posix` selects bash, zsh or Git
  Bash. `emit --shell powershell` requires PowerShell 7.3 or newer, and refuses when `claude`
  resolves to a `.cmd` or `.bat` shim, since cmd.exe cuts a multi-line prompt at its first
  newline and expands `%VAR%` text in it. Git Bash calls `pwsh`
  for a PowerShell profile command. For shell quoting and Claude flags, see
  [PowerShell argument passing](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_parsing#passing-arguments-that-contain-quote-characters)
  and the [CLI reference](https://code.claude.com/docs/en/cli-reference#cli-flags).
- For a prompt-only handoff, write the selected redacted region to
  `<memory_dir>/handoffs/<TS>-handoff-<topic>.prompt.txt` after the self-ignore check.
  Include the same `/goal` and space prefix for a goal. Run
  `save_point.py launch <prompt-file> --checkout <absolute checkout>` with the selected
  `--start-command <command>` when available. Print its output. Keep the prompt file alongside
  the other handoff artifacts for recovery.
  In the Python-absent fallback, check the checkout and use the same shell form as
  `_launch_command` in [save_point_launch.py](../scripts/save_point_launch.py).
