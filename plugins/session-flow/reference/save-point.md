# Save-point engine: produce the save-point and the resume prompt

## Contents

- [Where save-points live](#where-save-points-live)
- [Locate the position first](#locate-the-position-first)
- [Choosing the path: full save-point vs prompt-only](#choosing-the-path-full-save-point-vs-prompt-only)
- [Urgent handoff](#urgent-handoff)
- [Redaction pass, mandatory on both paths](#redaction-pass-mandatory-on-both-paths)
- [Claim provenance, mandatory on both paths](#claim-provenance-mandatory-on-both-paths)
- [Original goal, mandatory on both paths](#original-goal-mandatory-on-both-paths)
- [The purpose argument tailors emphasis only](#the-purpose-argument-tailors-emphasis-only)
- [Writing the handoff file (full path)](#writing-the-handoff-file-full-path)
- [Emit the position panel](#emit-the-position-panel)

Companion reference ([`save-point-resume.md`](save-point-resume.md)):

- [Emit the copy/paste resume prompt](save-point-resume.md#emit-the-copypaste-resume-prompt)
- [Markdown surfaces](save-point-resume.md#markdown-surfaces)
- [Detection contract, consumed by `/session-flow:find-handoff`](save-point-resume.md#detection-contract-consumed-by-session-flowfind-handoff)

Shared by `/session-flow:handoff` and `/session-flow:continue-in-background`. This document owns
delivery-agnostic machinery: locating the position, choosing the path, producing the (redacted)
save-point, and emitting the rails resume prompt. The citing skill owns everything after the rails
prompt: its delivery step (`/clear`-then-paste, a background-agent launch, or, where this session
can start another session, a sibling session per [sibling-session-delivery.md](sibling-session-delivery.md))
and its own STOP semantics. Neither skill restates this content; both walk it in order. After the position panel, continue into [`save-point-resume.md`](save-point-resume.md) for the resume prompt, markdown surfaces, and the `find-handoff` detection contract.
A terminal handoff needs only the first of those three. "Markdown surfaces" is for another surface,
and the detection contract is for changing the prompt's format.

## Where save-points live

Save-points are memory-tier, concern-scoped by session. A consumer-declared `memory_dir` (a
working-docs convention in `CLAUDE.md` / `.claude/rules/`) wins as the memory-tier root; save-points always live
at **`<memory_dir>/handoffs/`** (default `.work/handoffs/`), in files named `<TS>-handoff-<topic>.md`
with `TS = date -u +%Y%m%dT%H%M%SZ` (ISO basic, Windows-safe, sortable). A shape-3 hop also
writes one archive file under `<memory_dir>/handoffs/archive/` (structure doc, "Shape 3"), which
is handoff state like the handoff file and is never globbed as a save-point. On the session's first
memory-tier write, verify the resolved memory root's `.gitignore` exists and contains `*`, creating
it (announced) when absent; never edit the consumer's root `.gitignore`.

**Worktree caveat.** A save-point written inside a `git worktree` checkout resolves its memory
root within that worktree, so the handoff file lives there, and dies with `git worktree remove`.
Acceptable only when the worktree completes as a merged PR unit: the work is durable in merged
history by the time the worktree goes. When pausing un-merged worktree work, write the handoff
from the main checkout, or rely on `/session-flow:clean-stop`'s preserve-before-remove step.
Before removing a worktree it inspects ignored content a plain `git status` hides
(`git status --ignored`) and preserves or surfaces anything not reproducible, generated handoff
data included.

## Locate the position first

Before emitting anything, establish where the work stands: if a plan or checklist artifact backs
the work (see the sibling `workflow` skill), read it this turn and name the next unfinished stage.
The resume prompt points at the next stage, not just "continue here". Ground every status claim in
a fresh read, never a prior session's assertion. With no plan artifact, name the next concrete
action from the conversation.

## Choosing the path: full save-point vs prompt-only

**A resume prompt is always emitted.** The only decision is whether to also write a durable handoff
file. Full save-point = prompt + handoff file (the prompt `@`-references the file). Prompt-only
carries its detail inline. A [new-session launch](handoff-body-sections.md#new-session-launch) uses a prompt
file on either path.

**Default: write the file.** Skip it only when no plan artifact backs the work and all of these
clearly hold:

- Remaining follow-ups fit as a short bullet list in the prompt
- The work is straightforward, not exploratory
- No abandoned approaches or hard-won findings worth preserving
- No consequential decision + rationale a future session must not rediscover
- No non-trivial task list to reconstitute
- No invariant a resuming session could violate without noticing
- No side effect already applied that a fresh session would otherwise repeat

The last two are the sharpest, because a short, straightforward remainder is the shape that passes every
other test, and "the migration is already applied, do not re-run" is the fact a prompt-only
bullet list drops. A single one of them forces the full path.

**Tracker short form (`/session-flow:handoff` only).** When a tracker item already holds every
finding, decision and remaining action, and no session state is left to carry, the handoff skill
emits a two-line resume naming the item's URL instead of either path, even when a plan artifact
backs the work; eligibility and shape are in that skill's `reference/tracker-short-form.md`. It is
still the resume prompt, so the rule above holds. Findings not yet on the tracker take the full
path.

Any doubt → full save-point. A wrongly-skipped file loses state the fresh session must rediscover;
a wrongly-written one costs nothing. An explicit method argument overrides auto-detect, but
`prompt` leaves a gap in the session-id chain that `/session-flow:retro` walks (no file, no chain
pointer).

## Urgent handoff

When the [handoff skill selects its urgent path](../skills/handoff/SKILL.md), "Urgent path",
use the full file path in the same turn. The normal file guards and refusal paths still apply.

1. Apply the [redaction pass](#redaction-pass-mandatory-on-both-paths) before each write or emit.
   Run `new`. Record running work and its dependencies in Environment without waiting. List each
   named subagent as `not inspected (urgent)`. Skip subagent output reads and optional profile
   checks. A new-session launch still uses its selected profile's command. Record
   `wip_commit: not applied (urgent)` in the file.
2. Apply the slots in one `fill`, including Reminders, Environment and its recurring entries,
   and the next session's `Next:` actions. On PASS or WARN, paste the rails `fill` returns.
3. On a repairable FAIL, make one repair and run `validate`. If the file still fails, show only
   `UNVALIDATED: <first failing line>` immediately above the copy instruction, outside the copy
   region. Emit the stored rails even on failure. On every verdict, skip the position panel and
   any outcome line or checklist echo and end with the resume prompt.

## Redaction pass, mandatory on both paths

Before writing the handoff file or emitting the resume prompt, sweep everything outbound
for secrets, API keys, tokens, credentials, connection strings, and PII, and redact each hit with
a shape marker (`<REDACTED: API key>`), never the value. Outbound means the body
sections, the TaskList snapshot, the frontmatter, the position panel, and the prompt between the
rails. Save-point output outlives the session: it
sits on disk uncommitted-but-readable, travels to other sessions and machines, and gets read in
contexts the current conversation never anticipated. A value acceptable to see in-session is not
acceptable to persist. This pass gates the write: no artifact or prompt is emitted before it runs.

**Git remote URLs are a named case on that list, and they take a different treatment.** A remote
embeds its credential in the URL's userinfo component (`https://<token>@host/…`), where it reads as
one more path segment rather than as a secret, the shape this sweep is likeliest to walk past. So
every **git remote** URL in the outbound set is checked for an `@` ahead of its host. **Drop the
userinfo and keep the rest. Do not replace the URL with a shape marker. This is a deliberate
exception to the rule above, and it wins for git remote URLs and nothing else.** The general rule
redacts to a marker because the whole value is secret and nothing downstream needs it; here the
opposite holds. The scheme, host, and path are not secret, and recovery needs them:
`Handoff origin:` exists so a resume on another machine can re-resolve the file from the repository it
names, and a `<REDACTED: remote URL>` marker would destroy the identity the line is emitted to carry,
turning a credential leak into a broken recovery. So
`https://<token>@github.com/<owner>/<repo>.git` becomes `https://github.com/<owner>/<repo>.git`,
never a marker. `Handoff origin:` is where such a URL most plausibly appears, and it sits inside the
copy region; `<repo-identity>` in [`save-point-resume.md`](save-point-resume.md#the-directive-path-is-rooted-and-that-is-the-whole-point) requires it stripped at emit time so this pass has nothing left
to catch.

**The exception does not generalize to other credential-bearing URLs.** A connection string such as
`mongodb+srv://<user>:<secret>@<host>/<db>` keeps the general treatment: a shape marker
(`<REDACTED: database connection string>`), not a host-preserving strip. What earns a git remote URL
its exception is that something downstream re-resolves from the surviving host and path; nothing
re-resolves from a database host, so preserving it discloses infrastructure for no recovery benefit.
Strip-and-keep applies where something downstream needs the remainder; everywhere else the marker
still wins.

## Claim provenance, mandatory on both paths

A status claim earns plain statement only when this session verified it: a command run, a file
read, an output observed. Anything inherited, whether a prior handoff's assertion, an issue label,
or a remembered state, carries an explicit `UNVERIFIED (<source>)` marker instead: the resuming session
treats an unmarked claim as fact and builds on it, so an inherited claim is a claim to falsify, not
a fact to forward.

**Verified is not CI-green.** A pushed commit, a "CI is running" observation, or a local test
pass is not a green check. A fix still in CI, merge, or another unreturned check is
`UNVERIFIED (<check>)`, naming the run id, job name, or PR check, never plain "the fix" or
"verified". When the check returns after emit and before `/clear`, `save_point.py amend` folds
its result into the handoff (structure doc, "Shape 3"); one that returns after `/clear` reaches
no handoff, so a pending check written as fact stays wrong. A pending-verification field in the shape is parked:
[`skills/handoff/reference/pending-ci-caveat.md`](../skills/handoff/reference/pending-ci-caveat.md).

This governs both paths, not just the full path's body sections. On the full path it shows up
throughout [`structure.md`](structure.md) and [`handoff-body-sections.md`](handoff-body-sections.md), most visibly the met/unmet marks in Completion criteria.
Prompt-only writes no body sections, so the marker attaches directly to whichever inline
remaining-work bullet carries the inherited status; a bullet that folds in an inherited "done" or
"blocked" without `UNVERIFIED (<source>)` reproduces the exact failure this rule exists to prevent,
with no file left behind for a later review to catch it in.

**In the handoff file, the marker names its settle.** In every section this session writes except
Resume prompt, a line that carries `UNVERIFIED` ends with `(settle: <command or URL>)`, what
settles the claim: `UNVERIFIED (run 123) (settle: gh run view 123)`. `validate` fails a line
without it.

**Write history, not the present.** A claim about code or state that a save-point keeps (the
resumption brief, Observations, Decisions in force, a cumulative entry) carries, in its own text,
the date it was true and, for code, the commit it was true at: `2026-11-24: …`, `as of
owner/repo@<sha>, …`. Never a bare "currently", "now" or "is" about code or state: entries are
carried across hops, and an undated present tense reads as true on every later one. When a fact
changes, write a new dated claim and supersede the old one through its section's own mechanism (a
`Superseded:` line or the `retire` list, structure doc), never by editing it.

## Original goal, mandatory on both paths

The goal in the user's own words travels with every save-point, and a chain of them carries it
forward unchanged. A save-point serializes the machinery in front of it: the phase, the
checklist, the bundle. It then hands the resuming session a mission made of process, which that
session then optimizes faithfully. A save-point preserves state without effort and drops intent
without any signal, and no amount of detail elsewhere replaces it.

On the full path this is body section 1, `Original goal` ([`handoff-body-sections.md`](handoff-body-sections.md#original-goal)), which
also owns the immutability rule and the disk-read copy step a successor handoff runs.
**Prompt-only writes no body sections, so it carries the verbatim goal inline between the rails**,
above its remaining-work bullets. It has no file to point at, and a prompt-only save-point listing
only the follow-ups is the exact shape that loses the goal.

**Amendments travel too.** A bare single goal line is valid only while the goal has no recorded
amendment (`Amended: None.` on the full path). Once an amendment exists, the prompt-only form
carries the original dated quote plus every dated amendment, compact, one line each,
`amended <date>: "<verbatim quote>"` under the original, still verbatim, still copied unchanged on
later hops. The full path preserves that history in §1's `Amended:` field; a prompt-only hop that
collapses it back to a single line discards the record of what the goal was and when it stopped
being that, which no later full-path handoff can reconstruct.

## The purpose argument tailors emphasis only

A citing skill may hand the engine optional trailing purpose text, the invocation's statement of
the next session's intended work (the producer's `[file|prompt] [topic] [purpose...]`
surface, parsed from `$ARGUMENTS`). When present, purpose tailors **emphasis only**, in exactly
three places:

- The **Resumption brief** leads with it: `new --purpose <text>` writes it as the brief's first
  line, `Purpose: <text>`, and the brief's framing opens from it, still inside its six-line cap.
- **Suggested skills** are selected for it: the skills recommended are the ones serving that use,
  each still tied to a concrete remaining item.
- **Remaining actions** are ordered by it, among actions whose order is otherwise free; a genuine
  sequencing dependency still binds, purpose never licenses running an action before one it
  depends on.

**Prompt-only carries the purpose inline. Never discard it.** The three surfaces above are
full-path sections, and prompt-only writes none of them; its delivery can also hand the rails
block to a background agent as the only thing that agent ever sees. So on prompt-only, a stated
purpose travels between the rails as a single `Purpose: <text>` line directly below the goal
quote (and its dated amendment lines, when present) and above the remaining-work bullets, on the
same travels-in-the-prompt-or-not-at-all rationale the Original goal rule above states. The
inline bullets are still ordered by it where ordering is free, but ordering alone cannot carry
it, since with one action left it expresses nothing, so the line is the carrier, not a fallback.
This is content between the rails, not a shape change: every detection-contract signal in [`save-point-resume.md`](save-point-resume.md#detection-contract-consumed-by-session-flowfind-handoff)
(the rails, the copy-instruction line, the `Read @…` directive, the `Prior session:` line) is
untouched.

What purpose may never do:

- It never drops, renames, or reorders the mandatory section set ([`handoff-body-sections.md`](handoff-body-sections.md)'s
  ordered body sections). The structure is the anti-drift contract; every section is still present,
  and one with nothing purpose-relevant to say still says so.
- It never alters the emitted resume-prompt shape: the rails, the directive, the origin line, the
  re-arm notes. That shape is the detection contract in [`save-point-resume.md`](save-point-resume.md#detection-contract-consumed-by-session-flowfind-handoff); changing it for a purpose would be a
  knowing contract break requiring a coordinated `find-handoff` change, which passing a purpose is
  not.
- It never amends the Original goal. A purpose that contradicts the goal is **flagged at write
  time, not silently obeyed**: say plainly that the stated purpose does not serve the recorded
  goal and ask whether the goal has changed. The goal moves only by the explicit dated amendment
  the structure doc's `Amended:` field records, never because a purpose pointed elsewhere.

Absent purpose text, nothing in this section applies.

## Writing the handoff file (full path)

The body sections, the TaskList reconstitute format, and the frontmatter shape (including the
`session_id` and `previous_handoff` chain fields that `/session-flow:retro` walks) live in
[`${CLAUDE_PLUGIN_ROOT}/reference/structure.md`](${CLAUDE_PLUGIN_ROOT}/reference/structure.md) and [`handoff-body-sections.md`](handoff-body-sections.md).
Walk it while writing the file; never write the section list from memory.

That walk is for a file written by hand. A file `new` wrote already holds every section, and each
slot says what goes in it, so fill from its slots. Beside them, read these sections, found by their
headings, and any section a skill step links. Leave the rest of both files:

- [`structure.md`, "Full-path write procedure"](structure.md#full-path-write-procedure), down to its
  "No project root" paragraph: the commands. Outside a git work tree, that paragraph too. After a
  predecessor, "What the writer owns" under
  ["Shape 3"](structure.md#shape-3-handoff-file-and-per-hop-archive) too.
- ["Chain continuity, same task only"](structure.md#chain-continuity-same-task-only) in the same
  file: whether to pass `--previous` or `--no-previous`.
- [`handoff-body-sections.md`, "Constraints that must hold"](handoff-body-sections.md#constraints-that-must-hold),
  for Current rules and the `Re-scan:` line: the evidence a recorded refusal or owner reservation
  carries, and how the re-scan is done. Where it moves an entry under `Superseded:`, use the
  `retire` list.
- ["Environment to re-establish"](handoff-body-sections.md#environment-to-re-establish) in the same
  file: the task-list, claim, recurring-work and plugin entries.
- ["Remaining actions, in order"](handoff-body-sections.md#remaining-actions-in-order) in the same
  file, when every action waits on someone else: the prework to list.
- ["Original goal"](handoff-body-sections.md#original-goal) in the same file, when the goal was
  spread over several messages or the owner amended it.

The rest is for a hand-written file (no Python), a role chain, a shape-2 predecessor or a change
to the format.

**The file is a handoff file plus its archive file, and a script owns its deterministic tier.** This
flow describes the shape `new` writes by default, shape 5.
This flow uses the `${CLAUDE_PLUGIN_ROOT}/scripts/save_point.py` subcommands below, each run through the interpreter
ladder the structure doc's write procedure shows (`"$PY" -X utf8 …`, Python 3.10+, stdlib only):

- `save_point.py memory-root` is read-only and prints the memory root `new` uses when
  `--memory-dir` is omitted: `.work` under the git top level; outside a git work tree,
  `<plugin data>/artifacts`. When neither exists, `new` refuses and asks for `--memory-dir`.
- `save_point.py new --topic <slug> [--memory-dir <root>] [--purpose <text>] (--previous <file> | --no-previous)`
  writes the skeleton with every deterministic field filled (filename and `date:`, `session_id`
  from `CLAUDE_CODE_SESSION_ID`, the resolved `transcript:`, `previous_handoff` and the chain
  position keys, the headings in order, what it carries off the predecessor, the last
  `## Prior sessions` rows, and the whole `## Resume prompt` block except its `Next:` headlines),
  writes this hop's archive file with the predecessor's other sections verbatim, and prints the
  handoff file's absolute forward-slash path. It also prints a `budget:` line on stderr:
  write the slot values to it. Only the `<!-- FILL: <name> — <instruction> -->` slots are the
  model's, and `fill` is what applies them. It never overwrites an existing handoff; it rewrites an archive file only when a retry
  of the same session writes it again. `--shape 2` writes the shape-2 single file instead (the eval and
  projection harnesses build shape-2 chains with it); it refuses a shape-3 predecessor.
- `save_point.py fill <file> --slots <json>` replaces every slot in the file from one JSON object
  keyed by slot name, in a single write. An inline prefix on a slot's line (`**Amended:**`,
  `**Next action serves it by:**`, `did:`, the `left:` separator) is preserved; a multi-line value
  is one JSON string with escaped newlines and lands as those lines in place, each taking the
  file's own line terminator; an optional slot (`goal-first`, `goal-after`, `below-rail`,
  `<section>-new`) left out of the object has its line deleted. Every refusal names the slot or key
  and what to change, and leaves the file byte-identical, so nothing is ever half-applied. It
  fits the handoff file to the cap itself and prints the verdict and the `emit` output. The
  slots JSON lives beside the handoff as `<same stem>.slots.json` and is left in place. `fill`
  never judges a value against its slot's instruction; `validate` is the gate.
- `save_point.py validate <file>` prints PASS/WARN/FAIL lines and exits 0 on pass (shape 1: one
  WARN, exit 0), 1 on a validation failure, 2 on usage, 3 on a `handoff_shape` newer than it
  knows ("read it, do not rewrite it"). A leftover `FILL` slot, a prefixed `previous_handoff`, a
  non-UUID `session_id`, a stated `transcript:` that does not exist, a heading out of order, a
  non-U+2500 rail, more than five `Next:` lines, a `|` in the `did: … · left: …` line, and a
  dropped predecessor entry are all failures. `--strict-transcript` turns the honest
  `unresolved (…)` transcript from WARN into FAIL (the acceptance harness passes it). It also runs
  a WARN-only secret-shape scan; the model rules on each hit under the redaction pass above. On a
  shape-3, shape-4 or shape-5 file it also checks the carry against the predecessor and both archive files, and
  the size; each FAIL line names the fix.
- `save_point.py emit <file>` prints the `## Resume prompt` section body verbatim (heading
  excluded, leading and trailing blank lines trimmed) and exits 1 on a shape-1 file (no section,
  says so) or a file that still carries a `FILL` slot (an unfinished skeleton is never emitted).
  A shape-3 file over the Read page cap still emits, with a `FAIL:` notice on stderr.
  When the stored `Read @` path is not the file's own real path (a file preserved out of a removed
  worktree) it warns on stderr and substitutes the current path on stdout only; the file is never
  rewritten.
- `save_point.py amend <file> --json <path>` folds an event that arrives after emit into a
  filled shape-3, shape-4 or shape-5 tip file. The JSON object takes any of `sections` (`{title: body}`, replacing
  written sections), `append` (`{title: [lines]}`, adding lines to Original goal or Direction
  changes), the `fill` keys `goal-new`, `trail-new`, `rules-new` and `preferences-new` (one
  string, adding its lines below a section's last line, so one new rule needs no section
  rewrite), `retire` (`[{ref, reason}]`, as `fill` takes it), `next` (new `Next:` lines) and
  `floors` (raising id floors only). It appends what it replaces to this hop's file, validates
  before it writes, prints the verdict and then the `emit` output, and never blocks on a size
  finding. It refuses a no-op, a carried section other than `Next:`, an unfilled skeleton and a
  file that is not the chain's tip (naming the successor's `amend` command); `amend --help` lists
  the keys. Same-session `new` refuses to rewrite an archive file that holds amended or retired
  content, so `amend` is the only way to fold a late event in. On a role chain, `fill` and
  `amend` also write the standing-rules file and the retired-entries index
  (structure.md, "Role chains: the standing-rules file" and "The retired-entries index").

The rails on screen are the `emit` output, so the file is validated before the prompt exists on
screen and the two cannot disagree ([`save-point-resume.md`](save-point-resume.md#full-path-only-the-block-is-validated-stored-and-printed-never-regenerated), "Emit the copy/paste resume prompt", full-path block).

`new` never overwrites, so there is no "extend an earlier turn's write" path: a skeleton that an
earlier turn left unfinished (compaction mid-fill) stays on disk carrying `FILL` slots, is never
emitted, and a fresh `new` writes a new timestamped file beside it. Legacy shape-1 files are read
and never rewritten. The script is read-only on the repository except the handoff file and archive
file it creates; the self-ignore guard is the skill's own bash step (structure doc), which `new` verifies
and refuses without.

## Emit the position panel

An [urgent handoff](#urgent-handoff) skips this section.

A save-point is written for the next session, but a human reads the turn that produces it, and at
that moment they decide two things the save-point never tells them: whether this is a sane place
to stop, and whether the work is still pointed where they wanted it. Everything needed to answer
both was already established by "Locate the position first" and the sections above; without this
step it is all filed into the handoff document, whose stated reader is a session with no prior
context, and on prompt-only it is written down nowhere. The panel renders that state for the
operator.

**It restates; it never discovers.** Every line comes from what this turn already established. A
fact not good enough for the file is not good enough here, and the panel never triggers a read the
save-point did not already need. That separates it from `/session-flow:orient`, which sweeps
durable and off-thread state on demand; this is the free exit-side view.

**One call is exempt, and only one:** the `TaskList` fetch a forced prompt-only save-point never
made (unit ladder, rung 4), in a session that has the task tools. It reads the session's own task ledger rather than the world outside
the conversation, so it cannot turn the panel into an orientation sweep, which is the thing this
rule exists to prevent. Nothing else is exempt: no `gh`, no ledger re-read, no artifact this turn
has not already opened.

**Shape: a vertical rail, one unit per line:**

```text
**You are here**

  [x] Phase 1: discovery
  [x] Phase 2: engine
▸ [~] Phase 3: wiring            you are here
  [ ] Phase 4: evals
  [ ] Phase 5: docs

2 of 5 phases complete · completion criteria 4/7 met (2 UNVERIFIED)

Done this session: retry wrapper landed and green (a1b2c3d); OrderWriter stub does not compile yet.
Where we are: mid Phase 3, blocked on that stub.
Up next: finish the cancellation pass-through, then Phase 3 edge-case tests (§11 owns the rest).
```

**Every line stands alone. Nothing wraps.** One unit per line, and each of the three blocks is a
single line. When a line runs long, tighten the wording; never continue it onto an indented second
line. The rail is vertical rather than a `→`-chained row because a horizontal rail wraps at
whatever width the terminal happens to be, and the wrap orphans the position marker from the unit
it marks, destroying the one thing the panel exists to show.

Status glyphs are the ones [`handoff-body-sections.md`](handoff-body-sections.md#environment-to-re-establish) already uses for the TaskList snapshot
(`[x]` completed, `[~]` in progress, `[ ]` pending, `[!]` blocked), so a reader who has seen a
handoff file needs no legend. The `▸` gutter marker and the trailing `you are here` label are the
only additions.

**Above 8 units the middle elides; the panel never scrolls.** Keep the first two units, the current
unit with one neighbor either side, and the last one, replacing each dropped run with a `… N more`
line. A map keeps its ends and its "you are here" and drops the middle, readable at a glance. A
rail long enough to scroll is one the operator will not read.

The whole panel is capped at 16 lines, blocks included.

**The count is of completed units, and an in-progress unit is not one.** The example above reads
`2 of 5` with a `[~]` third phase for that reason: `[~]`, `[ ]`, and `[!]` all count against the
total, and only `[x]` counts toward it. Rounding the current unit up is the one arithmetic a
progress read is most tempted into and least allowed. It reports work as landed while the operator
is looking at the line that says it is not.

### Resolving the units

Units are whatever this work is actually divided into, which is why the panel reads differently on
different tasks. Take the first that applies, and name the unit kind in the rail so the operator
knows what they are looking at:

1. Workflow-checklist stages: the stage ledger at `<memory_dir>/<slug>/` the sibling `workflow`
   skill maintains.
2. Phases named by a backing plan, spec, or PRD: the artifact "Locate the position first" already
   read this turn.
3. An issue chain: the parent work-item and its sub-issues.
4. Live `TaskList` items, **full path only, where they are already fetched** for
   [`handoff-body-sections.md`](handoff-body-sections.md#environment-to-re-establish)'s `Environment to re-establish`, so the panel spends nothing on
   them. Prompt-only walks no body sections and so makes no such call: skip this rung there and
   fall through to 5. That costs almost nothing, because "no non-trivial task list to reconstitute"
   is one of the criteria that selects prompt-only in the first place ("Choosing the path"). A
   session with a task list worth drawing was supposed to be on the full path. When prompt-only was
   forced by the explicit `prompt` argument, so that criterion was never tested, make the one
   `TaskList` call rather than guessing from the conversation. A session with `TodoWrite` instead
   reads the list from its latest `TodoWrite` call; one with neither has no live list on either
   path: skip to 5 ([handoff-body-sections.md](handoff-body-sections.md#environment-to-re-establish)'s tool-presence branch).
5. Completion criteria, as the units of last resort.
6. **None of the above: emit no rail.** Give the three blocks as prose and say plainly that the
   work has no delineated units. **Never invent phases to have something to draw.** A fabricated
   rail reads as a plan that exists, and the operator will resume against it.

### Rules the panel inherits

- **Claim provenance** ("Claim provenance, mandatory on both paths") governs it. An inherited
  status carries its `UNVERIFIED (<source>)` marker, and the completeness line says how many of its
  marks are unverified. A bare count reads as measured when it is partly remembered.
- **Redaction** ("Redaction pass, mandatory on both paths") sweeps it with everything else
  outbound. The panel is screen output, and screen output is copied, pasted, and screenshotted.
- **Divergence is surfaced, not resolved.** Where the rail and the durable record disagree, say so
  in one line and point at `/session-flow:reanchor`; do not pick a side inside the panel.

### The panel never gates the rails prompt

If the units will not resolve, a count cannot be grounded, or anything else about the panel is
uncertain, emit an abbreviated panel, or none, saying so in a line, and continue immediately to
the rest of the response. The panel is a courtesy; the rails prompt is the deliverable, and the one
observed failure mode of this whole engine is a turn that ends before that prompt reaches the screen
(the citing skill's gotchas). Nothing added here may become a new reason to reach that ending.

Where the panel sits in the response belongs to the citing skill, which owns its own output order.

Continue to [Emit the copy/paste resume prompt](save-point-resume.md#emit-the-copypaste-resume-prompt) in [`save-point-resume.md`](save-point-resume.md).
