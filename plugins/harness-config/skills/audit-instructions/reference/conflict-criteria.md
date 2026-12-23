# Cross-Surface Conflict Criteria

## Contents

- [Sources](#sources)
- [Boundary: what C6's population actually is](#boundary-what-c6s-population-actually-is)
- [Prerequisite: co-residency](#prerequisite-co-residency)
- [Prerequisite: effective liveness, which the tree does not determine](#prerequisite-effective-liveness-which-the-tree-does-not-determine)
- [Known limit: the plugin-source tree and the installed cache](#known-limit-the-plugin-source-tree-and-the-installed-cache)
- [Scope filters findings, never reads](#scope-filters-findings-never-reads)

Version: 1.7.0
Last updated: 2026-10-11

**The adjudication procedure for check I15.** [criteria.md](criteria.md)'s I15 entry owns the
definition: what a cross-surface conflict *is*, its comparison set, its import and symlink
resolution, its conditional `AGENTS.md` exclusion, its remediation-by-scope rules, and its five must-not-flag
cases. None of that is restated here. This file owns the part a check entry has no room for: **how a
candidate pair is adjudicated**. That covers whether the two surfaces can even co-load, what the
official docs settle about precedence and what they refuse to, and the further must-not-flag cases
the pre-scan and the lane each drop. This file covers sources, the C6 boundary, co-residency,
effective liveness, the plugin-source/cache limit, and scope filtering; the five gates, precedence
tables, pass execution, must-not-flag set, deterministic pre-scan, worked examples, and output
format live in [conflict-gates-and-pass.md](conflict-gates-and-pass.md).

**Shared-surface ownership is out of scope for I15.** This pass detects conflicting instruction
*pairs*; it does not assign *ownership* when multiple contributors' preferences meet on one
surface. That governance question is recorded as rejected for this repository in
`docs/out-of-scope/shared-surface-instruction-governance.md`
(#3568). `instruction-exception-register` governs deletions only, not ownership.
**Claim:** I15 does not assign shared-surface ownership. **Basis:** this file's pair-detection
charter; the rejected-concept ledger entry for #3568. **Recheck:** when that ledger's recheck
fires.

The three shared axes (evidence tier, authority, severity) are defined once in
[criteria.md](criteria.md) and are not restated here.

## Sources

Every residency and precedence decision in this file and
[conflict-gates-and-pass.md](conflict-gates-and-pass.md) points at the section it rests on, and the
pass reads
that section live when it runs. A claim these pages do not make is recorded as unresolved and given
no winner. The pages, each entered through the section most of this file cites:

- Memory, covering CLAUDE.md, a natively read `AGENTS.md`, `.claude/rules/`, and auto memory:
  [how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load)
- Skills: [frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference)
- Subagents, covering what loads into a subagent at startup:
  [what loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup)
- Output styles, covering how a style reaches the system prompt:
  [how output styles work](https://code.claude.com/docs/en/output-styles#how-output-styles-work)
- Permissions, covering how deny rules and permission modes remove a tool:
  [manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions)
- Hooks, covering handler types, which events inject handler output into context, `additionalContext`,
  and exit-code semantics: [hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields)
- Context window, covering what survives compaction:
  [what survives compaction](https://code.claude.com/docs/en/context-window#what-survives-compaction)

## Boundary: what C6's population actually is

I15 routes a contradiction whose **both** anchors sit in `harness-memory:audit`'s C6 discovery
population to that check, and keeps every other pair here, including memory-layer pairs C6 still
does not enumerate, and every cross-layer pair. The predicate is the population, never the layer
name.

The `harness-memory:audit` skill's check **C6** asks its question across the memory files its own
discovery emits. That discovery is
`skills/audit/scripts/discover-instruction-surfaces.sh`, which emits **project and user** scope:
root-level project `CLAUDE.md` / `CLAUDE.local.md` / `AGENTS.md` and `.claude/AGENTS.md` where no
`CLAUDE.md` displaces them / `.claude/rules/**`, plus
`${CLAUDE_CONFIG_DIR:-~/.claude}/CLAUDE.md` and `…/rules/**`, each tagged so project-scoped criteria
can skip personal files. Step 3 of the audit workflow then compares user-scope surfaces against
project ones as live C6 conflicts.

Route on that population:

| Pair | Owner |
|---|---|
| Both anchors in the **discover-instruction-surfaces** population (any mix of project / user / `both` scope among root-level `CLAUDE.md` / `CLAUDE.local.md` / a natively read `AGENTS.md` or `.claude/AGENTS.md` / rules), **including user↔project** | `harness-memory`'s C6 |
| Anything else: **any nested `CLAUDE.md` / `CLAUDE.local.md` side**, any auto-memory side, settings, hooks, skills, agents, output styles, or any other surface outside that population | I15 |

**Nested memory files stay with I15.** Phase A inventories every nested
`CLAUDE.md` / `CLAUDE.local.md` in the project tree, while discover-instruction-surfaces is depth-1 by
design, so routing a nested pair to C6 hands it to a check that never reads the file.

**Auto-memory stays with I15** on the same evidence. `harness-memory` audits `MEMORY.md` for size and
index integrity via a separate resolver, but that path is not in the discover-instruction-surfaces
population C6 pairs over. Routing a `MEMORY.md`-versus-`CLAUDE.md` contradiction to C6 would leave it
audited by neither skill's conflict check.

**I15 still owns memory-layer precedence adjudication** for every pair it keeps: what the docs
settle, what they leave unresolved, and the co-residency / liveness gates in this file. C6 owns
instruction-*content* consistency inside its discovery population; it does not absorb the
precedence tables in [conflict-gates-and-pass.md](conflict-gates-and-pass.md) or the surfaces
outside that population.

When both anchors are in C6's population, report the pair as an observation and point the operator at
`/harness-memory:audit` rather than grading it here; when that plugin is not enabled, keep it as a
finding so nothing is silently dropped. This mirrors the reciprocal routing `harness-memory` already
performs for content-fit findings.

The rule remains **route on the population a check actually enumerates, never on the name of the
layer**: a boundary drawn from a label rather than from the incumbent's discovery script leaves whole
pair classes audited by neither skill. When that script's population moves, this table moves with it.

**A standing instruction against plausible user requests is not a member.** I15 does not detect
conflict between a standing instruction and a hypothetical or plausible user request. Its population
is the set of surfaces the tree can enumerate, and such requests are not in it. The reason is the
[co-residency prerequisite](#prerequisite-co-residency): both directives must be in the same context
window, and a hypothetical request has no residency, no enumerability and no liveness the tree can
determine. Admitting the axis would either drop that gate and reintroduce the noise it suppresses, or
need a parallel liveness notion for imagined inputs. The population is also unbounded, so the
false-negative rate cannot be measured. A
corpus of realistic prompts to test instruction surfaces against is a different artifact and would be
filed separately, not as an I15 extension.
**Claim:** I15 does not adjudicate standing instructions against plausible user requests.
**Basis:** this file's Prerequisite: co-residency section and the owner decision on #3565.
**Recheck:** when the co-residency prerequisite changes or a bounded, enumerable request corpus is
filed as its own artifact.

## Prerequisite: co-residency

A conflict requires both directives to be in the same context window at the same time. Matching text
shapes without this gate produces noise, because most surface pairs never co-load.

| Surface | When resident | Where to read the residency live |
|---|---|---|
| User `CLAUDE.md` | Every session, unless the file is over the size limit the second pointer names, which skips it | [memory: how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load); [memory: how it works](https://code.claude.com/docs/en/memory#how-it-works) |
| Project `CLAUDE.md` / `CLAUDE.local.md` | Every session in that tree, after user scope, under the same size limit | [memory: how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load) |
| Project `AGENTS.md` / `.claude/AGENTS.md`, where no `CLAUDE.md` name displaces it, **and, under `claude-md-and-agents-md`, even where one does**, in both cases only where the session reads `AGENTS.md` natively at all | Every session in that tree | [memory: AGENTS.md](https://code.claude.com/docs/en/memory#agents-md); [memory: choose which instruction files load](https://code.claude.com/docs/en/memory#choose-which-instruction-files-load) |
| Nested `CLAUDE.md` in a subdirectory | On demand, once Claude works with a file there | [memory: how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load) |
| `.claude/rules/*` without `paths` | Every session | [memory: set up rules](https://code.claude.com/docs/en/memory#set-up-rules) |
| `.claude/rules/*` with `paths` | Only once Claude works with a matching file; read the triggers from the pointer | [memory: path-specific rules](https://code.claude.com/docs/en/memory#path-specific-rules) |
| Skill body | Only once invoked, then for the rest of the session | [skills: skill content lifecycle](https://code.claude.com/docs/en/skills#skill-content-lifecycle) |
| Auto memory `MEMORY.md` | Every **main** session, only its loaded portion, and **not** in a subagent, except a fork | [memory: how it works](https://code.claude.com/docs/en/memory#how-it-works) |
| A subagent's **own** auto memory `MEMORY.md` (its `memory` field) | Every dispatch of **that** subagent, only its loaded portion, never the main session, and never another agent's | [subagents: enable persistent memory](https://code.claude.com/docs/en/sub-agents#enable-persistent-memory) |
| Skill bundled `reference/`, `context/` file | Only when Claude reads it | [skills: add supporting files](https://code.claude.com/docs/en/skills#add-supporting-files) |
| Agent definition (its own subagent) | Always, as that subagent's system prompt, alongside whichever CLAUDE.md files its definition does not opt out of | [subagents: what loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup) |
| Skill named in an agent's `skills:` field | In that subagent, when the preload accepts the name; a name the preload skips or does not reach is not resident | [subagents: preload skills into subagents](https://code.claude.com/docs/en/sub-agents#preload-skills-into-subagents) |
| Prompt-type hook text | **Never**. See "A prompt hook's text is not an instruction" below | [hooks: prompt and agent hook fields](https://code.claude.com/docs/en/hooks#prompt-and-agent-hook-fields) |
| Handler **stdout** on an event the section names as adding stdout to context | From injection onward, as ordinary message history | [hooks: exit code 0](https://code.claude.com/docs/en/hooks#exit-code-0) |
| Handler `hookSpecificOutput.additionalContext` on a **main-session** event | From injection onward, at the position the event dictates | [hooks: add context for Claude](https://code.claude.com/docs/en/hooks#add-context-for-claude) |
| Handler `hookSpecificOutput.additionalContext` on `SubagentStart` / `SubagentStop` | In **that subagent's** context, never the main session's | [hooks: SubagentStart](https://code.claude.com/docs/en/hooks#subagentstart); [hooks: SubagentStop](https://code.claude.com/docs/en/hooks#subagentstop) |
| Handler **stdout** on any other event | **Never** | [hooks: exit code 0](https://code.claude.com/docs/en/hooks#exit-code-0) |
| Output style (the **active** one) | Every session in the main conversation, from the point it became active | [output styles: how output styles work](https://code.claude.com/docs/en/output-styles#how-output-styles-work) |

The pass reads the stdout event set, the size limit, the loaded portion of a `MEMORY.md` and the
preload limit from those sections when it runs. This table copies none of them, because each one has
moved without an edit here.

- **Pointer**: when deciding whether a surface is resident, fetch the section its row names live.

**The `AGENTS.md` row's residency is conditional on availability and the mode, not on displacement
alone.** Availability comes first: a session that reads no `AGENTS.md` at all, for any of the
documented reasons, does not load the file, so the row asserts no residency for it and gate 1 does
not pair it. The mode then decides whether a `CLAUDE.md` beside it displaces it, and some of its
values rule the file out whatever the displacement answer is. Treating displacement as the whole
question would report a conflict against a surface nothing loads. Resolve both, and where a
condition stays unresolved, **do not assert residency for it**: I15 is a finding lane, so an
unestablished residency is a leave-alone rather than a pair to judge, exactly as the record's
finding-lane rule says and as gate 1 already treats every other surface whose residency is not
established. Both are recorded, with the settings scopes and the key the
mode lives under, in [agents-md-liveness.md](../../../reference/agents-md-liveness.md).

**An agent definition co-resides with the CLAUDE.md files its subagent loads, and by default that
is a guaranteed pair.** A non-fork subagent loads the main conversation's CLAUDE.md hierarchy unless
it is a built-in agent that skips it or its own definition opts out of it. So an agent definition
that opts out of nothing, contradicting a `CLAUDE.md`, clears gate 1 outright, without the
conditional treatment a skill body gets. Resolve the opt-out per definition before pairing: read the
definition's frontmatter for the opt-out field the section names, and pair the definition only with
the files that section says still load under it. A pair whose memory-layer half the subagent does not
load fails gate 1.

**Auto memory is the exception inside that hierarchy.** The main conversation's auto memory does not
reach a non-fork subagent, while a subagent that enables its own `memory` field reads its own
directory. So an agent definition against the **main** `MEMORY.md` fails gate 1, because the two
never occupy one context, and pairing them reports a conflict between contexts that do not coexist.
Two pairs remain real and should not be swept away with it: a **fork** does inherit the parent, and a
subagent that enables its own `memory` can contradict the definition it runs under, but that is the
subagent's own memory directory, not the main conversation's.

**A built-in agent the subagents section lists as skipping CLAUDE.md never pairs with it.** A pair
whose only memory-layer half reaches such a delegation fails gate 1, and the remediation is to
restate the rule in the delegation prompt rather than to reconcile the two surfaces.

- **Pointer**: when deciding which CLAUDE.md files and which auto memory reach a subagent, fetch
  [subagents: what loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup)
  and [memory: how it works](https://code.claude.com/docs/en/memory#how-it-works) live.

**Only the active output style is resident, and only in the main conversation.** A style becomes
active through the `outputStyle` setting or a plugin's `force-for-plugin`; every other style on disk
is inventoried but never loaded, so a pair reaching an inactive style fails gate 1 outright. Two
further bounds: a style shapes the main conversation and not a non-fork subagent, so an output style
never pairs with an agent definition except via a fork; and a style switched mid-session is resident
only from the point the change-style section says it takes effect, so pair against the style active
for the turn in question.

- **Pointer**: when deciding where a style applies and when a switch takes effect, fetch
  [output styles: how output styles work](https://code.claude.com/docs/en/output-styles#how-output-styles-work),
  [output styles: change your output style](https://code.claude.com/docs/en/output-styles#change-your-output-style)
  and [subagents: what loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup)
  live.

**A prompt hook's text is not an instruction to the main session.** A `type: "prompt"` handler's
text goes to a separate evaluator model call that returns a decision, and is never injected into the
main conversation
([hooks: prompt and agent hook fields](https://code.claude.com/docs/en/hooks#prompt-and-agent-hook-fields)).
Comparing that raw prompt against a `CLAUDE.md`, a skill, or an output style manufactures conflicts between two models
that satisfy their own instructions independently: an evaluator told to *return JSON only* does not
contradict a main-session rule requiring Markdown output.

So a prompt hook enters the comparison set as the **constraint it imposes**, never as its prose:

- The **act** it gates, taken from the decision the evaluator can return, together with the hook's
  `matcher` and event. A `PreToolUse` hook matching `Bash` constrains Bash calls, and nothing else.
- Not the wording of the prompt, the output format it demands of its evaluator, the persona it sets,
  or any directive whose only audience is that evaluator.

A pair is then real when a resident instruction tells the main session to do something the hook's
gate would block under a matching input, such as "always run `git push --force` after a rebase"
against a `PreToolUse` hook that denies force-pushes. That is a genuine unsatisfiable pair; a formatting
directive addressed to the evaluator is not. An `agent` handler is treated the same way: it too
runs its own evaluation before returning a decision, so it enters as the act it gates.

**But the discriminator is whether the handler's output reaches this session's context, not whether
the handler is `type: "command"`.** The hooks page settles *which channel reaches context* per
**event**, not per handler type: plain stdout reaches context only on the events its exit-code-0
section names, and `hookSpecificOutput.additionalContext` on the events its add-context section
names. Neither list is copied here, because events join them. Nor is the JSON channel type-scoped:
read each handler type's own fields section for how its output is parsed, and treat any type whose
output the page parses like command-hook output as able to inject context.

**Type still decides one thing, and it is not the channel: registrability.** Not every event accepts
every handler type, so resolve the event×type pair against the event's own section before admitting a
surface: a handler of a type the event does not accept is not a surface with unreadable text, it is a
hook that cannot be registered there at all. Likewise, a handler type with no stdout cannot use the
stdout channel, while it may still use the `additionalContext` channel on an event that accepts it.

- **Pointer**: when resolving a hook surface's channel and registrability, fetch
  [hooks: hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields),
  [hooks: exit code 0](https://code.claude.com/docs/en/hooks#exit-code-0),
  [hooks: add context for Claude](https://code.claude.com/docs/en/hooks#add-context-for-claude) and
  the event's own section (for example
  [hooks: SessionStart](https://code.claude.com/docs/en/hooks#sessionstart)) live.

So **a handler whose output is injected as context enters the comparison set as that text**, on the
same terms as any other instruction surface. A `SessionStart` command hook printing a standing
behavioral block ("respond tersely … applies to every response") is live directive text in this
session's context window, and pairing it against an output style's format contract or a `CLAUDE.md`
rule is exactly what gate 1 is for. Excluding it because the handler is `type: "command"` drops one
half of a pair that provably co-resides, and does so silently, since a per-surface lane never sees
the surface at all.

**A subagent-scoped injection is not resident here.** `SubagentStart` and `SubagentStop` add their
`additionalContext` to the subagent's context (the table's pointers above), so it fails gate 1
against any main-session surface exactly as the active output style does. It is a real surface in the subagent's own context, where it
can contradict the agent definition it runs under or a skill named in that agent's `skills:` field.
Pair it there, and never against the main conversation's `MEMORY.md` or active output style.

**What the compaction table decides, and what it does not.** The context-window page's compaction
table says what becomes of hook-added context and of compaction-matched hooks after a compaction. It
bounds *how long* injected text stays resident; it never removes a context-injecting hook from the
comparison set, so read its hook rows for the residency consequences below and nothing else.

- **Pointer**: when deciding what hook-injected text survives a compaction, fetch
  [context window: what survives compaction](https://code.claude.com/docs/en/context-window#what-survives-compaction)
  live.

Three consequences for residency, and each one bounds a pair rather than admitting it wholesale:

- **Injected text is ordinary message history, not a re-injected surface.** It is resident from the
  moment it lands and, unlike root `CLAUDE.md`, nothing re-injects it from disk after compaction.
  A `SessionStart` hook registered for the `compact` matcher fires again after a compaction and
  re-injects; a hook registered only for `startup` does not. Treat a pair whose hook half is
  `startup`-only as conditional after a compaction, and say so rather than asserting permanent
  residency. Read the matcher values from
  [hooks: SessionStart](https://code.claude.com/docs/en/hooks#sessionstart) live.
- **Exit-2 stderr is turn-scoped error feedback, not a standing directive, and only some events
  have an act to block.** Where exit-2 stderr goes varies by event, so read whether Claude, the user
  or nobody sees it from the table below; at most it is a one-turn message, never a standing rule.
  Whether it also carries a *gate* is event-specific too, and the sole authority on both is the hooks
  page's
  [Exit code 2 behavior per event](https://code.claude.com/docs/en/hooks#exit-code-2-behavior-per-event)
  table. Its rows are not reproduced here in either direction: the event set grows, so any list
  copied into this file becomes a closed partition that silently misgrades the next event added.
  Resolve the handler's event, read that event's row, and pair on the row's own `Can block?` cell:
  - **The cell says yes.** The conflict-bearing content is whatever that row states is prevented,
    quoted from the row rather than assumed. What a row prevents is not always a tool call or a
    prompt; the cell, never the gate abstraction, supplies the paired content. `SubagentStop`
    blocks but is subagent-scoped: its act pairs inside the subagent, under the subagent-scoping
    rule above, and never against a main-session surface.
  - **The cell says no.** Nothing is prevented, so there is no act and no gate to pair; treat the
    message as transient feedback and pair it as nothing. Reading such a handler's exit-2 stderr
    as a prohibition on the tool call it followed would manufacture an unsatisfiable conflict
    against any instruction requiring that tool. A per-edit linter on such an event can only
    surface findings as advisory context, which is why the actionlint plugin's lint runs from a
    git `pre-commit` entry that blocks the commit rather than per edit
    ([check-placement](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/README.md#the-rubric)).
    Registered instead on an event whose cell says yes, the same handler enters the comparison
    set as the act that row prevents.
  - **The event has no row, or the table could not be reached.** Record the surface with its event
    as `blockability-unresolved` and report the pair as such, on the same terms the
    `text-unresolved` rule below gives. Never infer blockability from the event's name, its prefix,
    or from what a hook of that shape usually does.
- **A hook's own configuration is still not instruction text.** The command line, its arguments, and
  its `matcher` are the gate, not prose addressed to the model. Extract only what is injected, under
  the same no-secrets handling every settings-sourced surface gets.
- **Text the config does not contain is `text-unresolved`, and a pair touching it is reported rather
  than graded.** A handler that runs a script has its injected text determined at run time, so an
  inventory taken outside that run cannot read it. Phase A records the surface with the handler's
  event and `matcher` and marks it; the lane then treats it exactly as the liveness gate below treats
  a `liveness-unresolved` surface: report the pair as such, and never infer the text from the script
  name, the handler's arguments, or what a hook of that shape usually emits. Inventing the half you
  cannot read is a worse failure than excluding the surface, because it manufactures a
  quotation.

**Guaranteed pairs** are any two of {user `CLAUDE.md`, project `CLAUDE.md`, a natively read project
`AGENTS.md`, unscoped rules, `MEMORY.md`}, and any agent definition against any of them **except `MEMORY.md`**, except via
a built-in agent that skips CLAUDE.md, and except a file the definition's own
opt-out leaves unloaded (see "An agent definition co-resides" above).
**Conditional pairs** involve a skill body, a path-scoped rule, a nested `CLAUDE.md`, or
context-injected hook output. They are real, but they only bite once that surface loads. Hook output is
conditional on its own event and `matcher` firing, which for a `SessionStart` `startup` hook means
every new session but not necessarily after a compaction. Report the distinction; do not drop
conditional pairs, because the worked example in
[conflict-gates-and-pass.md](conflict-gates-and-pass.md#worked-examples) is one.

## Prerequisite: effective liveness, which the tree does not determine

Co-residency asks *when* a surface loads. This gate asks a prior question, **whether it loads at
all in this session**, and the answer is not a function of the file tree. Six session-level inputs
change it. The first five are memory controls, the last a hooks control, because a hook's
instruction text is only as live as the handler that carries it. Each names the section to read for
its current behavior:

- **Launch directory.** Which ancestor `CLAUDE.md` files are candidates at all follows from where the
  session started, not from the repo root
  ([memory: how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load)).
- **`claudeMdExcludes`.** A file the tree contains may be excluded and therefore dead; resolve the
  patterns across every settings layer that sets them, and note which files exclusion cannot reach
  ([memory: exclude specific CLAUDE.md files](https://code.claude.com/docs/en/memory#exclude-specific-claude-md-files)).
- **`--setting-sources`.** Excluding a source can skip the rules files that source would contribute,
  so a `.claude/rules/` file on disk may contribute nothing
  ([memory: set up rules](https://code.claude.com/docs/en/memory#set-up-rules)).
- **`--add-dir` with its CLAUDE.md-loading variable.** An additional directory can contribute memory
  files a walk of the project tree never sees; read which ones from
  [memory: load from additional directories](https://code.claude.com/docs/en/memory#load-from-additional-directories).
  An `AGENTS.md` there is not one: it does not load, per the dated record in
  [agents-md-liveness.md](../../../reference/agents-md-liveness.md).
- **A declined external-import approval.** That state is persistent, machine-local, and invisible
  in the tree
  ([memory: import additional files](https://code.claude.com/docs/en/memory#import-additional-files)).
- **Effective hook enablement, which resolves per scope and not per file.** `disableAllHooks` turns
  hooks off while the configured entry survives, so the tree still shows a hook that cannot fire.
  It respects the managed hierarchy: a lower-scope disable leaves managed hook text **live**, and it
  must not be dropped with the rest. The mirror control, `allowManagedHooksOnly`, blocks non-managed
  hooks, with exemptions the settings reference names. Either one silences instruction text this
  session while leaving it on disk, and neither is readable from the tree
  ([hooks: disable or remove hooks](https://code.claude.com/docs/en/hooks#disable-or-remove-hooks);
  [settings reference: what runs under allowManagedHooksOnly](https://code.claude.com/docs/en/settings-reference#what-runs-under-allowmanagedhooksonly)).

- **Pointer**: when resolving a session's liveness controls, fetch the section each bullet names
  live.

A pass that skips this gate reports conflicts between instructions one side of which is dead, and
misses live counterparts that were never inventoried. Both failures are silent, and both are
reproducible only on the machine that produced them.

**So resolve effective liveness before pairing, and record what you resolved.** Take the session's
launch directory, the merged effective values of `claudeMdExcludes`, `--setting-sources`, and the
additional-directory inputs, and `disableAllHooks` **at each settings scope** together with
`allowManagedHooksOnly`; drop excluded and source-skipped surfaces from the comparison set, drop
every hook surface the resolved enablement silences, prompt-type and context-injecting alike, since
neither reaches this session when the handler never fires, while keeping managed hook text against a
user, project, or local `disableAllHooks`, and add the memory files the additional directories
contribute. Where a value cannot be resolved, as with an inventory taken outside the session it
describes or a declined import that leaves no trace in the tree, mark the affected surfaces
`liveness-unresolved` and report pairs touching them as such rather than grading them. **Name the resolved controls in the pass's tier-transparency line**: a
finding whose liveness depends on a machine-local setting is not reproducible elsewhere, and a reader
comparing two machines' reports needs to know which inputs differed.

## Known limit: the plugin-source tree and the installed cache

**Installed plugins are covered everywhere.** Phase A's read-only tier reads the *installed cache*
of every enabled plugin at its selected install record: skill bodies, agent definitions,
`type: "prompt"` handler text, and the active output style. So an agent definition shipped by an
enabled plugin does have its second side, and an agent-versus-memory pair is available rather than
missing.

**In a marketplace repository, the plugin source is the editable set.** When
`.claude-plugin/marketplace.json` is present at the project root, the repository publishes the
plugins under `plugins/**`, so their surfaces are locally owned: Phase A inventories them as
editable, lanes audit them, and a proposed diff lands on the source file, never on the cache. The
installed cache of those same plugins is read for **residency only**, to decide whether a surface
loads in this session and what text the session actually sees, and is never the target of a
proposal. Without a marketplace manifest the source tree is not special and the cache stays
upstream-owned, as the Scope boundary says.

**The limit is drift between the two.** The session loads the cache, not the source, so a finding on
a source surface describes the next published text, not necessarily what loads now. For every
marketplace plugin the session has installed, the report names the drift: the install record's
commit against `git rev-parse HEAD` when the record carries a commit, otherwise the installed
version against the manifest `version` at HEAD, stating which comparison was made. A plugin with no
drift says so in one line. Report the drift in the pass's tier-transparency line, since a reader who
sees a source finding the live session cannot reproduce needs to know the two trees differ.

## Scope filters findings, never reads

`audit-instructions` takes a scope argument that narrows which surfaces may produce findings. A
pairwise observable is undefined on one side, so if the scope narrowed what is read, under `skills`
the `CLAUDE.md` half of every cross-layer pair would simply be absent, and the pass would report
clean while appearing to have run, which is worse than declining to run.

**So this pass enumerates every surface `all` would collect, read-only, and applies the scope to the
finding instead: report a pair when at least one of its anchors is in scope.** That keeps a scoped
invocation honest without making the conflict check an `all`-only feature.
