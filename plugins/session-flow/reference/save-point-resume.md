# Save-point engine: resume prompt, markdown surfaces, and detection contract

Companion to [`save-point.md`](save-point.md) (which owns destination resolution, position lookup, path choice, urgent handoff, redaction pass, claim provenance, original goal, purpose tailoring, full-path file writing, and the position panel).

## Contents

- [Emit the copy/paste resume prompt](#emit-the-copypaste-resume-prompt)
  - [Full path only: the block is validated, stored, and printed, never regenerated](#full-path-only-the-block-is-validated-stored-and-printed-never-regenerated)
  - [The directive path is rooted, and that is the whole point](#the-directive-path-is-rooted-and-that-is-the-whole-point)
- [Markdown surfaces](#markdown-surfaces)
- [Detection contract, consumed by `/session-flow:find-handoff`](#detection-contract-consumed-by-session-flowfind-handoff)

## Emit the copy/paste resume prompt

**Copy-region clarity (both paths), dashed rails per region, no fence:**

- Each region sits between two full-width `─` (U+2500) rails: top rail, text, bottom rail. Use
  literal `─`, not markdown `---` (turns the adjacent line into a heading) and not a code fence
  (the user copies the text between the rails, not fence markers). This is the terminal's form and
  the form the file stores; a surface that renders markdown prints it differently ("Markdown
  surfaces").
- The only thing between a region's rails is its text, with no labels and no padding lines.
  Commentary sits above the top rail or below the bottom rail, never between.
- One plain-language instruction sits directly above each region's top rail. The resume region's is
  "`/clear`, then copy everything between the dashed lines:". A goal region has its own, below.
  For a [new-session launch](handoff-body-sections.md#new-session-launch), show the terminal command above
  both copy regions. It supplies the initial prompt in one paste. The copy lines stay available
  for recovery. If the checkout is missing, report the launch error.
- **Goal region:** when a goal applies, the prompt holds a second railed region for it, unless
  the condition check below omits it. A goal
  applies when the user asked for a fresh goal, or when a `/goal` is active in the producing
  session. Active means a `/goal` establishing or re-arming call earlier in this conversation with
  no later stop/completion, not "infer from conversation" prose; `/clear` destroys an active goal,
  so this region is how the next session gets it back. With no goal, the prompt is the single
  resume region and nothing in this bullet applies.

  The region, top to bottom:

  1. The fixed instruction line, on one line: ``Type `/goal ` (with a trailing space), then paste
     everything between the dashed lines. Confirm the `◎ /goal active` indicator appears after you
     send it; if it is missing, redo it:``
  2. The top rail.
  3. The goal's condition text, verbatim from the `/goal` call or the user's request. No line
     between any rails starts with `/goal`: the user types the command, and the region holds the
     condition only.
  4. Full path: the resume region's `Read @…` directive line, byte for byte. Setting a goal starts
     a turn at once with the condition as the directive, so the goal paste has to carry the resume
     pointer itself. Prompt-only: the verbatim goal quote with its dated amendment lines
     ("Original goal, mandatory on both paths") in its place, since there is no file to point at
     and so no `Read @` line.
  5. The bottom rail.

  Everything between the goal region's rails, lines joined by newlines, stays within the documented
  condition limit. Over it, shorten the condition text; the directive line stays whole. Record:
  the claims are that a condition holds up to 4,000 characters, that setting a goal starts a turn
  at once with the condition as the directive, and that a `◎ /goal active` indicator shows while it
  is active; basis <https://code.claude.com/docs/en/goal#write-an-effective-condition> ("The
  condition can be up to 4,000 characters") and <https://code.claude.com/docs/en/goal#set-a-goal>
  ("Setting a goal starts a turn immediately, with the condition itself as the directive"; the
  `◎ /goal active` indicator); as of 2026-10-18; recheck when either section changes the limit,
  the start-a-turn behavior, or the indicator text. This is the one place the limit is stated.

  **Check the condition before emitting the region.** The goal evaluator does not call tools, so
  it judges only what the conversation shows, and the next session's conversation holds none of
  this one's output. Two checks follow, on both paths:

  1. **Conversation-bound wording.** When the condition ties its proof to the producing
     conversation ("in the transcript", "in this conversation", "shown by output you produced",
     "output you produced", or a close variant), put a warning line above the goal region's
     instruction line; on the full path it goes in the `goal-first` or `goal-after` slot value
     directly above the fixed goal instruction line, so `emit` prints it. In `goal-first` it is
     the value's first line; in `goal-after` it comes after the value's leading newline, so the
     blank line below the resume region's bottom rail stays. It says the next session must re-produce every earlier proof before the
     goal can be met, and suggests rewording the proof as "at commit `<sha>` or in
     `<evidence file>`, shown in the conversation", with this session's commit or evidence file
     filled in. The condition between the rails stays verbatim; a rewrite goes in only when the
     user approves it, since only the person arms a goal.
  2. **Nothing left but the user's decisions.** When every criterion in the condition is met,
     each at a commit SHA or file path this save-point records, and every remaining action is a
     decision only the user can make, omit the goal region. Below the resume region's bottom rail,
     say the goal region was left out because its criteria are met at the recorded commit or file,
     and list the pending decisions. A criterion met only by this session's say-so, or one that
     still needs a command run, keeps the region.

  **A flagged goal is re-drafted at resume, never armed by the model.** When check 1 fires on the
  full path, also make the first remaining action `Re-draft the carried /goal condition: <reason>`.
  The resumed session drafts a new condition with `/planning:draft-goal-condition` (if enabled;
  otherwise it states the reason and a suggested rewording), offers it once in its first reply and
  goes on with the work. If the user neither takes nor rejects it, the carried goal stands; the
  next handoff runs the check again and flags it again only if it still fails.

  Record for the evaluator claim: basis
  <https://code.claude.com/docs/en/goal#evaluation-model-and-cost> ("It
  does not call tools, so it can only judge what Claude has already surfaced in the
  conversation"); as of 2026-10-29; recheck when that section says the evaluator reads files or
  runs commands.

  **Order follows what the user asked for.** The region for the payload the user asked for comes
  first, so a fresh-goal request puts the goal region above the resume region. When the user asked
  only for a handoff and the goal is merely carried over from an active `/goal`, the resume region
  comes first and the goal region second. The file cannot record which was asked, so order is a
  producer rule, not a validated one. The regions are alternatives, one paste per fresh session:
  the goal region arms the goal and starts the continuation in one message, the resume region
  continues without a goal. Each has its own instruction line, and a blank line separates the two.

  **Prompt-only emits the same two regions**, and runs the same condition check. The goal region
  carries the condition and the inline goal quote and no `Read @` line; the resume region is the
  prompt-only prompt as before.

  On the full path the file's `## Resume prompt` section stores both regions in the emitted order,
  through the optional slots `goal-first` (above the resume region) and `goal-after` (below it).
  Fill the one the order calls for with the whole region, and leave the other out.

  When no `/goal` call is found and the user asked for no fresh goal, omit the region and note
  below the bottom rail: "if a goal was active, type /goal and a space, then paste the condition."
- **Plugin reload:** when the structure doc's "Plugin changes" entry names a plugin, put a note
  below the bottom rail, ahead of any `/loop` re-arm block: "a plugin changed this session
  (`<plugin> <version>`): after `/clear`, type `/reload-plugins`, then paste the block above."
  Prompt-only, which has no Environment section, names the plugin and version in that note alone.
- **Where recurring items go.** On the full path, each surviving loop, cron task and monitor is an
  entry under the handoff file's `Environment to re-establish`
  ([handoff-body-sections.md](handoff-body-sections.md#environment-to-re-establish)), and the resumed session lists its
  scheduled tasks and re-arms what is missing itself ([`resume.md`](resume.md)). The below-rail
  `Re-arm <i> of <n>` block described next is retired for new files; `find-handoff` keeps reading
  it from older ones. The rules below still decide which loops count as surviving, and their
  list-first step is the one `resume.md` runs. Prompt-only, which has no file, carries the same
  entries as one `Re-arm:` bullet between the rails, each entry in the Environment entry shape.
- **Loop-aware re-arm (older files and prompt-only):** running under `/loop` means this session's own
  `/loop [<interval>] <prompt>` launch turns earlier in the conversation with no later stop (`Esc`, a
  `ScheduleWakeup` call carrying `stop: true`, or, for a fixed-interval loop, a turn in which Claude
  cancelled it, since `Esc` does not stop one), not "infer from conversation" prose. A subsequent
  `ScheduleWakeup` reschedule call (`stop` absent or `false`) corroborates self-paced mode. On Claude
  Code 2.1.319 or later, a self-paced loop counts as stopped once a finished iteration made no
  reschedule, unless `CLAUDE_CODE_LOOP_KEEPALIVE=1` is set; the iteration in progress still counts
  as active (pointer: the
  [2.1.319 changelog](https://code.claude.com/docs/en/changelog#2-1-319) and
  <https://code.claude.com/docs/en/scheduled-tasks#stop-a-loop>, as of 2026-11-07; recheck when
  that section drops its fallback-wakeup sentence). On the loop's first iteration no reschedule has
  fired yet, so its absence is not evidence of anything. Starting a fresh conversation clears every
  session-scoped scheduled task
  (<https://code.claude.com/docs/en/scheduled-tasks#limitations>), so a resume prompt that says
  nothing about the loop runs the continuation once and silently loses the recurring behavior, the
  same failure class `/goal` re-arm exists to prevent.

  **Enumerate every surviving loop, and only the surviving ones.** A session can hold many
  scheduled tasks at once (pointer: <https://code.claude.com/docs/en/scheduled-tasks#manage-scheduled-tasks>),
  so treat the launch turns as a set, not a single find: `/clear` takes them all, and a note that
  re-arms one silently drops the rest. Two conditions retire a launch from that set. A later stop for
  that specific loop, as above. And elapsed time: a recurring task expires a fixed period after creation
  (read the period live at <https://code.claude.com/docs/en/scheduled-tasks#recurring-task-expiry>), so a launch turn older than
  that is already gone on its own. Reading it as active would have the note resurrect a schedule the
  operator's session had already stopped running. Emit one re-arm message per loop left standing, and
  nothing at all when none is.

  **The re-arm is a second message, and it carries the original loop prompt, never the resume
  directive.** `/loop` re-runs the prompt it was given on *every* iteration
  (<https://code.claude.com/docs/en/scheduled-tasks#run-a-prompt-repeatedly-with-%2Floop>), and a
  save-point is an immutable record of one moment. Wrapping the resume directive in `/loop` would
  therefore make every later tick re-read that frozen file and replay a remainder already done.
  The loop would stop doing its actual recurring job. So the rails block stays exactly what it is on
  every other path (the resume directive, unwrapped, bootstrapping the continuation once), and the
  note below the bottom rail reads: "this session was running under `/loop`; after pasting the block
  above, list this session's scheduled tasks, and only if this loop is not among them, send
  `/loop [<interval>] <original prompt>` as a separate message to re-arm it", quoting
  the interval and the prompt verbatim from the launch turn, self-paced meaning no interval token,
  and listing one such message per surviving loop, since a command is recognized only at a message's
  start and two cannot share one. Order matters and is stated in the note: bootstrap first, re-arm
  second, because the re-armed loop's own first iteration must not run before the continuation it is
  resuming into. When no launch-turn signal is found, say instead: "if a loop was active and is not
  among this session's scheduled tasks after pasting the block above, re-arm it with
  `/loop [<interval>] <the prompt you originally launched it with>`." The list-first step holds on
  every path, `/clear`-and-paste and `claude --resume` alike: which tasks a resume restores is
  upstream behavior (pointer: the Limitations link above), so the note never assumes a loop died or
  survived, and re-arming one that came back would schedule it twice.

  **Delimit the re-arm entries; a verbatim prompt can be several lines long.** The prompt is quoted
  exactly as the operator typed it, and a message can carry newlines, so an entry is not reliably
  one physical line and "the next line that stops looking like a re-arm" is not a boundary a
  consumer can trust. It truncates the first multi-line prompt it meets and swallows the entries
  after it. Give the block real edges instead:

  - Head each entry with a literal `Re-arm <i> of <n> — <L> lines:` line, then the entry body on
    exactly the next `<L>` lines. `<n>` is the number of surviving loops; `<L>` counts the body
    lines only, never the header. The word `lines` does not inflect: a one-line entry still reads
    `1 lines`, because a parser should not have to know English plurals to find a boundary.
  - **`<L>` is the boundary, and it is a length, not a pattern.** No marker, sentinel, or
    "looks like a re-arm" test can bound a region whose content is reproduced verbatim: whatever
    string is chosen, a prompt is allowed to contain it, and the delimiter then fires inside the
    payload. Counting lines is the only rule that cannot collide with what it delimits, so a prompt
    holding a blank line, a dashed rail, or the literal text `Re-arm 2 of 3` passes through intact.
  - `<n>` is not needed to find the entries, since the lengths already do that, but it makes recovery
    self-checking: a consumer can prove it holds the whole set instead of hoping so.
  - Put the re-arm block last in the message, after the paste-condition note, so the entries are
    contiguous and nothing interleaves them.
  - The no-launch-signal fallback is a single entry with the same header, so a consumer parses one
    shape rather than two.

  Changing this shape is a knowing break of the detection contract below, and must move
  `find-handoff` with it.

  **The note is conditioned on the paste, not on the citing skill.** Re-arming exists only because
  `/clear` destroys the session-scoped schedule, so a delivery that never clears needs none: a
  successful `/session-flow:continue-in-background` launch hands the rails prompt straight to a
  detached agent, clearing nothing, and the loop stays armed on the session still sitting there.
  But the engine emits this prompt before that skill runs its dirty-tree gate or its launch, and
  both can fall back to the standard `/clear`-then-paste instruction, so the delivery path is not
  yet knowable here, and keying the note off the citing skill's identity would drop the re-arm on
  exactly the fallbacks that do clear. Word the note conditionally instead, so it is correct
  whichever way delivery resolves: "this session was running under `/loop`. **If you paste this
  block after `/clear`** (including the fallback when a background launch is refused or fails),
  list this session's scheduled tasks, and only if this loop is not among them, send
  `/loop [<interval>] <original prompt>` as a separate message afterwards to re-arm it; a
  background launch that succeeds clears nothing, so the loop keeps running here and needs no
  re-arm." Transferring the loop into the launched agent is deliberately not done: that would arm a
  recurring schedule inside a detached session the operator is not watching, which is a new
  behavior to decide on its own merits, not a side effect of writing a save-point. A started
  sibling session is the same case: nothing is cleared, the loop stays armed here, and the new
  session does not re-arm it.
- **Combining both:** a command is recognized only at the start of a message
  (<https://code.claude.com/docs/en/commands>), so neither re-arm can ride inside the other's prompt
  argument. Text after the command name is just more of that argument, not a second command
  invocation, and would silently fail to arm. Each is therefore its own message. The `/goal` is the
  user's own typed command followed by the goal region's paste (a goal is session-scoped and
  evaluated after every subsequent turn regardless of what invoked it, so arming it first covers
  the loop's later iterations too); the `/loop` re-arm follows as the separate message described
  above. Where a loop note says "the block above", a two-region prompt means whichever region was
  pasted. On prompt-only, the verbatim goal quote, with its dated amendment lines, sits above the
  remaining-work bullets in the resume region, per "Original goal, mandatory on both paths".

Full-path shape (live: bare `─` rails, no fence; shown inside a fence here for display; the
`Next:` headlines and the goal condition are illustrative; the goal region appears only when a goal
applies, and with no goal the output starts at the `/clear` line):

```text
Type `/goal ` (with a trailing space), then paste everything between the dashed lines. Confirm the `◎ /goal active` indicator appears after you send it; if it is missing, redo it:

──────────────────────────────────────────────────────────
Every call site of OrderReader uses the retry policy and the project's test command exits 0 with the cancellation edge cases covered.
Read @<handoffs-dir>/<TS>-handoff-<topic>.md, confirm its Original goal still governs the remaining next steps, raise its due Reminders, then continue them and re-establish its Environment last. For the next save-point invoke /session-flow:handoff via the Skill tool; never write a handoff file free-hand.
──────────────────────────────────────────────────────────

`/clear`, then copy everything between the dashed lines:

──────────────────────────────────────────────────────────
Read @<handoffs-dir>/<TS>-handoff-<topic>.md, confirm its Original goal still governs the remaining next steps, raise its due Reminders, then continue them and re-establish its Environment last. For the next save-point invoke /session-flow:handoff via the Skill tool; never write a handoff file free-hand.
Prior session: <UUID>.
Handoff origin: <remote URL, userinfo stripped> <repo-relative path>
Next:
Wire the retry policy into OrderReader
Add the cancellation edge-case tests
Then: /testing:write
──────────────────────────────────────────────────────────

Or reopen the producing session in place: `claude --resume <UUID>`.
```

### Full path only: the block is validated, stored, and printed, never regenerated

These steps validate and emit the durable handoff. Prompt-only delivery has no handoff document
to validate.
For an [urgent handoff](save-point.md#urgent-handoff), use its repair limit and failure banner.

- **The verdict decides which rails are pasted.** `fill` writes the file, then prints its
  `validate:` verdict line (ending in `deliverable` or `not deliverable`, above the rails in `fill`
  and `amend`, and as the last line of `validate`) and the rails, whatever the verdict.
  **Stop on `deliverable`**: PASS, WARN-only, `UNVALIDATED`, and `OVER-CAP`-only runs are
  deliverable, WARNs never block delivery, and the rails `fill` printed are the block to paste.
  On `not deliverable` (FAIL), the rails `fill` printed are not the resume prompt yet: apply
  each finding's remedy line with the Edit tool and re-run `validate`, at most three attempts
  total, and **stop after one unchanged repeat of a FAIL**, then paste the `emit` output. Size is
  the exception, settled by `fill`: an over-budget slot is rewritten once, in the second `fill`
  call its refusal asks for, and a `slot_size` FAIL that `validate` reports after that is final
  and quoted, never edited around; an `OVER-CAP` line never withholds the rails, and is acted on
  only as its remedy says, never by cutting binding text. Quote the outcome in the citing skill's
  outcome lines or checklist (`validate: exit 0`, WARN lines listed).
- **Three failed attempts do not withhold the rails.** The observed failure class is an operator
  left with nothing to paste, and "A resume prompt is always emitted" wins: print an
  `UNVALIDATED: <validator output>` banner above the copy instruction (outside the copy region, so
  the detection contract below holds), mark the outcome line or checklist box
  `validate: FAILED`, and still emit the rails from the file's `## Resume prompt` section. Never
  green-silent.
- **The on-screen block is the `emit <file>` output pasted verbatim.** Each region's copy
  instruction, top rail, text and bottom rail, the below-rail `claude --resume` line, and any
  notes, exactly as printed, never retyped, reflowed, or regenerated from the conversation. The file's
  `## Resume prompt` section and the screen are byte-equal by construction, which is what lets
  `find-handoff` rung 1 recover the prompt from the file alone and `continue-in-background` launch
  from it. Python absent: emit the section by hand from the file, still verbatim.
- **The directive is fixed text.** `Read @<absolute path>, confirm its Original goal still governs
  the remaining next steps, raise its due Reminders, then continue them and re-establish its
  Environment last. For the next save-point invoke /session-flow:handoff via the Skill tool; never
  write a handoff file free-hand.` The second sentence is the successor's license to write
  handoffs: through the skill only. The "raise its due Reminders" and "re-establish its
  Environment last" clauses are the fallback for a session the resume-context hook does not reach
  (the setting off, or an older plugin); with the hook on, the procedure it injects,
  [`resume.md`](resume.md), says how. `validate` checks only the license clause, so an older
  file's shorter directive still passes. The
  "then execute `/<skill>`" swap the prompt-only rule below allows is expressed on the full path by
  the `Then:` line instead, so the directive never changes shape.
- **`Handoff origin:` has one form:** `Handoff origin: <remote URL, userinfo stripped> <repo-relative path>`,
  two whitespace-separated slots, a slot that contains whitespace double-quoted. The script
  computes both at write time from the repository the file was actually written into: the
  `origin` remote sanitized per `<repo-identity>` below, else the root directory name; and
  `<repo-relative path>`, the file's path relative to that repository's root
  (`<memory_dir>/handoffs/<TS>-handoff-<topic>.md` with the relative memory root, `.work` by
  default; never the absolute `<handoffs-dir>` form line 1 uses), or the absolute path on the
  no-project-root branch. The value is stored, inside the file's `## Resume prompt` section, and
  nowhere else.
- **`Next:` carries headlines, not detail.** The line `Next:` followed by 1 to 5 plain lines, one
  headline per line, no bullets, no blank lines, each the first words of an item from
  `Remaining actions, in order`. Headlines yes, detail no: the file `@`-referenced on line 1 holds
  the sequence, and the between-rails text is what a resuming session or a background agent sees
  first. The last headline may be `Then: /<one skill>`, the fully-qualified skill the next stage
  starts with, at a stage boundary only, never mid-stage. A closing handoff is written by giving
  `fill` the `next` value `Next: none (closed)` exactly: `fill` puts that text on the `Next:` line
  and deletes the slot line, so the closed form carries no headlines. The validator refuses a
  sixth line, a bullet, and a `Then:` that is not last.
- **Below the bottom rail, first line:** the sentence `Or reopen the producing session in place:`
  followed by `claude --resume <UUID>` in a code span and a period, the alternative to
  `/clear`-and-paste when the producing session is still worth reopening. A session started with
  `--settings` adds `--settings "<file>"` after the UUID inside the code span, since a resumed session does not
  keep `--settings`. The no-goal-found and plugin-reload notes
  the rules above prescribe follow it, unchanged in shape (a file older than the Environment
  entries also carries its `/loop` re-arm block here); it is
  outside the copy regions and outside the detection contract.

### The directive path is rooted, and that is the whole point

`<handoffs-dir>` is the **absolute** path of the directory the write step actually used: the
resolved `<memory_dir>/handoffs/` (default `.work/handoffs/`) with the root it hangs off rendered
in front of it. Never emit a default the file was not written to, and never emit the relative
segment alone.

A rootless `@.work/handoffs/…` resolves against the *resuming* session's cwd, which is not
guaranteed to be the root of the repository the work happened in. The producer may have written
into a repo that is not cwd's project root, and the resuming session may sit in a subdirectory of
the right repo or in a different repo entirely. When the wrong root happens to contain its own
`.work/handoffs/`, the failure presents as "the file is missing" rather than "the path has no
root", which is the most expensive shape to diagnose. Rooting the path removes the resolution step
that can be wrong. On the no-project-root branch handoffs land under `${CLAUDE_PLUGIN_DATA}/artifacts/handoffs/` with
the absolute path announced prominently, and absolute is already what this engine does wherever a
relative path has no anchor.

**Render it forward-slash normalized**, as `/home/<user>/src/<repo>/.work/handoffs/…` on a POSIX
host and `D:/repos/<owner>/<repo>/.work/handoffs/…` on Windows, never with backslashes: the directive
survives into transcript JSONL, where a backslash is escaped again, and `find-handoff` greps that
record.

**The `@` is an accelerator, not the mechanism.** An `@` reference pre-loads the file it names; which
path forms expand is read at
<https://code.claude.com/docs/en/common-workflows#reference-files-and-directories>, which documents no
drive-letter or whitespace-bearing form, so treat expansion as
unverified for those: the same line states the absolute path in full either way, and a resuming
session that sees no expanded content reads the path directly. Write the directive so it is
actionable without expansion. That is what makes rooting a strict improvement over the rootless
form rather than a trade.

**`<repo-identity>` keeps the prompt usable off this machine.** An absolute path is machine-local,
and a save-point's own "When to invoke" includes sharing state with another machine, so the third
line names what the path can be re-derived from: the repository's `origin` remote URL when it has one
and that URL can be sanitized with confidence (the test is below), else its root directory name, and
the repo-relative path under it. It is computed at write time by `save_point.py new`
from the repository actually written into. When cwd is not that repository, it names the repository
the file was actually written to, never the one cwd happens to sit in (`--repo-root` defaults to the
git top level of the resolved memory dir, never cwd). It is stored exactly once, inside the file's
`## Resume prompt` section, because that section stores the whole emitted block; nothing in the
frontmatter carries it. A resume on a different machine or checkout ignores line 1's root and
re-resolves from line 3.

**Strip the remote URL's userinfo before embedding it.** A remote URL routinely carries a credential
in its userinfo component: `https://<token>@github.com/<owner>/<repo>.git` for HTTPS-with-PAT,
`https://<user>:<token>@host/…` for a stored password, and the `x-access-token:<token>@` form a
credential helper writes. This line sits inside the rails, in the region the operator is told
to copy, so an embedded credential travels into the next session and onto every machine the prompt
is forwarded to. Take `git remote get-url origin` and remove the credential-bearing userinfo,
everything from `://` up to and including the `@`, before embedding what is left, so a PAT-bearing
remote is emitted as `https://github.com/<owner>/<repo>.git`. The redaction pass is the backstop, not
the mechanism: it is a model-driven sweep that can read a bare token as just another path segment,
and a credential never put into the string cannot be missed.

**A bare ssh account name is not a credential.** `ssh://git@github.com/<owner>/<repo>.git` carries no
secret, since the secret is the local key, which the URL does not contain, so the `git@` stays. Strip
userinfo that carries a token or a password; leave userinfo that is only a well-known ssh account
name. Dropping it would not hurt recovery, but it would state something false about the remote.

**"Cannot be sanitized with confidence" has a test: can you say where the userinfo ends and the host
begins?** Fall back to the root directory name when you cannot. Concretely: more than one `@` sits
ahead of the path, so the boundary is ambiguous; there is no `://` to anchor on, as in the SCP-style
`git@host:<owner>/<repo>.git` form, where the `@` delimits an ssh user and no scheme marks where
stripping would begin; or the string is not a shape you recognize. Guessing the boundary risks
leaving the token in or mangling the identity. The directory name loses neither, and it re-resolves
nearly as well.

When the next stage is a specific skill in the consuming repo, the full path names it on the
`Then: /<skill>` line (full-path block above; the directive itself is fixed text).
The `@`-reference is mandatory on the full path, since the fresh session
loads it; do not inline the file's detail in the prompt. Prompt-only carries its remaining-work
bullets inline between the rails instead, and needs no origin line: it references no file.

**The alignment clause rides in the directive because the directive is the one thing every resume
path passes through.** The dominant resume is a paste into a fresh session that invokes no skill at
all, so a check living only in a skill fires only when someone happens to call it, which is how a
chain of save-points can run for many sessions with nothing ever testing the work against its goal.
`/session-flow:keep-going` owns the same check on the skill-mediated path (its goal-alignment
step, which gates its recovery actions); this covers the bare paste, the background agent
`/session-flow:continue-in-background` launches, and a `find-handoff` recovery alike. It is not a
detection-contract change: signal 1 below is matched on the `…handoffs/<TS>-handoff-…` shape the
directive names, which the added clause leaves untouched.

`<UUID>` = this session's `$CLAUDE_CODE_SESSION_ID` (the frontmatter `session_id`). It lets a
fresh session or `/session-flow:retro` chain-walker locate the transcript later, and it is the id
the below-rail `claude --resume <UUID>` line reopens. On the full path the script refuses a
missing or non-UUID value (such as a Remote Control bridge id; `CLAUDE_CODE_BRIDGE_SESSION_ID`
is never read); the save-point then takes the prompt-only path with the reason
stated ("no session UUID available; chain gap accepted"), never a hand-written handoff file.

After the rails prompt is emitted, control returns to the citing skill's delivery step.

## Markdown surfaces

The Desktop app and Claude Code on the web, the mobile app included, render a reply as markdown in
a proportional font, where the rails are plain lines with no copy control. The terminal keeps the
rails.

A citing skill reads the surface from the `surface` probe ([`gather.md`](gather.md)) and prints the
prompt with the matching `emit` format, pasted verbatim:

| Surface | Format | What changes |
|---|---|---|
| terminal | no flag | nothing: the rails |
| desktop, web | `--format markdown` | each rail pair prints as a fenced `text` block (a fence longer than any backtick run inside it); the resume copy line reads ``Run `/clear`, then paste this:`` and the goal line reads ``then paste this.`` before its confirm sentence; every line between the rails and everything outside them prints unchanged |
| mobile | `--format mobile` | the markdown form, plus: prose lines above `Next:` inside a block wrap at word boundaries to 38 characters; a `Read @` line keeps everything through its first comma on its first line, the `Read @` line that ends a goal block stays whole (the resume hook reads both), and any line holding a URL, `Prior session:` or `Handoff origin:`, and each `Next:` headline stay whole; the goal's confirm sentence moves below its block, and the below-rail `claude --resume` note is dropped |

`amend` takes the same `--format` values. **The file is untouched**: it still stores the rails, so
`emit` with no flag, recovery from the file, and `continue-in-background`'s launch read the same
bytes. Everything else a citing skill prints on these surfaces (its panel, its audit lines) follows
that skill's own per-surface file, which only a session on that surface reads.

## Detection contract, consumed by `/session-flow:find-handoff`

The output shape above is a **stable detection contract**, not merely a display convention:
`/session-flow:find-handoff` keys off it to recover a handoff whose resume prompt was written but
never copied (operator ran `/clear` before copying it). The keyed signals, in precision
order, are (1) the `Read @…-handoff-*.md` directive, the exact path to recover, for a file-based
handoff, which appears in both regions when a goal region exists and names one path; (2) the
`─` (U+2500) rail pair headed by the `` `/clear`, then copy everything between the dashed lines ``
instruction line (the resume region), the primary key for a prompt-only handoff, which writes no
file, or, as a markdown surface prints it ("Markdown surfaces"), the fenced `text` block under
the ``Run `/clear`, then paste this:`` line, whose content is the region's text (on the mobile
form, with its prose lines wrapped);
and (3) the `Prior session: <UUID>` line, which, together with the `type: handoff` frontmatter
([`structure.md`](structure.md)), pins the session chain; it is emitted by the file-mode shape
but is not required of prompt-only output, so consumers treat it as corroboration, never a
required key.

**The position panel sits outside this contract.** It is emitted above every keyed signal and
outside the copy region, carries no rails, no directive, and no `Prior session:` line, and a
consumer that ignores it entirely recovers exactly what it recovered before. Adding it is
therefore not a contract change and needs no `find-handoff` edit, stated explicitly because
everything else in this section treats a shape change as a knowing break.

**Signal 1 is rooted or rootless, and a consumer accepts both.** Older handoffs state a
repo-relative path, and those files and transcripts stay on disk, so a detector that recognizes
only rooted directives misses them. The directive is matched on its `…handoffs/<TS>-handoff-…`
shape, and the two forms diverge only at the existence check: a rooted path is checked as given,
while a rootless one resolves against the source transcript's `cwd`. That resolution is inference,
since the producer's cwd is not necessarily the repository it wrote into, so a rootless candidate
whose file is not found is **UNRESOLVED, never discarded**: a discarded candidate is a handoff the
recovery cannot return.

The `Handoff origin:` line is a **resolution input, not a detection signal**. It cannot admit or
reject a candidate, so it is not a fourth key. A consumer reads it only after a candidate has qualified, at the existence check: when
the rooted path does not exist on this machine, as on a resume on another machine or another checkout,
which is the one failure mode absolute paths have and relative ones do not, the line names the
repository and repo-relative path to re-resolve from. **A rooted path that is not found is therefore
the same not-found-here condition as a rootless one that does not resolve, and gets the same
UNRESOLVED treatment**; a consumer that reports it as a missing file reintroduces the defect on the
new path. The line is emitted by the file-mode shape only, and older file-mode handoffs lack it, so its
absence disqualifies nothing: prompt-only never emits it.

**The recoverable unit is the resume region plus the goal region plus, in an older handoff, every
below-rail `/loop` re-arm message.** The goal region, when a goal applies, is a second rail pair headed by its own
instruction line (the fixed goal-region line under "Emit the copy/paste resume prompt"), placed
above or below the resume region. It is not a keyed signal, since the resume region is always
present and keys the recovery, but a recovery that returns only the resume region hands back a
continuation whose goal is gone, the failure the goal region exists to prevent, reintroduced one
layer down. So a consumer expects two or four rails and recovers every region, in the emitted
order. A file stores both regions, so `save_point.py emit <file>` returns them. An older handoff's
`/loop` re-arm is the other element outside the resume region, and not by choice: a command is recognized
only at a message's start (<https://code.claude.com/docs/en/commands>), so the re-arm must be its
own message and therefore lives below the bottom rail, outside every copy region. A recovery that
surfaces only the regions between the rails hands back a continuation that runs once and drops the
recurring behavior, the exact failure the re-arm rule exists to prevent, reintroduced one layer
down. So the re-arm note that directly follows the bottom rail is part of what a recovery must
surface, not commentary it may discard. Nor is one of them enough: the rule above emits one re-arm message per loop left standing,
so the recoverable unit is however many the producer wrote, and a consumer that stops at the first
loses the rest exactly as quietly.

Each entry is recovered by its `Re-arm <i> of <n> — <L> lines:` header and the `<L>` body lines that
follow it, **a length boundary, never a wording match**. The entry carries the operator's original
prompt verbatim, so any content test can be defeated by the content: matching the note's wording
truncates a prompt whose continuation lines do not resemble a re-arm, and matching a marker fails on
a prompt that quotes the marker. A count cannot collide with what it delimits. `<n>` is the
self-check that the whole set came back, not the scanner. The verbatim prompt also means the same
redaction pass applies here as to everything else surfaced from a transcript.

**The shape-2 and shape-3 block carries these elements, and `find-handoff` reads them** (the
keyed signals above are the same for every shape: signal 1 matches the `…handoffs/<TS>-handoff-…` shape, signal 2
the rails plus the copy line, signal 3 the `Prior session:` UUID):

- The directive continues after `then continue them.` with the sentence `For the next save-point
  invoke /session-flow:handoff via the Skill tool; never write a handoff file free-hand.` A
  consumer matches the path shape, never the sentence's presence or absence: every handoff
  written before shape 2 lacks it.
- `Handoff origin:` has the two-slot form `<remote URL> <repo-relative path>`; the legacy form
  `<identity>, relative path <p>.` is on disk and in transcripts unchanged. A consumer reads
  both, and still treats the line as a resolution input, never a key.
- `Next:` and its headline lines, and an optional `Then: /<skill>` line, sit between the rails.
  They are content in the copy region, not shape: a consumer that recovers the region recovers
  them, and never keys on them.
- The first line below the bottom rail reads `Or reopen the producing session in place:` followed
  by `claude --resume <UUID>` in a code span. A consumer anchoring the `/loop` re-arm capture to
  the bottom rail skips that line (and the blank line above it) before scanning for
  `Re-arm <i> of <n>` headers.
- The file stores the whole block as its final `## Resume prompt` section, so a shape-2 or
  shape-3 file is recoverable from disk alone: `save_point.py emit <file>` prints it. A file still carrying a
  `<!-- FILL` slot is an unfinished skeleton, never a candidate, and `emit` refuses it.

Changing this prompt/marker format, the rails, the header, or the meaning of `<L>`, is a
**knowing** break of that contract, not a cosmetic edit; update `find-handoff`'s detection in the
same change.
