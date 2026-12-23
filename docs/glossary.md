# Glossary

The project's ubiquitous language: terms this marketplace has deliberately resolved, so the same
words carry the same meaning in conversation, skill bodies, docs, and commit messages.

This file records **vocabulary only**: what a term is, and which names were considered and
rejected for it. The reasoning behind a decision lives in the artifact that made it; entries cite
that artifact rather than restating it. New terms are curated through
`/domain-driven-design:ubiquitous-language curate` rather than hand-written, so the entry discipline stays
uniform. An `Avoid:` line marks words we rejected for that entry; use the entry's term instead.

This marketplace is a single language context, so there is no glossary index: every entry below
applies repository-wide.

Naming rule: split a concept into its core responsibilities and name each piece so the pieces
compose, as **approve** is the triage verdict followed by **admission**.

## Terms

### AFK criterion

The test of whether remaining work is scoped to run without a human at the keyboard: no decision
still owed to it, no mid-flight approval it must stop for.

Avoid: away-from-keyboard check

### asset rush

The failure mode where a session drives toward producing the deliverable while the job is still
reaching shared understanding of what the deliverable should be. Names the critique that the
interview-first pipeline answers.

### shared understanding

The state where the people on a task agree on the problem, its constraints and what done means,
confirmed in their own words before the deliverable is built.

Avoid: design concept

### context load

