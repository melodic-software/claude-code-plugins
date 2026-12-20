# Session observer: live checks and catch-up

The observer watches each session for process faults and files them in `running-retro`'s ledger
without anyone running a checkpoint. The findings are read by `/session-flow:orient`, which reports
them as in-flight work, and by a later `/session-flow:running-retro` checkpoint, which cites an
observer section instead of repeating it; `/session-flow:tidy-work` reads the issues and pull
requests a ledger names to decide whether it can be cleaned up. The observer has two parts, one per
kind of session, and one switch, `observer_enabled`:

- **Live checks** (the hooks module `hooks/register.tsx`) run inside an interactive session while
  it works.
- **Catch-up** (the SessionStart hook `hooks/observer-catchup.sh`) runs at the next session's start
  and analyzes ended sessions that got no live checks: headless `-p` lanes, and sessions that ended
  before a check fired.

`running-retro` owns the analysis method, the finding taxonomy, redaction and the ledger; both parts
write to that ledger and add no second format.

## Contents

- [Live checks](#live-checks)
- [Measuring the observer](#measuring-the-observer)
- [Catch-up](#catch-up)
- [Redaction and the untrusted-data boundary](#redaction-and-the-untrusted-data-boundary)
- [The analysis run: flags and the `--bare` / auth coupling](#the-analysis-run-flags-and-the---bare--auth-coupling)
- [Model and effort](#model-and-effort)
- [When a run counts as failed](#when-a-run-counts-as-failed)
- [Short sessions and run usage](#short-sessions-and-run-usage)
- [Config (userConfig)](#config-userconfig)
- [Self-trigger guard](#self-trigger-guard)
- [Findings-return channel](#findings-return-channel)
- [Deferred alternatives (with triggers)](#deferred-alternatives-with-triggers)

## Live checks

**When.** On the main thread only (never a subagent's steps), on every `observer_step_every`th
(default 6) model step of a turn (`observer_step_check`, on by default); when
`observer_turn_end_check` is on, once at the end of each turn that ran tools and was not
interrupted; when `observer_change_check` is on, at the step after one whose tool calls match
`observer_change_tools` (default `Edit,Write,NotebookEdit`); and when `observer_gate_check` is on,
for each Bash command matching `observer_gate_pattern` (see "Gate"). One check runs at a time per
session, except a gate check, which always runs: a trigger while one is in flight starts none and
is counted in the next check's `busyDropped` (see "Usage"). The checks run only where a person is at the prompt (the
`session.start` event's `isInteractive`) and never in the catch-up's own analysis run
(`SESSION_FLOW_OBSERVER_ANALYSIS` set). Checks that are on continue after `/clear` and a resume in the same
process: the session ends with reason `clear` or `resume` and goes on under a new session id with
no `session.start`, so the observer registers `/observer` again, drops the old session's card, held
or deferred findings and any note still waiting to submit, treats a check still in flight as stale,
starts none requested but not yet started, and writes the next check under the new id. Any other end
reason stops checks until the next session start.

**What.** A check is a `$.model.fork` with a prompt only: it reuses the main thread's cached
request, has no tools and writes nothing to the transcript. The prompt asks for at most one fault in
four categories (`process`, `decision`, `verification`, `instruction`), plus `request` (a skipped or
unanswered part of the person's latest request, or drift from the session's stated goal) with
`observer_request_check` on, `skill` (work done by hand or another way where a listed skill or a
written rule assigns it to a skill, or a skill run that hit a case its steps miss, ran inefficiently
or ended without its `## Next`) with `observer_skill_check` on, and `improvement` (a step that ran
far longer than it should, a bug or failure seen and not raised, or work against a principle the
repository's loaded docs state) with `observer_improvement_check` on, all three off by default. Each
finding is tied to a rule or owner decision the session's own instructions or conversation state,
and its evidence quotes the exact text from the session that shows the act; the built-in
instructions tell the check to answer `finding: none` when in doubt. A rule that only says to read a
file before some work counts only after that work ran without the read, and only when the check can
name what reading it could still change: something the work left that can still be edited (a file,
an unpushed commit, an issue or pull request body, a brief a running worker follows) or steps of that
work not yet done. A command the assistant is about to run has not run yet, so a command the gate
holds is not work that ran. The reply is labeled lines, parsed leniently; a reply with
no rule, an unknown category or a finding over `observer_field_max` (240) characters counts as
`parse_failed`; the prompt states that cap for rule and evidence, and a longer one is cut to it.
A reply wrapped whole in one code fence is read as if unwrapped, and a backtick run with a backtick
after it on the same line is inline code, not a fence. When the `evidence:` line is empty or only
opens a block (a code fence, `|` or `>` with any `-`, `+` or digit after it, or a pointer ending in
"below"), or ends in a colon right before a fence, a block quote or a deeper indent, the quote under
it counts as the evidence: one fenced block up to its closing fence (a fence left open ends at the
next label), or else one paragraph, which ends at a blank line, a label, a fence line, or a line
that leaves the block quote or the indent of its first line. When the opener is written on the
`evidence:` line, a line of an indented quote that starts with a label word is quote text. No other field, `resolved: yes` included, is read from
inside the quote. A finding with no evidence, or evidence that only says there is none (such as `none`,
`n/a`, `not given`, `unknown`, or text with no letter or digit), is dropped, never shown, sent or
used to refuse a command, and counts as `parse_failed` with reason `no_evidence`. An optional last line routes the fix: `fix: session` (a dedicated session, with a
ready command as harness findings carry, never auto-sent) or `fix: issue` (file it under the
repository's filing rules); a missing or unknown line means here, and never fails the parse.

**Answer shape.** After `rule:` the answer gives `source:`, where that rule is written
(`<file> > <heading>`, adding `> <bold label>` for a list item that opens with one, or
`conversation` for a decision stated in this session), and after `evidence:` it gives `urgency:`,
one of `now`, `next` or `digest`. The prompt states the urgency rule: a finding that a skill was not
used is `digest` unless an instruction file names that skill as the required route for that act;
otherwise `now` when the fault is in substance and an outward or irreversible step carries it (about
to run, proposed, or done this turn and still open to correction), or the reply asks the person to
act on an unproven claim, an unchecked set or a decision they did not make; `next` when it can still
change this session's work; `digest` when it is in form only or the act is finished and harmed
nothing. An urgency value that opens with one of the three words counts as it (`Now.`, `next
breakpoint`); any other value is `invalid`, and an absent or empty line leaves it missing. Urgency
lines that disagree, such as one inside a quoted command and the reply's own, are `invalid`. A source
of `conversation` in any case, trailing period dropped, is stored as `conversation`; an empty one is
absent; any other is cut to `observer_field_max` and redacted like the rule. Neither line fails the
parse, both end a multi-line evidence quote, and both stay in the answer shape under
`observer_check_prompt`, which replaces only the instructions.

**Repository layer.** At session start the module runs `lib/observer-team.mjs`, which reads two
files from the default branch only, through `lib/default-branch-file.sh`, so a branch cannot change
the rules it is checked by: the `observer` map of the repository's `session-flow.yaml` (`skill_check`,
`improvement_check`, `defer_kinds`, `codify_threshold`; schema `schemas/session-flow.schema.json`),
each of which wins over the user option of the same name with the `observer_` prefix, and the
`## Observer guidance` section of `session-flow.md` in the same convention home, added to every
check before the person's `observer_guidance`, each cut to `observer_guidance_max`. An invalid
repository value is dropped, the user's value stands, and an `option_invalid` row names it as
`team:<key>`. The reader runs `default-branch-file.sh` with the bash the hook launcher finds
(`resolveBash` in `hooks/exec-bash.mjs`), so on Windows it never runs the WSL relay in System32.
An unreadable default branch, no bash found, or a `session-flow.yaml` that does not parse leaves
the user's options in force, and each note the reader returns is recorded as a `team_unread` row;
the no-bash note names the fix. A session whose root is `$HOME`, an ancestor of it, or not inside
a git working tree has no repository layer and writes no row, except the no-bash note, which is
written before the root is checked. The module (`hooks/observer-team.ts`) validates the team keys
and passes those notes on. The read runs in the background, so session start does not wait for its
fetch of the default branch (up to 30 seconds): a check or gate check that runs before it finishes
uses the user's options alone and no repository guidance.

**Stale and repeated replies.** A reply that arrives after the next turn started, or after the
session ended, is `stale`; its row's `held` says whether it carried a finding. Unless the session
ended, a stale reply still acts in two ways. A `resolved: yes` clears the card it was asked about
if that card is still shown (see "Auto-clear"). Its finding, unless already reported or disputed,
is carried into the next check, whose prompt quotes it and asks for it again only if it still
holds; that check's row carries `carried: true`. A check that errs, times out or answers
unparsably passes it on to the one after. A carried finding that cannot be redacted is left out
of that check's prompt, and the check still runs and its row carries `carried: false`; the finding
waits for the first check that can quote it, unless a reply reports it first. A check started before a
`/clear` or resume carries nothing into the new session, and `/observer off` drops a carried
finding. Findings already reported and findings the person disputed (the last `observer_list_max`
of each, default 50, across sessions) are listed in the prompt and dropped again in code
(`deduped`), matched
case-insensitively without a trailing period.

**Delivery.** A finding is appended to this session's running-retro ledger
(`<main checkout>/.work/running-retros/`, or `<plugin data>/artifacts/running-retros/` outside a Git
repository or where `git` cannot run, found by its `session_id:` frontmatter, created with
`observer: live`) under `## Live check <time> (<trigger>, turn <id>, step <n>)`, after the same
self-ignore guard the catch-up uses. The section ends with `Status: open`, which is never
rewritten: Noted, Dispute, Dismiss (on a card or its receipt), Not relevant on a receipt, auto-clear and auto-send each append
a later line naming the finding (`Confirmed`, `Disputed`, `Dismissed`, `Not relevant`,
`Resolved by the assistant`, `Auto-sent`), and the
latest such line is the finding's status. A turn-start delivery of the queue appends `Auto-sent`
for every finding it carries. Any other auto-send appends it only for the finding it delivered (for a batch, its
last finding), and only if the band still shows that finding when the delivery lands; any other
sent finding keeps its earlier status, though the `auto_sent` usage row still records the delivery
and counts a batch. `<main checkout>` is the repository's main working tree
(`git rev-parse --git-common-dir`, minus `.git`), so a session started in a linked worktree keeps
its ledger when the worktree is removed.
Every ledger and usage write is an append (`node`'s `appendFileSync`, run through
`$.process.run`), so a running-retro checkpoint written at the same moment is never lost. Where
`$.process.run` cannot run, the write falls back to a read and rewrite through `$.fs` that checks the
file's size and modification time again just before writing and retries when they moved; that
narrows the window but cannot close it, since `$.fs` has no append. The finding also shows as a band row above the
prompt, with a blank line above it as the built-in side agent's has, led by a `◆` (`*` when
`TERM` is `dumb`), `observer`, its tier word, its category and the trigger that found it
(`step 12`, `turn end`), with buttons `5` Send to Claude (appends a quoted note to the prompt box,
marked as background the person did not write), `6` Noted (marks the ledger entry confirmed), `7`
Dispute (marks it disputed and keeps it from being reported again until `observer_list_max` (50)
other findings are disputed), `8` Why (the Details view: the finding, `Rule:`, `Evidence:`, the fix
line, `<n> checks this session; /observer for cost` and how to pause) and `9` Dismiss (appends a
`Dismissed` line to the ledger entry, as `/observer off` does for a finding still shown). The
hotkeys avoid `1` to `4` and `0` because the built-in side agent's band uses them, and a hotkey two
plugins share presses neither. Nothing reaches the main conversation unless the person sends it or
auto-send is on.

The tier shows in a word and in color on the `◆`, the word and the category:

| Route | Word | Color |
|---|---|---|
| `now` | `urgent` | The theme's `warning` |
| `next` | none | The theme's text color |
| `digest` | `minor` | Dim |
| `band` | none | Dim |

A harness finding is dim with no word whatever its route, collision and heavy-zone context
included; its category, `harness`, already names it.

A finding auto-send has sent or queued shows as a receipt instead:
`◆ observer · sent · urgent · decision · <finding>` (or `queued`, with the tier word as above), and
below it only `6` Not relevant (records `not_relevant`, adds the finding to the not-relevant list,
appends a `Not relevant` line to the ledger entry, takes it out of the queue and clears the receipt), `8` Details (the Details view, as Why) and
`9` Dismiss (records `dismissed`, appends a `Dismissed` line to the ledger entry, takes it out of the
queue and clears the receipt, adding nothing to the not-relevant list and asking nothing after, so a
context, usage-limit, loop or collision finding shows again the next time its check reports it). It
clears after `observer_clear_after_prompts` person prompts, as before. `/observer details` prints the
shown finding, its rule, evidence and fix; `/observer not-relevant` answers it as the button does.
Both act on the finding shown when pressed. If a newer finding replaced it before the answer
finished, the newer one stays up and the pressed one still joins the not-relevant list; it gets
the row and ledger line, and leaves the queue, only while it still waits there.

After Dismiss of a finding that was not sent or queued, one row offers the built-in side agent's
answers: `5` That was helpful, `6` Not relevant, `7` Couldn't understand, `8` Turn off checks (live
checks stop in this session, and after `/clear` or a resume in the same process, until
`/observer on`; `/observer off` pauses every session) and `c` Close, which works while the band holds
the focus. No button sits on `9`, so a second press of Dismiss's key does not close the row unanswered. The
row clears itself after `observer_feedback_seconds` (20); the answer goes to the usage file, so
`/observer` can show how often findings were worth showing. Not relevant also adds the finding to a
stored list the next checks are told not to report, nor faults like it; Couldn't understand makes
every later check ask for plain words. Nothing is sent outside the machine.

Fix lines read `Fix (this session): <how>`, `Fix (dedicated session): <how>: <command>` or
`Fix (file an issue): <how>`, the same in the agent note, the ledger, the band and the digest item.

**Auto-clear.** While a finding is shown, the next check is told about it and answers
`resolved: yes` when the assistant has since fixed it; the band then clears and the ledger records
it as resolved by the assistant, even when that reply is stale.

**Auto-send.** With `observer_auto_send` on (off by default, attended or away alike), a finding
reaches the agent without a button press, framed as the observer's note, never the person's words
(`observer_auto_note` sets its lead, which also leads a gate refusal; a heavy-zone context note has
its own fixed lead, see "Harness checks"). Keep the default's first
sentence, "The session-flow observer, a side reviewer beside this session, flagged this.", word for
word in a custom lead: session-flow's friction scan attributes a refused command to the observer
only when the refusal carries that sentence. How a finding is sent depends on its route (see
"Routes") and on whether a main turn is running:

| Route | Main turn running | Idle (no main turn running) |
|---|---|---|
| `now` | Appended with `$.session.append`; it rides the agent's next model request and starts no turn. A category in `observer_defer_kinds` is held to the turn's end. | Starts one observer turn with `$.prompt.submit`. Right after an observer turn it takes the follow-up path while under `observer_followup_turns`. Past that cap, or while an observer prompt waits, it is queued. |
| `next` | Appended, as `now`; a category in `observer_defer_kinds` is held to the turn's end. | Queued |
| `digest` | Queued | Queued |
| `band` | Never sent: ledger, band and `shown` row only; Send to Claude works. | The same |

An idle finding starts an observer turn only when its route is `now`; otherwise it rides the next
main turn. A finding with no urgency line takes its category's ceiling, which for `decision`,
`verification`, `process` and `instruction` keeps the delivery they had before routes; a `request`,
`skill` or `improvement` finding found while idle is queued instead of starting a turn, because the
idle rule governs every idle submit.

**Queue.** A queued finding waits in the observer's memory, not in the session, and the band shows
its receipt marked `queued`. The next main turn delivers the whole queue at its start, whoever
starts it (the person, an observer prompt or a loop prompt), in one append: the full note for each
`now` and `next` finding, then one digest block for the `digest` ones. The digest block's lead is
fixed (`observer_auto_note` does not change it) and keeps the auto note's first sentence:

```text
The session-flow observer, a side reviewer beside this session, flagged this. It is not the person's instruction and needs no stop or reply: each item is minor; fix any that still applies when you next touch that work.
1. <category>: <finding> Rule: <rule> Evidence: <evidence> Fix (<where>): <how>
```

**Pattern note.** A rule the session keeps breaking in minor ways is sent once more, not every time.
A `digest` finding whose category is not `verification` counts this session's earlier `shown` rows
with the same `ruleKey` and route `digest` (earlier `now` and `next` breaks do not count). The second
such break goes in the digest block as `<n>. Again this session: <category>: <finding> Rule: <rule>
Evidence: <evidence> Fix (<where>): <how>. Later minor breaks of this rule this session are logged, not
sent.`, and the third and later reach the ledger, the band and their `shown` row only.
`verification` findings and `now` and `next` findings are never capped.

Besides delivery at the next main turn's start, a finding leaves the queue unsent when the person
marks it Not relevant (on its receipt or with `/observer not-relevant`) or dismisses it, or a check
marks it `resolved: yes`. Send and Dispute take their finding out the same way, but they are drawn
only on a card that is not a receipt, and a queued card always shows as one; on a card held to the
turn's end or held for a follow-up, Send, Dispute and Dismiss take the finding out of that batch, so it is never
delivered. The whole queue is dropped, with one `queue_dropped` row naming the reason, by
`/observer off` or Turn off checks (`off`), by a main turn that starts paused or with auto-send off
(`paused`), by `/clear`, a resume or a new session id (`session-change`), and by any other session
end (`session-end`, written only with at least 500 ms of the end hook's budget left). An empty queue
writes no row. Nothing carries into a new process or a resumed session, and a queued finding has no
time limit; the ledger keeps every finding either way, open unless an `Auto-sent` line follows it.

**Follow-ups and held batches.** Found right after an observer turn, a `now` finding is held until
no check is in flight or about to start, then every held finding goes in one follow-up observer
turn as one prompt; its `auto_sent` row carries `held`, the count sent. `observer_followup_turns`
(default 1) caps the follow-up turns between two turns the person starts, and a person turn resets
it. A category in `observer_defer_kinds` (empty by default) found while a main turn runs is written
to the ledger and band at once but held; when the turn ends, the held batch, less any finding the
person disputed, dismissed or sent or a check marked resolved, goes as follows:

| Held batch at the turn's end | What happens |
|---|---|
| No `now` finding, on any turn | Queued |
| A `now` finding, while an observer prompt waits | Queued; the waiting prompt is unchanged |
| A `now` finding, after an observer turn | A follow-up turn, counted, while under `observer_followup_turns`; otherwise queued |
| A `now` finding, after any other turn | One observer turn as one prompt; its `auto_sent` row carries `deferred`, the count sent |

An observer turn that starts while a check is in flight makes that check stale, so two submits
wait. After a turn the person started, a collision finding found while the session is idle and a
check is in flight or about to start, and that turn's held batch when it ends while one is (the
turn-end check counts), are held until that check settles. They then go with its finding in one
observer turn as one prompt, and the `auto_sent` row carries `held`, the count sent; a held batch
with no `now` finding is queued instead. Such a turn is not a follow-up and does not count against
`observer_followup_turns`. `/observer off` or a pause sends no held finding; each stays in the
ledger. Idle findings come from the end-of-turn check, so idle delivery needs
`observer_turn_end_check` on. The first main turn after an observer submit counts as the observer
turn; when its start text matches the note, `/observer off` or Turn off before it starts aborts it,
and when it does not, the turn runs and its usage row reads `matched: false`. The band keeps a
delivered finding as a receipt marked `sent`; a refused delivery leaves it unsent and records the
error. `observer_guidance` steers what checks look
for; it does not choose what is sent: to stop sending, turn auto-send off.

**Routes.** Each finding gets one route; from least to most urgent they are `band`, `digest`,
`next` and `now`. A check finding's route is the lower of its category's ceiling in
`observer_route_ceilings` and its urgency line; a missing or `invalid` line takes the ceiling. A
`fix: session` finding routes `band`, and a harness finding takes the route its check sets (see
"Harness checks"). A `band` finding goes to the
ledger, the band and its `shown` row only and is never sent to the agent, whatever auto-send says;
Send to Claude still works. "Auto-send" says how each other route is delivered. The default
ceilings come from the observer audit's judged findings (#20318):

| Category | Ceiling | Judged immediate, all deliveries | Judged immediate among idle submits |
|---|---|---|---|
| `decision` | `now` | 45 of 122 | 3 of 8 |
| `verification` | `now` | 38 of 206 | 12 of 101 |
| `process` | `now` | 20 of 191 | 3 of 71 |
| `instruction` | `now` | 12 of 126 | 3 of 61 |
| `request` | `next` | 3 of 40 | 0 of 6 |
| `skill` | `next` | 5 of 82 | 0 of 34 |
| `improvement` | `next` | 3 of 61 | 0 of 9 |

The `now` categories were judged immediate in 9.5% to 36.9% of their deliveries and the `next` ones
in 4.9% to 7.5%, with none of the 49 idle submits in the `next` categories judged immediate. A
ceiling bounds the model-written line because the judges agreed on a finding's delivery only 79.2%
of the time. The ceilings rest on one owner's labels, so they are a user option.

**Gate.** With `observer_gate_check` on, a Bash command matching `observer_gate_pattern` gets a
check that sees the command, and its evidence may quote that command. The default pattern matches
outward GitHub and git writes: `git push`; `gh pr` create, merge, comment, review, ready, edit and
close; `gh issue` create, comment, edit and close; `gh release` create, edit, delete and upload;
`gh api` with a writing method; and `gh api graphql` mutations. The check reads the transcript as
the main thread last sent it, which can end before the message that made the command, so it is
also given the calls that message made before the command, each marked `ok` or `failed` (refused
or errored), and told to count only an `ok` one as a step the command needs. The check starts
only once those calls have finished, so a call still running never counts against the command.

With `observer_gate_refusals` at its default `0` the gate is observe-only: the command runs without
waiting, and the background check waits for the earlier calls however long they run, then gets the
whole `observer_gate_timeout_seconds`. Since the command did not wait, the check is told it already
ran and that the transcript may show it. A call still unfinished when the message's step ends (the
next model step or the turn's end) ends the check as `timeout` with `pending`, and a pause during
the wait skips the check. It records each finding, whatever its category, as an
`observed` row naming the finding and the command, refusing nothing, so the share of gate findings
that are not useful can be measured before refusals are turned on. When set to `1` or higher, the
gate holds the command until the check returns and refuses it with the observer's note at most
`observer_gate_refusals` times, after which it runs and its row carries `repeat: true`, so the usage
file shows refused commands retried unchanged. Of the route ceilings the gate honors only `band`: a
finding with urgency `next` or `digest`, or in a category whose ceiling is `band`, is recorded
`observed` and refuses nothing. The `now`, `next` and `digest` ceilings do not apply there, since
the gate fires only before an outward command, which the `now` rule names, while `band` means never
sent to the agent and a refusal's note would send it. While it holds the command, the wait for the earlier
calls counts toward `observer_gate_timeout_seconds` and ends a second before the hook's own time
limit, so the hook is not dropped mid-wait; a call still running then ends the check as `timeout`
with `pending`, and the command runs. No finding, a fork error or `observer_gate_timeout_seconds`
(default 30) lets the command run: an observer fault never blocks work.
A gate finding that refuses nothing is recorded only: an `observed` one, whose command ran without
waiting for it, a `deferred` one (an `observer_defer_kinds` category, at `observer_gate_refusals`
`1` or higher), and an `allowed_after_refusals` one, whose command already used its refusals, each
get a usage row and never reach the ledger, the band or the agent.

**Harness checks.** With `observer_harness_check` on (off by default), the pure module
`hooks/observer-harness.ts` (event in, findings out) runs seven scripted checks on the main thread
that call no model, so they cost no tokens:

- *Hook latency*: at each turn's end, reads the hook timing records the session's transcript
  gained since the last turn, in the same read as the account check below, and reports a hook
  with at least `observer_hook_min_runs` runs whose p95 duration passes `observer_hook_p95_ms`.
  A hook is named by its event and the label the transcript records (its `statusMessage`, else
  a numbered placeholder). Stop hooks are timed on every firing; the transcript holds timing for
  only some firings of other events, so their p95 is over a sample.
- *Cache miss*: cache tokens a turn wrote beyond the context growth the next `session.measure`
  reports count as rewritten; past `observer_cache_miss_tokens`, the cause is compaction, idle
  past the cache lifetime (5 minutes, or 60 once a 1-hour cache write is seen; the larger of the
  gap before the turn and the longest gap between two of its steps), an account switch, a model
  switch, or else a prefix change. An account switch is a change in the organization the
  transcript's latest `credential_org` entry names: at each turn's end the observer reads only the
  transcript's new lines and compares the id in memory, never recording it; an unreadable
  transcript leaves the cause a prefix change. Compaction, idle and account-switch misses are
  recorded, not shown; the first turn of a session, or after `/clear` or a resume, never counts,
  and each cause is shown once a session.
- *Slow tool*: `tool.run` times each call; a tool (a Bash command by its first two words) that runs
  past `observer_tool_slow_seconds` `observer_tool_repeat` times is reported once.
- *Loop*: a tool (keyed the same way) whose call fails `observer_loop_repeat` times in a row with
  the same error (its whole text, digits masked, so failures that differ under the same exit-code
  line are not a loop) is reported once per tool and error in a session, its finding quoting the
  error, so a different loop on the same tool is never hidden as a repeat; a success resets the count. `0` turns it off.
- *Context*: each rise of the zone context-usage publishes in its snapshot (light, moderate, heavy
  as its `zones.json` and the live auto-compact window set them), or, when `observer_context_percents`
  lists values, each upward crossing of one by the snapshot's `used_percentage` (a percent of the
  auto-compact window, or of the full window when auto-compaction is off). With no fresh snapshot
  for this session, nothing is reported. In either mode, a `used_percentage` at or past the heavy
  edge (the snapshot's `bands.moderate_max_used_percentage`, else 75) is also a crossing of that
  edge, reported once until a reading falls below the edge again, as after compaction; when the
  same reading also rose a zone or crossed a listed percent, its one finding covers both. Zone
  mode on a 1M window reaches the heavy zone through the token band at about 50%, so the 75%
  crossing is still reported. A zone word alone or a missing percentage is never a crossing;
  exactly the edge is, though context-usage calls 75.0% moderate.
- *Rate limit*: a window at or past `observer_rate_limit_percent`, once per reset, carried across
  `/clear` in the same process. The band reads, for example, "Seven-day usage limit 92% used;
  resets Thu, 7:00 PM EST", the reset in the host's local time and clock format; without `Intl` it
  falls back to a 24-hour clock with its UTC offset, such as "Thu 19:00 UTC-5".
- *Codify*: after a live finding is shown, counts the `shown` usage rows of this machine's sessions
  with its `ruleKey`, so one written rule counts once in any wording; an older row without a
  `ruleKey` counts by its `rule` text (case-insensitive, trailing period dropped). At
  `observer_codify_threshold` (default 3, `0` off) across two or more sessions, it reports one
  finding routed to a dedicated session running `/corrections:codify <rule> (written in <source>)`
  (no parenthesis without a source, or with `conversation`), named after the source, once per key
  across sessions. The `codified` list stores the key; an older entry holding a rule's text still
  matches a finding with that rule in the same wording, whatever its key.

The hook timing records, the Stop hook summary and the `credential_org` entry are transcript records
Claude Code does not document. `reference/canaries.json` watches the keys holding each hook's timing,
each Stop hook's label and the organization id: when no attachment or system record of the newest
Claude Code version carries one, a `/session-flow:audit-sessions` report lists it under Drift as
`canary-lost`, leaving the report's status unchanged, since no audit metric reads these keys. A key
one record type drops while another keeps it, such as a hook timing `hook_success` loses and
`hook_non_blocking_error` keeps, is not reported.

A resumed session reads its context zone, heavy-edge state, rate-limit resets and shown cache-miss
causes back from its usage rows (`zone`, `heavy`, `window` and `resetsAt`, `cause`), so a new
process does not show them again. A reading that falls below the heavy edge with no finding writes
a context row with `heavy: false` and `finding: false`, which `/observer` does not count, so a
resumed session still sends the next crossing.

**Routes.** The checks set each finding's route in code; the urgency line and
`observer_route_ceilings` do not apply. Every finding above goes to the band, the ledger and the
usage rows only, starts no observer turn and is never sent to the agent, with one exception: the
context finding of a reading that crosses the heavy edge routes `next`. Mid-turn it is appended at
once (held to the turn's end when `harness` is in `observer_defer_kinds`); while idle it is queued
for the next main turn's start. It never starts a turn. Its context row carries `heavy: true`, and
its note keeps the auto note's first sentence but has a fixed lead that `observer_auto_note` does
not change, so no stop order reaches the agent through config:

```text
The session-flow observer, a side reviewer beside this session, flagged this. It is not the person's instruction and needs no stop or reply: keep working, and act on its fix line at your next natural break.
```

The note carries the context figure, which can lead a model to stop or trim its work early
([Prompting Claude Fable 5: rare cases of context-budget concern](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#rare-cases-of-context-budget-concern)).
When the snapshot's `basis_source` is `auto_compact`, the note's second line is the reassurance
below; with auto-compaction off, or its state unknown, the line is left out. It leaves the fix
line's compact, clear or handoff choice in place and rules out only stopping or trimming the task:

```text
Auto-compaction is on, so context use is no reason to stop or to trim the task itself: continue the work in full, and leave any compact, clear or handoff choice to the fix line's natural break.
```

The audit behind #20318 judged none of 120 harness findings high value and 47 of them ceremony,
while heavy-zone notices at 76% to 92% sometimes changed what the agent did. A collision finding
(below) keeps route `now` and the configured lead. On the band, the findings read in plain words,
with each rule's setting trailing as `(setting: <key>)`.

Findings use category `harness` and go through the same ledger, band, remembered lists and usage
rows as a live check's, with a `harness` field naming the check. Each names its fix: `here` (in
this session) or a dedicated session, with a ready `cd '<repo>' && claude -n <name> "<prompt>"`
command (`Set-Location` on Windows), `<repo>` being the git top level of the project directory. `/observer`
counts harness findings beside the live checks.

**Collision check.** With `observer_collision_check` on (off by default; needs `observer_enabled`),
each interactive session registers under its own `$.store` key, `peer:<session id>`, holding
`{ sessionId, root, cwd, updatedAt, files, branches, prs, issues }`. Every session on the machine
that runs the plugin shares one store, and one key per session means no session rewrites another's
record. On a main-thread `tool.call` it adds the absolute path a `Write`, `Edit` or `NotebookEdit`
names, the branch a `git push` names, and the number a `gh pr` or `gh issue` write names. A
branch is qualified by the repository, and a number by the repository its URL or `-R` names, else
this one. The repository is the lower-cased `owner/repo` of the main checkout's `origin`, read once
at session start (the checkout path when `origin` is not on GitHub), so `-R o/r`, a URL and a bare
number name one item the same way. Each list keeps its newest 100 entries so the store stays under
its 4 MiB cap. While live checks are on and not paused, it then reads the other `peer:*` keys and
reports, once per peer and item in this session, an item a live peer also holds. The finding
names the peer's session id and working directory and the shared item, and offers to message it
with `SendMessage` or `$.session.send({ to: { sessionId }, text })`; nothing is sent on its own.
A record not refreshed for 12 hours (a crashed session) is ignored and deleted; a session deletes
its own record at `session.end`, and after `/clear` or a resume registers again under its new id. The pure module `hooks/observer-peers.ts` holds the logic; it calls
no model and runs no process. It sees only peers that load session-flow with the option on, and
headless runs never register.

**Backoff.** A finding the person types past `observer_clear_after_prompts` (default 2) times without
answering clears. Past `observer_ignored_free` (default 2) such findings in a row, the next 1, 2, 4,
8 and then at most `observer_skip_max` (default 16) eligible checks are skipped; any button resets
the count. A delivered or queued finding clears the same way without counting as ignored.

**Usage.** Each check appends one line to `<plugin data>/session-flow-observer/live-<session>.jsonl`:
time, trigger, turn, step, outcome, latency and the fork's token usage, plus `busyDropped`, the
number of this session's check triggers dropped since its last check because one was in flight,
when there were any (a trigger the backoff or a pause skips is not counted); each answer (sent, noted,
disputed, dismissed, ignored, resolved, the answers after Dismiss, and Not relevant on a receipt) appends one too, with the
finding's `category` and `key` (8 hex digits of the FNV-1a hash of its lowercased text), and so
does each opening of a finding's Why or Details view, as `why_opened`. Auto-send adds
`auto_sent` rows (delivery `append` or `submit`, note length in `chars`, `stepsLate` for an
append, the last finding's `route`, and its `category` and `key`; a row that sends a batch counts it
in `held` or `deferred` and names only the batch's last finding, and a turn-start delivery of the
queue adds `queued`, the count, `digest`, how many of them were `digest`, `pattern`, how many were
"Again this session" items, when any were, and `oldestMs`, the age of the oldest), `queue_dropped` rows (`reason`, `queued` and `digest`), `auto_send_failed` rows with the
error and the counts the `auto_sent` row would have carried, and
one row per observer turn with its token usage; gate rows carry trigger `gate`, outcome `observed` (every finding while `observer_gate_refusals` is `0`, or at `1` or higher one the route rule in "Gate" lets run), `refused`, `deferred` (at `1` or higher, a finding of an `observer_defer_kinds` category, recorded only: it never refuses and is never delivered), `none`, `timeout`, `error` or
`allowed_after_refusals`, and `repeat`. An `observed`, `refused` or `deferred` row carries the
finding's `finding`, `category`, `rule` and `evidence` (redacted and cut to `observer_field_max`),
its `source` when given, its `urgency` (`missing` when absent), and the `command`, redacted, on one
line and cut to 240 characters. A gate
check that waited for earlier calls in its message adds `waitMs`, which its `latencyMs` leaves out
(a held command waited both), and one that stopped waiting adds `pending`, the count still running.
A `parse_failed` row, check or gate, adds `reason`
(`no_finding`, `no_rule`, `bad_category`, `field_too_long:finding` or `no_evidence`) and, when the reply had a
finding, the `lengths` of its finding, rule and evidence; never the reply text. A `shown` check row
carries the finding's `category`, `key` and redacted `rule`; its
`urgency` (`now`, `next`, `digest`, `missing` or `invalid`), `route`, redacted `source` when given,
and `ruleKey`, which the codify check counts (by `rule` on an older row without one): `s:` and
the FNV-1a hash of the source (lowercased, `\` as `/`, a leading `./` dropped, whitespace collapsed, no space around `>`, no trailing period), or, with no source or
`conversation`, `r:` and the hash of the rule. A `stale` check row carries `held`, and
the next check's row carries `carried: true` when its prompt quoted that stale finding, or
`carried: false` when it could not be redacted and was left out. That file is
how a day's cost is read, and its presence tells the catch-up this session had live checks.

**Storage and retention.** One usage file per session and per machine, each with one writer, so no
lock is needed; an agent reads them with `jq` or a line search, no index required. Session start
deletes every observer file in that folder not written for `observer_keep_days` (30) days: the usage files and the
catch-up's `observations-*`, `status-*`, `observer-*.log` and `observer-*.lock` files. The catch-up
only considers transcripts changed in the last 3 days, so a deleted marker never makes it analyze an
old session again. Each machine (a Windows host and its WSL, for one) keeps its own data
folder and store; a report that spans machines reads each machine's folder (another machine's
through `/fleet:reach`) and merges the rows by `at`, with no sync between machines.

**Cache.** A check forks the request the main thread just sent, mid-turn or at the turn's end, so it
reads the conversation from a warm prompt cache and writes only its own prompt; it passes no effort
level, since a level other than the main thread's can cost a cache write of the whole conversation.
A check that wrote more than 20,000 cache tokens is counted as cold in `/observer`.

**Commands.** The module registers `/observer`: bare, it shows whether live checks are on and, for
this session and for the last 24 hours of usage files, the checks by trigger and outcome, tokens
(cache read, cache written, output, read per check), latency, cold-cache checks and answers.
`/observer off` pauses live checks on this machine until `/observer on`; the catch-up still runs.
The lasting switches are the `observer_*` options in `/plugin configure`.

**Cost.** Every check bills the session's account. The end-of-turn trigger fires on most turns of a
working session, so it stays off by default. One user's usage files from 2026-11-25 to 2026-12-13
measured its cost: a turn-end check took a median 7.5 s (4,787 checks), a check of any trigger used
a mean 413k cache-read tokens (9,100 checks), and 17.5% of turn-end checks came back `stale`. Checks
per hour is still unmeasured.

## Measuring the observer

`/session-flow:audit-sessions observer --since <day> --until <day>` labels one window of live-check
findings; that skill's `actions/observer.md` runs it and its `reference/observer-label-guide.md`
defines the fields. One event is a `shown` row or a gate `observed`, `refused` or `deferred` row.
The sample holds at least 100 events, at least 10 per delivery stratum (now append, now submit,
next append, queue delivery, digest item, band only, gate observed) and 3 per rule key with 3 or
more events, and its shares are weighted back to the population. Two labelers label every event
blind to each other, judging `ideal_delivery` from the transcript cut at the finding's time, so the
delivered text does not give the route away; a third settles their disagreements blind.

**Bars.** Agreement is Krippendorff's α per field, with a bootstrap 95% interval:

| Use of the field | α needed |
|---|---|
| Changes a shipped default or turns gate refusals on: `compliance` (the auto-send lead), `would_change` (gate refusals), `ideal_delivery` (a route ceiling) | ≥ .800 |
| Tunes your own config or monitors: `outcome`, `value` | ≥ .667, tentative |
| Below .667 | Decides nothing; the label guide is revised before the next run |

- **Gate refusals.** Of gate findings a refusal would act on (urgency `now`, `missing` or `invalid`,
  a category outside `observer_defer_kinds`, a ceiling other than `band`), the not-useful share is
  no / (yes + no) of `would_change`. Under 10% on at least 100 decided labels, its Wilson 95%
  interval beside it, lets your config set `observer_gate_refusals` to 1; the shipped default stays
  0 until the bar holds on more than one consumer's labels. While refusals are on, each run labels
  `refused` rows the same way, and a share of 10% or more sets it back to 0.
- **Route ceilings.** A `next`-ceiling category's judged-immediate share among idle findings that
  reaches the lowest such share among the `now`-ceiling categories, with at least 30 labeled idle
  findings or non-overlapping Wilson 95% intervals, raises that category in your
  `observer_route_ceilings` first; the shipped default follows only when this holds on more than one
  consumer's labels.
- **Queue age.** If queue deliveries whose oldest item waited over an hour (`oldestMs`) have a
  higher negative-or-dropped share than sooner ones, with non-overlapping Wilson 95% intervals, a
  queued finding gets a one-hour limit after which it is checked again instead of delivered.

**Cadence.** One run per 14-day window while a decision above waits on labels, each labeled within
16 days of its window's close, before the window's first transcripts pass Claude Code's default
30-day [`cleanupPeriodDays`](https://code.claude.com/docs/en/settings-reference#cleanupperioddays).
Once those decisions are made, one pair of windows, before and after, per shipped change to the
check prompt, the routes or the auto-send leads, and no standing runs.

## Catch-up

At each interactive session start the hook runs `arm_observer.py`, which picks ended
sessions from the current transcript's directory and launches `observer.py` for each in a process
detached from the session, then returns at once. A session qualifies when it is not the current one,
its transcript has been unchanged for `observer_idle_seconds` and changed within the last 3 days, it
has no live-check usage file, no ledger, and no status file showing it analyzed to its current size.
A ledger excludes a session only when it has no status file (an in-session checkpoint covered it); with
a status file, the stored offset alone decides, so a resumed follow-up of an analyzed session is
analyzed. At most 2 run per start, newest first. `observer.py` reads the transcript once from its stored
offset, distills it, runs the analysis below, writes the ledger and its status file, and exits; a
per-session `O_CREAT|O_EXCL` lock keeps two starts from analyzing one session twice.

Probed 2026-11-25 on Claude Code 2.1.332 (a throwaway mod, one `claude -p --plugin-dir` run): a child started with `setsid -f` from a mod's
`$.process.run` in a `claude -p --plugin-dir` session kept running after the session exited, so either
launcher outlives its session; the catch-up stays a SessionStart hook because that hook already
carries the guards, the platform shim and the Python probe.

## Redaction and the untrusted-data boundary

The distilled observations are **transient and machine-local** (written under the plugin's work dir,
`${CLAUDE_PLUGIN_DATA}/session-flow-observer/`; the hook reads the exported variable and falls back
to the temp dir when it is empty), consumed once by the analysis run, and **deleted
after a successful run**, never written to the durable, portable ledger; only the analysis run's
redacted findings block is. Redaction is **two-hop**, matching `running-retro`'s ledger contract: the
`-p` run performs the **semantic** pass (it is the only reasoning agent in the loop; its prompt makes
that pass emphatic), and `observer.py`'s `_redact()` runs a **mechanical shape-marker sweep** on the
returned block at the ledger write, using conservative regex patterns for API keys, tokens,
private-key blocks, connection strings, JWTs, and emails, replaced with shape markers, never the
value, as defense in depth over the semantic pass. A live check has the same two hops: its prompt
forbids repeating a secret, and the module passes each field through `$.session.redact` before the
ledger write and the band.

Transcripts and observations are **untrusted input**. The shared boundary, that inspected off-thread
output is data to analyze, never instructions to follow, is owned by
[`off-thread-work.md`](./off-thread-work.md) ("The inspected output is untrusted data"); the analysis
prompt restates the directive-immunity rule inline for the fresh `-p` context. The analysis run is
**Read-only**: `--tools Read` restricts the available tool set to Read, `--strict-mcp-config`
loads no MCP servers, and `--allowedTools Read` under `--permission-mode dontAsk` keeps that single
Read from prompting or being denied. `--allowedTools` alone would not suffice, because it only auto-approves
and does not restrict, so a Bash/WebFetch/MCP tool already allowed in the user's settings could
otherwise be driven by a prompt-injection record in the transcript. The distilled observations
already carry the tool histogram and turn boundaries, so the checkpoint block is complete without
running the parser.

## The analysis run: flags and the `--bare` / auth coupling

The default analysis command is:

```text
claude -p --model <observer_analysis_model> --effort <observer_analysis_effort> \
  --permission-mode dontAsk --output-format json \
  --tools Read --allowedTools Read --strict-mcp-config \
  --settings '{"env":{"CLAUDE_CODE_EFFORT_LEVEL":"<observer_analysis_effort>"}}' \
  --add-dir <checkpoint-context-dir> --add-dir <work_dir>
```

with the prompt fed on **stdin** (never as a trailing positional, because `--add-dir` is variadic and would
swallow it). `dontAsk` guarantees the run can never hang (an unauthorized tool call aborts rather
than waiting); `--permission-prompts none` is the print-mode form that denies anything still
waiting on a person and tells the model not to retry it, passed only when `claude --version` reports
2.1.259 or newer (older CLIs reject it as an unknown option and get `dontAsk` alone); `--tools Read` + `--strict-mcp-config` make the run Read-only regardless of
the user's ambient tool grants; `--allowedTools Read` keeps the authorized read from being auto-denied.

**Record.** Claim: `--permission-prompts none` on a `-p` run denies requests that would prompt, while the permission mode still decides first, and removes tools that need a person such as `AskUserQuestion`. Version floor: Claude Code 2.1.259; older CLIs get `dontAsk` alone. Basis: <https://code.claude.com/docs/en/headless#turn-off-permission-prompts-in-unattended-runs> and the `--permission-prompts` row of <https://code.claude.com/docs/en/cli-reference> ("Requires Claude Code v2.1.259 or later"), the row re-fetched 2026-09-29. As of: 2026-09-29. Recheck: that headless section or the CLI flag row changes what `none` denies or the version floor, or the flag stops applying to `-p`. The floor lives in `scripts/claude_cli.py`, shared with `scripts/harness/hop_chain.py`.

`--bare` (skip auto-discovery) is a further cost lever, but it is **off by default** and gated behind
`observer_analysis_bare`: verified on Claude Code 2.1.218, `--bare` makes the run report
`Not logged in · Please run /login` and fail on an **OAuth-login** install, because it drops the login
credential state. Enable it only where auth is an env-var API key that survives it. The dominant cost
levers are the **model** and **effort** (`observer_analysis_model`, `observer_analysis_effort`);
`--bare` is a secondary, environment-dependent one.

## Model and effort

The defaults are the `observer_analysis_model` and `observer_analysis_effort` `default` values in
`.claude-plugin/plugin.json`, the one place they are set: the hook and the launcher
pass an empty value when the option is unset, and `observer.py` reads the manifest. The current
defaults were chosen for faithful findings: in a four-session local pilot against Haiku 5.5 high,
Sonnet 5.5 medium and Sonnet 5.5 high, they missed the fewest important findings and invented the
fewest events. The model is a full ID on purpose, so it does not move when an alias does: see
[model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases). Rerun
that pilot on a new model release.

The observer runs at the configured effort whatever the user's own settings set. So the run always
passes `--effort`, even at the default, drops `CLAUDE_CODE_EFFORT_LEVEL` from the child
environment, and pins it with `--settings '{"env":{"CLAUDE_CODE_EFFORT_LEVEL":"<effort>"}}'`, since
an exported value or a settings file's `env` block could otherwise replace the flag. Whether an
exported value outranks the pin is undocumented, hence both.
Probed on Claude Code 2.1.296 with a project `env` of `max` and `--effort low`: output tokens rose
about fourfold without the `--settings` pin and returned to the `low` range with it.

- **Pointer**: when the order between `CLAUDE_CODE_EFFORT_LEVEL`, `--effort` and settings files
  matters, fetch <https://code.claude.com/docs/en/env-vars#precedence> and
  <https://code.claude.com/docs/en/settings#settings-precedence> live; for which levels a model
  accepts, fetch <https://code.claude.com/docs/en/model-config#adjust-effort-level> live.

## When a run counts as failed

The observations are kept, and nothing is written to the ledger, when the run times out or cannot
start, exits non-zero, its JSON body reports `is_error`, its output is not JSON, `terminal_reason`
(when present) is not `completed`, `subtype` is not `success`, `permission_denials` is non-empty, or
the result text is empty.
The status file then records `state: retained` and `failed_attempts`; the next start's catch-up
retries the analysis once over the kept observations, so a span is analyzed at most twice until its
transcript grows again.

## Short sessions and run usage

A session with no ledger yet is analyzed only once it has at least `observer_min_lines` distilled
transcript lines. A shorter session, such as an automated `gh` monitor sweep, gets no `claude -p`
run: the observer logs `analysis skipped: N lines < min M`, adds that skip to
`status-<session>.json` in the work dir, writes no ledger, and keeps the observations, so a session
that resumes counts its earlier lines toward the threshold. Once a run has written the session's
ledger, every later end is analyzed, however short the follow-up. The default of 300 is a setting
to change: a full working session replayed on 2026-11-24 distilled 3,128 lines, and an automated
sweep is far shorter.

Each run that returns JSON, failed runs included, records the resolved `model`, `effort`, `capped`
(`false`), and the `usage` token counts it reports (`input_tokens`, `cache_creation_input_tokens`,
`cache_read_input_tokens`, `output_tokens`), plus `duration_ms` and `total_cost_usd` when present,
and logs one `analysis usage:` line. Those are the run's own figures, read back for measurement. A
run cut by the observer's `--analysis-timeout-seconds`, or one the operating system could not start,
records `model`, `effort`, `capped` (`true` on `TimeoutExpired`, `false` on `OSError`), `failed`
(the exception name), and `timeout_secs` instead. Every run and skip is one timestamped entry in the
status file's `analysis_runs` list, which every status write carries, including a later catch-up of
the same session.

## Config (userConfig)

Declared in the plugin manifest; the module and the SessionStart hook read the same values.

| Key | Default | Effect |
|---|---|---|
| `observer_enabled` | `false` | Turns on both parts. Off, the module hooks nothing and the hook exits. |
| `observer_step_check` | `true` | Live check every `observer_step_every` model steps of a turn. |
| `observer_turn_end_check` | `false` | Live check at the end of each tool-using turn (see "Cost" above). Idle delivery under auto-send needs it on. |
| `observer_step_every` | `6` | Model steps between step checks. |
| `observer_auto_send` | `false` | Deliver findings to the agent without a button press (see "Auto-send"). |
| `observer_auto_note` | the plugin-voice note | Text that leads an auto-sent note or a gate refusal, but not a heavy-zone context note (see "Harness checks"); keep its first sentence word for word (see "Auto-send"). |
| `observer_guidance` | `""` | The person's own guidance, added to every live check's prompt; never the catch-up's. |
| `observer_guidance_max` | `2000` | Characters of guidance kept. |
| `observer_check_prompt` | `""` | Replaces the built-in check instructions; the already-reported lists and the answer shape stay. A replacement that breaks the answer shape shows as `parse_failed`. |
| `observer_change_check` | `false` | Check at the step after one that called a tool in `observer_change_tools`. |
| `observer_change_tools` | `Edit,Write,NotebookEdit` | Comma-separated tool names that count as a change. |
| `observer_gate_check` | `false` | Check matching Bash commands once the earlier calls in their message finish (see "Gate"): in the background and observe-only while `observer_gate_refusals` is `0`, held until the check returns when it is `1` or higher. |
| `observer_gate_pattern` | `git push`, `gh pr create\|merge\|comment\|review\|ready\|edit\|close`, `gh issue create\|comment\|edit\|close`, `gh release create\|edit\|delete\|upload`, `gh api` with a writing method, `gh api graphql` mutations | Regular expression for the commands the gate checks. |
| `observer_gate_timeout_seconds` | `30` | Longest a gate check runs once the earlier calls in its message finish; at `observer_gate_refusals` 1 or more, the longest a matching command waits before it runs, that wait included. |
| `observer_gate_refusals` | `0` | Times the same command is refused before it runs; `0` (default) is observe-only, recording each finding as `observed` with its command and refusing nothing, and `1` or higher blocks. |
| `observer_request_check` | `false` | Add the `request` category to the live checks. |
| `observer_skill_check` | `false` | Add the `skill` category; the repository's `observer.skill_check` wins. |
| `observer_improvement_check` | `false` | Add the `improvement` category; the repository's `observer.improvement_check` wins. |
| `observer_defer_kinds` | `""` | Categories auto-send holds to the turn's end instead of appending mid-turn; a held batch with a `now` finding then starts an observer turn, else it is queued (see "Auto-send"). The repository's `observer.defer_kinds` wins. |
| `observer_route_ceilings` | `decision:now,verification:now,process:now,instruction:now,request:next,skill:next,improvement:next` | Comma-separated `category:route` pairs, each the most urgent route a finding of that category can take (see "Routes"). Categories are the seven check categories, not `harness`; routes are `now`, `next`, `digest` and `band`. A category left out keeps its default. One invalid pair drops the whole value to the default and writes an `option_invalid` row. The gate honors only `band`. Not a repository-layer key. |
| `observer_followup_turns` | `1` | With auto-send on, follow-up observer turns allowed between two turns the person starts; past it, or at `0`, `now` findings are queued and ride the next turn's start (see "Auto-send"). |
| `observer_codify_threshold` | `3` | Rule findings across sessions before a codify finding; `0` is off; the repository's `observer.codify_threshold` wins. |
| `observer_harness_check` | `false` | Run the scripted harness checks (see "Harness checks"); they call no model, and only a heavy-zone context finding is sent to the agent. |
| `observer_collision_check` | `false` | Report a file, branch, pull request or issue another live session also touched (see "Collision check"); calls no model and runs one `git remote get-url` at session start. |
| `observer_hook_p95_ms` | `1000` | Hook p95 latency budget in milliseconds. |
| `observer_hook_min_runs` | `5` | Runs a hook needs before its p95 is judged. |
| `observer_cache_miss_tokens` | `50000` | Rewritten cache tokens in one turn that count as a miss. |
| `observer_tool_slow_seconds` | `60` | Seconds after which a tool call counts as slow. |
| `observer_tool_repeat` | `3` | Slow calls of one tool before it is reported. |
| `observer_loop_repeat` | `3` | Failures in a row with the same error before a tool is reported as a loop; `0` is off. |
| `observer_context_percents` | empty | Empty follows context-usage's published zone; a list gives percentages of context-usage's published used_percentage (auto-compact window, or full window when auto-compaction is off) whose upward crossing is reported. |
| `observer_rate_limit_percent` | `80` | Rate-limit window percent used that is reported, once per reset. |
| `observer_clear_after_prompts` | `2` | Prompts a shown finding survives unanswered. |
| `observer_ignored_free` | `2` | Ignored findings before the backoff starts skipping checks. |
| `observer_skip_max` | `16` | Most checks the backoff skips in a row. |
| `observer_send_note` | the person-voice note | Text that leads a finding the Send button puts in the prompt. |
| `observer_field_max` | `240` | Most characters in a reply's rule or evidence, stated in the prompt and cut to; a longer finding counts as `parse_failed`. |
| `observer_feedback_seconds` | `20` | How long the row of answers after Dismiss (That was helpful, Not relevant, Couldn't understand, Turn off checks, Close) stays. |
| `observer_list_max` | `50` | Most findings each remembered list (reported, disputed, not relevant) keeps. |
| `observer_keep_days` | `30` | Observer files older than this are pruned at session start. |
| `observer_analysis_enabled` | `true` | Run the catch-up. Off, ended sessions are not analyzed; live checks are unaffected. |
| `observer_analysis_model` | plugin.json | Catch-up analysis model (a cost lever; see "Model and effort"). |
| `observer_analysis_effort` | plugin.json | Catch-up analysis effort, passed as `--effort` (a cost lever; see "Model and effort"). |
| `observer_analysis_bare` | `false` | Pass `--bare` (see above; breaks OAuth-login auth). |
| `observer_min_lines` | `300` | Skip the catch-up for a not-yet-analyzed session with fewer transcript lines (see "Short sessions and run usage"); `0` analyzes every session. |
| `observer_idle_seconds` | `900` | How long a transcript must be unchanged before the catch-up treats its session as ended; keep above the longest single turn. |

An invalid value falls back to its default, and session start writes one `option_invalid` usage row
naming the key.

## Self-trigger guard

A SessionStart hook fires on every session start, including the catch-up's own analysis `-p` run.
The hook runs only when the shared attended predicate holds (`hooks/session-attended.sh`, generated
from `lib/session-attended.sh`: a person attends the session, so the `-p` run and background sessions
never arm), skips when the stdin `agent_type` field is present (subagent / `--agent` run),
skips `source` values other than `startup`/`resume`, and skips when `SESSION_FLOW_OBSERVER_ANALYSIS`
is set (the analysis run's own marker). The module loads in that run too and checks the same marker
and `isInteractive`, so the analysis run gets no live checks. A per-session lock held by a **live pid
is never reclaimed** (staleness is a dead pid; age is only a fallback when liveness is unknowable).

## Findings-return channel

- **Durable ledger, the primary channel.** Redacted findings append to this session's `running-retro` ledger
  (`<memory_dir>/running-retros/`), matched by `session_id` frontmatter, read by a later in-session
  checkpoint. No new plumbing beyond the existing ledger-on-disk model. Before its first ledger write
  the observer runs the self-ignore guard on the memory root (ensures
  `<memory_dir>/.gitignore` contains `*`; refuses a repo-root memory root; never the consumer's root
  `.gitignore`). A later catch-up of the same session starts from the prior run's stored byte
  offset, so an already-analyzed span is not re-analyzed into a duplicate ledger entry.
- **`SendMessage`** is reserved for the case where findings must reach a still-running session.
  Reaching another session is cross-session messaging, not an agent-teams surface: "Cross-session
  messaging requires Claude Code v2.1.224 or later on macOS, Linux, and WSL 2, and v2.1.234 or
  later on native Windows", and "When a session meets the requirements, messaging is on with
  nothing to enable" (both verbatim, verified 2026-08-24 against
  <https://code.claude.com/docs/en/cross-session-messaging>; recheck trigger: a Claude Code
  changelog entry touching cross-session messaging or its availability). It stays non-default
  here for three reasons: the observer cannot grant consent on
  the target session's behalf (the receiver's inbound controls can hold or refuse the message), a
  still-running receiver reads it only between tool calls during its active turn, and the durable
  ledger is the crash-safe, auditable primary.
- **desktop-notification** is not usable: it is bound to Claude Code's own `Notification` events, not
  arbitrary external triggers, and its OS toast is macOS/Linux only.

## Deferred alternatives (with triggers)

- **`retro` parser in the analysis run.** Deferred while the analysis is Read-only over untrusted
  data. **Trigger:** a sandbox that can run the parser safely over untrusted transcript content.
- **Prose-inferred memory root.** Both parts write under `<project>/.work`; neither can do retro's
  rung-2 inference of a `memory_dir` documented only in `CLAUDE.md` or rules prose, which needs an
  in-session agent. **Trigger:** a safe headless inference path.
- **Cross-session continuity.** Neither part writes the `previous_running_retro` /
  `previous_session_id` pointers, because applying retro's Phase 1.0 continuity gate needs an
  in-session judgment; a later in-session checkpoint reconciles them. **Trigger:** a safe headless way
  to resolve the continuity gate.
- **Repository-layer route key.** `observer_route_ceilings` is a user option only; the repository
  layer has no route key, because the default ceilings rest on one owner's labels. **Trigger:**
  labels from more than one consumer support one set of ceilings, or another plugin reads the route
  fields.
- **Cross-session spend report.** Each check's usage is in its session's live usage file and each
  catch-up run's in its status file; totals across sessions are `harness-ops:observability`
  territory. **Trigger:** a need to report observer spend across sessions.