What a surface costs an agent that reads it: its tokens, charged on every session for always-loaded
ones, and the adherence a longer instruction file loses
([memory: write effective instructions](https://code.claude.com/docs/en/memory#write-effective-instructions)).
A budget separate from cognitive load below.

### cognitive load

The attention a human maintainer pays to hold where things live across a doc set. Ten small
fragment files can be cheap in context load and expensive in cognitive load.

Avoid: mental overhead

### navigation pointer

A curated entry in an instruction file that routes a reader to a genuinely non-obvious document the
work depends on, stating where to look and when to look there. Distinct from a file-by-file inventory,
which an agent can rebuild from the tree and which the memory audit flags. Distinct from a **pointer
record**, which records a decision about something an upstream source owns.

Avoid: highway, stale highway

### phase boundary

The moment a stage has produced its artifact and the next has not begun.

### save-point

What a session leaves for a fresh session to resume from: a resume prompt, always, plus an optional
handoff file the prompt points to.

Pushed commits with no pull request are PR-less, not a save-point.

Avoid: checkpoint (for a save-point)

### handoff file

The file in `handoffs/` that the resume prompt points at, holding only what the next session acts
on, in every handoff shape.

Avoid: hot file, resume file

### archive file

The append-only file under `handoffs/archive/<chain>/` holding what one handoff moved out of the
handoff file, read only through a pointer in it.

Avoid: hop file

### reminder

An item not yet started, carried across handoffs until its trigger (a time, a condition, or the
chain's close) fires, then raised to whoever acts on it. Distinct from off-thread work, which is
already running, and from a deferred item, which is an **admission** outcome.

### focus file

`<plugin data>/focus/<session>.md`, the per-session text a `session-flow` PreCompact hook prints to
steer compaction. "Focus" is Claude Code's word for `/compact` guidance
([context window: when your context fills up](https://code.claude.com/docs/en/context-window#when-your-context-fills-up));
"focus file" is ours.

### primary source

A record read directly from its origin, unmediated: the on-disk transcript, a live documentation
page, a shipped script's actual emitted strings. Stays primary across compaction.

Avoid: original source

### secondary source

A description or summary standing in for a primary source: the model-visible conversation after
compaction, a header comment describing code beneath it, another agent's summary.

### light zone

The healthiest of `context-usage`'s three context zones (`light` / `moderate` / `heavy`), naming
the band rather than any token figure.

Avoid: smart zone

### unknowns quadrants

The four-way pre-prompt breakdown used to decide which unknown-finding pass a task needs, owned by
[`finding-your-unknowns.md`](finding-your-unknowns.md).

### seam

A word with five defined senses in this repository, each owned by one file. Say which one is
meant; a bare "seam" outside these files reads as the module-design sense.

- module design: the spot where one adapter is swapped for another with no edit there
  ([`plugins/architecture/reference/vocabulary.md`](../plugins/architecture/reference/vocabulary.md)),
  the only sense an architecture finding uses;
- a presence-gated reference from one plugin to another
  ([`contracts/seam-phrasing/README.md`](contracts/seam-phrasing/README.md));
- the provider-neutral interface to a work-item tracker
  ([`plugins/work-items/reference/tracker-seam.md`](../plugins/work-items/reference/tracker-seam.md));
- the autonomy plugin's binding and runner interfaces
  ([`binding-seam.md`](../plugins/autonomy/reference/binding-seam.md),
  [`runner/seams.md`](../plugins/autonomy/reference/runner/seams.md));
- the four channels through which a consumer configures a plugin
  ([`migration-playbook.md`](migration-playbook.md#extensibility-contract-v21-the-four-seams)).

Each sense keeps its name by a recorded decision.

### harness

The program that runs a model as an agent, giving it tools and instructions and repeating the
model-then-tools cycle ([Claude Code glossary](https://code.claude.com/docs/en/glossary)): Claude
Code here, and in **vendor routing** any agent CLI a delegated task runs in. In testing,
performance and eval work, a harness is instead the code that runs a test, benchmark or eval;
write *test harness* wherever a reader could take it either way.

### Work items

**work item** (short: **item**)

A node in the tracker's dependency graph, the same node through planning, implementation and
review.

Also called: ticket, issue

States: escalated (a lane handed it to a person), parked (the operator set it aside for a person),
deferred (admission held it until there is room)

### container

A work item carrying the container label, grouping the items beneath it
([`label-taxonomy.md`](../plugins/work-items/reference/label-taxonomy.md#maps-and-containers)).

### wayfind map

A work item carrying a wayfind-prefixed label, the root of one `/planning:wayfind` map of decision
items ([`label-taxonomy.md`](../plugins/work-items/reference/label-taxonomy.md#maps-and-containers)).
Not a container.

### spec container

The container `/work-items:decompose` publishes over one plan or spec, standing for one macro
journey (discovery through review) whose items share one execution shape.

### frontier

The set of work items ready to take now: open, unblocked, unassigned, and neither a container nor
a wayfind map item ([`CONTRACT.md`](../plugins/work-items/tools/work-item-tracker/CONTRACT.md)
`list-frontier`). Scoped to one container, it is that container's frontier.

For the model level the word is **frontier tier**, a capability tier.

### slice

The per-topic working folder that holds a topic's plans and research, never committed. Also
written **memory slice** or **topic slice**; a folder nested inside one is a **sub-slice**.

A work item cut through every layer is a **vertical slice**.

### vertical slice

A work item cut as a narrow but complete path through every layer, verifiable on its own and small
enough to finish in one fresh context window.

Avoid: slice (bare **slice** is the topic folder)

### canonical role

A fixed name for a meaning a tracker label carries. Skills use the role name, and each repository's
tracker binding supplies the label.

### autonomous-eligible

The role, and final triage state, of a briefed work item an agent may claim with no person present:
it has no open decision, or one defaulted to a recommended answer a maintainer can veto before
merge.

Shown to users as: configurable per binding (default `agent-ready`)

### human-gated

The role of a work item that waits for a person to decide or act before work proceeds: an
irreversible act, a person's consent, a secret, an unmade design choice, a security issue or a cost.

Shown to users as: configurable per binding (default `needs-human`)

### triage

The intake verdict on a work item: whether its claims hold, whether it is specified enough to build,
and who may build it (`/work-items:triage`). The
`intake-triage` lane, the `triage-sweep` job and the `needs-triage` status carry this sense.

Avoid: mutant triage, survivor triage (use **classify survivors**)

### classify survivors

Sorting each mutant that survived a mutation run as productive, equivalent or arid, in a context
that did not produce it (`/mutation-testing:audit --phase classify`).

Avoid: triage (for surviving mutants)

### approve

The step that decides a work item will be built, in two pieces: the triage verdict, a judgment of
intent, security and cost that sets `status: ready`, then **admission**, which applies rules and
capacity with no model.

### admission

The check, with no model, that decides from rules and capacity which `agent-ready` issues have room
to be built now and which are deferred, blocked or skipped: the second piece of **approve**
(`on-work-admission.yml`, which calls `admit-work-items.yml` in `melodic-software/ci-workflows`). It
reports its decision and changes no issue; `on-work-implement.yml` picks the issue it builds. The
ADR admission test (`/architecture:adr`, the "Admission test (advisory)" step) is a separate sense.

Distinct from the **queue**: the `agent-ready` issues waiting for a build run.

Avoid: approval, commitment point

### elaborate

Intake's step that drafts the intended outcome, acceptance criteria and open questions for a thin
issue, or lists the done-when items a lane run cannot do on a held one, and posts them as the lanes
App's elaboration comment, progressive elaboration in the PMI sense. The same step splits a Size
Large issue into native sub-issues, or posts why it does not. No lane runs it today;
`/source-control:babysit-prs` still reads its comments. Distinct from the pull-request
refinement and unblocking stage (`on-pull-request-unblock`). The comment keeps its stored
`<!-- intake-triage refinement -->` marker.

Avoid: refine (for intake)

**`status: confirmed`**

A work-item status with two meanings today, kept apart by context until the park states are
decided on [#19771](https://github.com/melodic-software/claude-code-plugins/issues/19771):
**verified** in **triage** (the claim held up,
`/work-items:triage`), and parked by `/source-control:babysit-prs` when it closes a pull request
whose issue has used its fresh attempts (`merge.verify-cap-attempts`).

### work class

One of the classes (C1 to C5) a unit of work falls into, assigned by its blast radius,
reversibility, input provenance and verifiability, not by its description.

Avoid: risk class (for a work class)

### security-surface work

Work that changes how the system authenticates, authorizes, handles tokens or secrets, grants
permissions, or crosses a network boundary: a property of the work beside its work class, not a
work class. Owned by the loop-lane convention's
[capability tiers](contracts/loop-lane/README.md#3-capability-tiers). Distinct from the `autonomy`
plugin's security surface, the security binding agents cannot write.

Avoid: security-surface work class

### Lanes and pull requests

### lane

One worker with a single authority, run as a CI workflow or a local loop, that serves one
**stage** and never does another lane's job
([pr-pipeline convention, Lanes](conventions/pr-pipeline/README.md#lanes)). Bare *lane* means this;
the qualified forms below name a run mode.

Avoid: task, factory workflow

### stage

The lifecycle step a lane serves, declared per CI lane in
[`automation.json`](../automation.json), one of `intake`, `admit`,
`build`, `refine`, `review`, `fix`, `verify`, `hold`, `merge` and `post-merge`, plus `upstream` and
`maintenance` ([pr-pipeline convention, Stages](conventions/pr-pipeline/README.md#stages)). A step
of the session workflow, interview through retro, is a workflow stage, the sense **phase boundary**
uses.

Avoid: explore (for intake triage)

### software factory

Every lane together, from intake through post-merge and maintenance.

Also called: kitchen

### lane leg

One Claude Code session inside one CI lane run, on one credential
([`pull.mjs`](../scripts/lane-transcripts/pull.mjs) `LEGS`).

### lane output format

The one shape for what a lane posts on a PR comment, check run, step summary or step log: a
heading, a plain verdict line, at most five bullets, then the **lane-outcome record** where the
surface carries it ([lane output format](contracts/loop-lane/lane-output-format.md)). Distinct
from the lane-outcome record, which names only the structured JSON part
([lane-outcome record](https://github.com/melodic-software/ci-workflows/blob/main/docs/lane-outcome.md)).

### brake

A mechanism that slows or stops work on its way to merge: a hold, a cap, a gate.

### accelerator

A mechanism that moves work forward with no person: an auto-admit, an auto-merge, a chained
trigger.

### loop lane

A lane run as a local loop: a long-running session that repeats one single-pass mechanic over a
repository's backlog or pull-request queue, either standing or draining until the queue is empty.

### pipeline lane

One workflow of the pull-request pipeline, named for that workflow, that does one job no other lane
does.

### CI lane

Any lane that runs as a CI workflow, inside the pull-request pipeline or not.

### attended queue

The escalated and held work that waits for a person, and the session in which a person works it.

Avoid: human queue

### PR hold

A stop on merging a pull request until it is lifted. Which holds each gate enforces, and the
hold convention, are in `docs/contracts/loop-lane/README.md`.

### merge rung

A level of merge authority a repository grants its lanes, from human-only merge upward.

### merge-risk rating

A model's rating of one pull request head, from LOW to CRITICAL, posted by the lanes App
([pr-pipeline convention](conventions/pr-pipeline/README.md)).

Avoid: risk score (that is the diff risk score)

### diff risk score

A deterministic score of a pull request's diff, LOW, MED or HIGH, with the reason codes behind it.

Avoid: merge risk, babysit risk (merge risk is the merge-risk rating)

### changelog fragment

A note a pull request adds for each plugin it changes, declaring the version bump (or none) and the
release notes. A release turns a plugin's pending fragments into one version and changelog entry.

### Evals

### eval hold

The **PR hold** that keeps a pull request from merging until eval evidence names its current head:
`do-not-merge` with a `reason=eval` line. Who adds and lifts it:
[evals.md, Where and on what](review/evals.md#where-and-on-what) and
[Cross-lane PR hold](contracts/loop-lane/README.md#cross-lane-pr-hold).

### compare run

A `pr-run-plugin-evals.yml` run in `mode: compare`: a pull request's selected deterministic cases
run in two arms, the plugin text at its merge base and at its head, and a PASS posts the eval-pair
record. With `probes: true` the arms run the plugin's invocation probes and no record is posted. A
suite run (`mode: suite`) runs cases on one ref instead
([evals.md](review/evals.md#where-and-on-what)).

### cannot-start cause

A compare run's own record that it ran no arm, the `<cause>` of its succeeded
`Compare Cannot Start: <cause>` job. `compare-refused`, `compare-tool-not-granted`,
`compare-selection-not-granted` and `compare-key-stopped` each release an eval hold to a merge and a
default-branch suite run ([evals.md](review/evals.md#where-and-on-what)).

### Ceilings and baselines

### ratchet

A checked-in ceiling on a count that fails CI when the count rises and is lowered as the count
falls, so the count only moves down. Any counter can be ratcheted: lint violations, suppressions,
performance or check counts (`/toolchain:ratchet`).

### ceiling

The highest count a ratchet allows for one counter, recorded in the ceilings file.

### baseline

A word with two senses; say which one is meant.

- check: the checked-in list of offenders a check lets through while they are paid down, one entry
  per file, rule hit or exemption; a ceiling holds a count, a baseline its members
  (`/toolchain:ratchet`, its zero-entries rule). For a lint
  rule it is the linter's own baseline file, or a per-file counter where the linter has none.
- measurement: the value measured before a change, which the after value is compared against
  (`/performance:snapshot`, `/verification:measure`).

Actions: clear (Avoid: graduate, promote), deleting a check baseline once it is empty

### baselined rule

A lint rule enforced at error severity whose existing violations a baseline holds
([`linters.md`](review/linters.md)).

Avoid: lenient rule, paying-down rule

### Models

### capability tier

One of the ordered levels of model capability (frontier, strong, balanced, fast) that work is routed to,
named by order and never by model family. Standards'
[model levels](https://github.com/melodic-software/standards/blob/main/components/model-routing/README.md)
defines each one.

Avoid: model tier

### model-adaptation chapter

A chapter for one model version, read when a session runs on that version, stating what the
playbook does differently on it.

Avoid: delta chapter

### Vendor routing

### vendor routing

Choosing the vendor (Claude, Codex or Gemini), harness, model and effort for one delegated task,
owned by [`vendors.md`](../plugins/multi-agent/reference/vendors.md). Distinct from routing a
Claude model and effort to an agent role, which `/multi-agent:route <role>` does.

### work type

A kind of work routed on its own, such as coding (review, debugging and game development
included), web UI, knowledge work or image generation.

### workload

A word with two senses; say which one is meant.

- benchmark workload: the subject matter a benchmark measures within a work type, such as terminal
  work or multi-file editing within coding. Sources are counted per benchmark workload.
- routing workload: a category of work a `/multi-agent:route` role can give its own model and
  effort, such as `mechanical`
  ([`config.md`](../plugins/multi-agent/reference/config.md)).

Avoid: slice (bare **slice** is the topic folder)

### benchmark registry

The list of benchmarks and provider result pages vendor routing may read. Each row is a pointer to
a page; the scores stay on the page.

### permanent row

A benchmark registry row with status `permanent`: it has passed the longevity, accuracy and
coverage tests. A new row starts with status `support-only`
([`vendors.md`](../plugins/multi-agent/reference/vendors.md)).

### leading source

A permanent row that publishes an error range for its scores, so it can show a lead or a tie.

### abstain

What a benchmark does for a vendor whose current models it does not test: it neither supports nor
blocks routing work to that vendor.

### error range

The plus-or-minus a benchmark states beside a score. A lead smaller than it is a tie.

### trial

Routing work to a vendor's model, version and effort not yet proven on a machine
([`vendors.md`](../plugins/multi-agent/reference/vendors.md)).

States: running, then proven (routing may send it work on that machine with no new trial) or failed.

### Configuration

### personal override

The gitignored per-person layer of the config cascade, the highest of its four layers
([`locations.md`](contracts/config-cascade/locations.md)).

Avoid: overlay

### fallback chain

The one order of media a view steps down when its preferred medium is unreachable, owned by the
medium registry ([rendered views](contracts/rendered-views/README.md#reachability-and-the-fallback-chain)).
The word it replaced is retired in [`vocabulary-senses.json`](../scripts/vocabulary-senses.json).

### Standards

### team standards

The standards a repository commits for everyone who works in it, `docs/standards/` by default; on
a direct conflict they win over personal standards
([standards contract](contracts/standards/README.md#layers-and-precedence)).

### personal standards

The standards one person keeps for themselves: `~/.claude/standards/` for every project, and
gitignored `*.local.md` files under the standards directory for one repository. They may add to or
tighten team standards; on a direct conflict the team standard wins
([standards contract](contracts/standards/README.md#layers-and-precedence)).

Avoid: your additions

### subscribed standards repo

A standards repository read live from its `main` branch instead of copied, such as the one a
repository names as its org layer
([standards contract](contracts/standards/README.md#org-layer)).

Avoid: preference pack, taste pack

### guidance

Advisory engineering positions a repository publishes beside its standards, one topic file per
`area.topic` id: weighed below every standards layer and never enforced
([standards contract](contracts/standards/README.md#guidance-layer)). The `engineering-guidance`
plugin loads, adds and checks guidance and ships none
([engineering-guidance](../plugins/engineering-guidance/README.md)).

Avoid: shipped concepts, concept catalog

### Planning

### Brief

The section of a `PLAN.md` that `/planning:interview` locks for an engineering task: its goal,
constraints, acceptance criteria and assumptions.

Avoid: contract

### collaborative canvas mode

The `/visualization:visualize` mode where a person and the agent draw and revise one live canvas
(tldraw or Excalidraw) over several turns; the final text diagram, not the canvas, is the record
(`/visualization:visualize`).

### Upstream records

### pointer record

Our decision, in our own words, about something an upstream source owns, plus a pointer to the
exact upstream section, issue or probe. It stores no upstream value. Distinct from a **navigation
pointer**, which routes a reader to a document inside the repository.

**stored value** *(the upstream-drift sense)*

A number or string copied or measured from an upstream source and kept in our text, with an as-of
date and a recheck trigger.

### recheck trigger

The stated observable event, never a bare date, whose firing obliges re-deriving a stored value or
the decision the trigger guards.

Avoid: revisit trigger, re-derivation trigger

### Transcript ingest

### host

One machine on the fleet.

### platform

The operating environment Claude Code runs in on a host: windows, wsl, linux or macos.

### transcript source

One Claude Code configuration directory on one host and platform, covering CLI, Desktop and Cowork
sessions; the ingest reads its `projects/`, `history.jsonl` and `paste-cache/`.

### ingest

The step that reads raw transcripts and turns them into records a skill analyzes.

### sources file

The per-host JSON file, named by a userConfig option, listing transcript sources.

### via

The argument list a run is prefixed with to reach a host; absent means local.

### run module

The lib module that runs each source locally or through via under the limits and writes
diagnostics.

### source resolver

The lib module that reads the sources file or falls back to the local configuration directory.

### diagnostics record

The saved per-run record of timing, volume, memory, versions, limits and retryable gaps.

### history-only prompt

A typed prompt from `history.jsonl` whose session transcript no longer exists.

### adopting skill

A skill moved onto the ingest or the source resolver.

### reader

The process that reads one host's sources.

### GitHub access

### pool

One GitHub rate-limit budget a request draws on: `core`, `graphql`, `search` or `code_search`
([`gh-reads.sh`](../lib/gh-reads.sh)).

Also called: resource

### cool-down

The period after a rate-limit refusal during which agent-side reads to a **pool** are not sent,
ending at the epoch recorded in that pool's cool-down file.

Also called: cooldown

Avoid: hold (a **PR hold** is a different thing), backoff

### page cap

The most pages one guarded paginated read fetches before it fails rather than return part of the
answer (`page_cap` in the `github-access` settings).

### Worktree reap

### review row

A worktree line in a reap run file whose verdict is `review`: the reap could not prove it safe to
remove and keeps it until a rule or a **lane verdict** settles it
(`/source-control:worktree review`).

### review lane

The unattended run after each nightly reap that judges `stranded` and `carried-edited` **review
rows** one worktree at a time with a read-only judge, up to a nightly cap, and never removes
anything (`plugins/source-control/scripts/worktree-review-lane.sh`).

### lane verdict

The **review lane**'s answer for one worktree, `release`, `keep` with a reason, or `publish` (its
unlanded commits pushed to a held draft pull request), stored with the worktree's state key; only a
`release` whose key still matches lets the reap remove the worktree
(`/source-control:worktree review`, "Lane verdicts").

Avoid: review verdict (the reap's own `verdict` field)

### held files

A worktree's untracked or ignored files changed after its creation, outside **regenerable
folders**; any one keeps the worktree in review until the age rule or a **lane verdict** releases
it (`plugins/source-control/scripts/worktree-held-files.sh`).

### regenerable folder

A folder a tool recreates on demand, such as `node_modules` or a cache; its files never count as
**held files**. A repository adds its own names with `worktree_regenerable_folders`.

### recovery ref

`refs/reaped/<utc>/<branch>`, written at the analyzed commit before every reap removal and kept
90 days, so the removed branch's commits stay restorable.

### recovery archive

The `.tar.gz` of a removed worktree's untracked and ignored files with a `MANIFEST.txt`, written
before every reap removal and kept 30 days.

## Rejected terms

Names considered for a concept this project already owns, recorded so they are not reintroduced.
Each maps to the term or doctrine that owns the concept.

| Rejected | Owned by |
|---|---|
| design concept | **shared understanding** above |
| grill-execute-clear | the house workflow taxonomy, which already names the loop |
| push vs point | always-loaded versus on-demand surfaces, the load tiers the `instruction-placement` plugin places content in |
| highway / stale highway | **navigation pointer** above; survives only as a quoted mnemonic |
| cache *(the doc-restating-environment sense)* | `docs-hygiene:audit-derivability`'s derivable-from-environment doctrine; the word is overloaded here (plugin cache, prompt cache) |
| sediment | the `docs-hygiene` audit family's pruning doctrine; collides with the code-sense use in `playbooks:fable-5` |
| sycophancy | nothing. It is a generic LLM-behavior term with no distinct project meaning. Free-prose use is unaffected; it is not project vocabulary |
| slice *(the work-item sense)* | **vertical slice** above; bare "slice" means the topic folder |
| slice *(the benchmark sense)* | **workload** above; bare "slice" means the topic folder |
| task *(for a lane)* | **lane** above; collides with the `Task` Issue Type admission reads ([`admission-rules.json`](../.github/scripts/lib/admission-rules.json)) |
| factory workflow *(for a lane)* | **lane** above; not every workflow is a lane |
| lane *(the slice of a repository a hunt rotates through)* | focus area, the word `code-tidying:tidy` and `bugs:scan` (`--area`) use; bare **lane** means a stage worker |
| lane *(one interface concern an audit pass judges)* | concern, the word `user-interface:audit` uses |
| lane *(one audit a drift sweep runs)* | check, the word the `drift-delta-sweep` routine uses |
| fast *(for the tier that mechanical lane work runs at)* | balanced, a **capability tier** above; `fast` is the level below it, which no lane uses |
| approval *(for admission)* | **admission** above; implies a judge, and admission runs no model |
| commitment point | **admission** above; Kanban's name for the point, which collides with a git commit |
| map / territory | the source author's metaphor, cited where it appears in [`finding-your-unknowns.md`](finding-your-unknowns.md) "The unknowns taxonomy"; never house vocabulary (metaphor-jargon risk) |
| lane *(a skill or plugin registered with the shared view resolver)* | producer, the word the resolver (`--producer`) and its registry use |
| lane *(instruction-placement's promote or demote pass)* | direction, the word `instruction-placement` uses (`--direction`) |
| lane *(the files of one language that code-metrics measures)* | language, the word `code-metrics` uses (the `languages` config key) |
| lane *(one detector `/code-tidying:audit-dead-code` runs)* | analyzer, the word the skill uses (`--analyzer`) |
| lane *(coupling's apply or route path for a finding)* | step, the word `coupling:reduce` uses |
| lane *(the skill that owns a job)* | that skill's name, or skill |
