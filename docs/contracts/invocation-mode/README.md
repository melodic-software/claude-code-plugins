# Skill invocation-mode rubric

Owner doc for choosing a skill's **invocation mode**: whether the model may invoke it
(`disable-model-invocation: false`, the fleet default) or only a human may
(`disable-model-invocation: true`). Consumed by skill authors at design time
(`playbooks:skill-authoring`), by the fleet gate (`skill-quality:check`), and by audits grading
existing skills. One home per the convention registry
([`docs/plugin-philosophy.md`](../../plugin-philosophy.md) "Convention registry"); this doc decides,
other surfaces point here.

Provenance: AI Hero course steering lane 8
([#2910](https://github.com/melodic-software/claude-code-plugins/issues/2910), 2026-08-17),
an evidence-driven re-derivation, assuming correct neither upstream's user-invoked default
(mattpocock/skills `SKILL-MECHANICS.md`) nor this fleet's de facto model-invoked posture.

## The default, and why

**Model-invoked (`disable-model-invocation: false`) is the default.** Every exception must name
one of the three classes below. The key is written **explicitly** on every skill. The official
default for an absent key is `false` (docs table row,
<https://code.claude.com/docs/en/skills#frontmatter-reference>, verified 2026-08-17, re-verified
2026-08-31), but an explicit key makes the choice auditable and is enforced by a
`skill-quality:check` criterion.

Evidence behind the default (verified 2026-08-17 against current official docs unless noted; the
skills-page claims re-verified 2026-08-31 and 2026-09-28; recheck trigger for every doc-derived bullet: a fetch
of its cited page no longer matching the bullet re-derives it here):

- **A `true` skill is model-invisible everywhere.** `disable-model-invocation: true` removes the
  skill from Claude's context entirely: the description never enters the listing, no other
  skill can reach it mid-session, subagent preload is blocked, and (v2.1.196+) in-product
  scheduled-task and `/loop` prompts cannot name it. A cloud routine's prompt still can: probe
  record, Claude Code 2.1.316, 2026-11-01
  ([#11960](https://github.com/melodic-software/claude-code-plugins/issues/11960)), a user-invoked
  plugin skill and a project skill each loaded from a routine prompt, with arguments and as a bare
  `/skill`. A typed `/name` and a prompt a person or a routine writes remain. Hiding a skill from
  the model is therefore a near-total trade, not a listing-budget optimization. Recheck: a release
  note naming routines, scheduled tasks or `disable-model-invocation`.
- **Surface coverage:** the Claude desktop and web apps leave user-invoked skills out of their skill list
  (upstream issue mattpocock/skills#693), so a user-invoked default would make skills invisible on
  those surfaces.
- **Cloud scope:** remote sessions never load `~/.claude` user scope; project/marketplace skills
  are the only steering that reaches cloud sessions, so marketplace skills carry the full
  discoverability burden there.
- **Multi-repo product:** consumers do not memorize 200+ skill names; model-side discoverability
  is part of what this marketplace sells. This inverts upstream's solo-operator premise.
- **Listing budget is manageable, not a forcing function:** every skill name is always listed;
  only descriptions are dropped, in the order Claude Code's listing scorer ranks them (recovered from the binary; `/harness-ops:audit-skill-visibility` reproduces it), under the listing budget
  (`skillListingBudgetFraction`), with a per-entry cap (`skillListingMaxDescChars`); the current
  figures and their source records are in `/playbooks:skill-authoring` `## Descriptions`.
  The per-skill `skillOverrides: "name-only"` lever reaches project/user skills only, and plugin
  skills are explicitly exempt ("Plugin skills are not affected by `skillOverrides`. Manage
  those through `/plugin` instead"), so for this marketplace's fleet the applicable levers are
  trimming descriptions at the source and plugin enablement via `/plugin`.
  `skill-quality:check listing-budget` is the standing measurement instrument.

**Listing cost was considered as a fourth exception class and rejected (2026-09-28,
[#4659](https://github.com/melodic-software/claude-code-plugins/issues/4659)).** The proposal was
to set `true` on operator-initiated skills, mostly the `audit-*` family, to take their descriptions
out of the listing. The class list stays at three; no skill takes `true` for listing cost. Three
reasons, each measured rather than assumed:

- **The harness already does what the flip would do, and keeps what the flip destroys.** Under
  overflow Claude Code drops descriptions by a usage score that sheds a never-invoked skill first
  (Claude Code's listing scorer, recovered from the binary), while
  the listing "always contains every skill name". A rarely invoked operator audit, the proposed
  population, is therefore already near the front of the line for name-only, and it stays model-invocable and
  chainable. The flip frees at most that skill's name on top, and pays the whole cost the first
  bullet above names.
- **Flipping the whole candidate set leaves the verdict unchanged.** The 21 listing-eligible
  skills in the families #4659 names (every non-setup `instruction-placement` skill counted) total
  19,096 description chars. With all 21 flipped, the fleet's
  149,643 would drop to 130,547, still about 16× over the 8,000-char fallback budget and over 3×
  the 40,000 chars that 1% of a 1M-token window buys. Where the listing already fits (a 1M window
  at this repository's configured `skillListingBudgetFraction`, measured in
  [cloud-sessions](../../cloud-sessions.md)) there is nothing to save. The saving
  that does move the verdict is at the source, owned by #4657's description-trim child.
- **At least five candidates are operative Skill-tool targets, so a flip breaks live chains.**
  Examples: `docs-hygiene:audit-encapsulation` from `extract-ssot`,
  `docs-hygiene:audit-progressive-disclosure` from `instruction-placement:migrate` and
  `docs-hygiene:write-for-agents`, and `harness-ops:audit-native-overlap` from `overengineering:justify`.
  The invocation-reach invariant below makes each of those unreachable under `true`.

`/skill-doctor` ("flags skills in the listing that have never been invoked and says where to turn
them off") does not reopen this. For a plugin skill, turning it off means disabling the plugin
through `/plugin`, not editing its frontmatter. A never-invoked count also measures one operator's
history, so it is not evidence that a skill is operator-only. A skill whose timing or side effects
really are the human's call already fits class (i) on those grounds, and cost plays no part.

Return-contract skills that agent definitions preload through `skills:` (`discovery:report`,
`implementation:report`, `plugin-quality:report`) and plugin workflows stay model-invocable too: a
`true` skill cannot be preloaded ("You can't preload skills that set `disable-model-invocation:
true`", <https://code.claude.com/docs/en/sub-agents#preload-skills-into-subagents>), and a
workflow's `meta` has no field that keeps it out of the listing
(<https://code.claude.com/docs/en/workflows#edit-a-saved-script>; both read 2026-12-04). Their
listing cost is cut at the source instead: `check-listing-budget.sh` counts each workflow's
`description` and `whenToUse` and warns above `description_warn`.

Verification record. Claim: overflow keeps every name and sheds a never-invoked skill's description
first, by the scorer recovered from the binary, whose order differs from the skills page's
sentence on drop order; plugin skills ignore `skillOverrides`; `/skill-doctor` routes plugin skills
away from `skillOverrides`. Basis: for the order, the binary extraction `/harness-ops:audit-skill-visibility` records and
[ADR 0016 (retired)](https://github.com/melodic-software/claude-code-plugins/blob/f8c914f12d1dd10931013bb459130e8d6ab5c9d4/docs/adr/0016-source-skill-recommendation-from-the-catalog-not-the-listing.md)
cites; <https://code.claude.com/docs/en/skills> ("Skill descriptions are cut short", "Override
skill visibility from settings", "Find unused skills"), and for the figures
`bash plugins/skill-quality/scripts/check-listing-budget.sh plugins/*/skills` at `0fc60e845` (211
listing-eligible skills). As of: 2026-11-04 for the page; the scorer as that extraction dates it. Recheck:
the skills page changing its drop order or its plugin-skill lever, a changelog entry naming the
listing scorer, or a fleet audit's re-run moving the flipped-set arithmetic past a documented budget.

## Exception classes (the only reasons to write `true`)

1. **(i) Side-effect / manual-timing workflows.** The skill mutates state whose timing must be a
   deliberate human choice (fleet sync, batched deletion, machine-level session control), or its
   triggering signal is private to the human (e.g. `discipline:wait-what`, where only the human knows
   comprehension broke), or it enters a persistent session-consuming mode the human should choose
   deliberately (e.g. `education:teach`). Why: started by the model, a skill in this class
   begins work the human did not ask for, such as questions about an idea they did not bring up;
   only the human knows when it fits.
2. **(ii) Setup skills.** Per the plugin-philosophy setup contract ("Setup is explicit and
   repeatable"): `setup` skills are named `setup` and carry `disable-model-invocation: true`. The
   class covers `setup` only. The flag is per skill, so `apply` stays manual and a hook's notice names the
   plugin's bundled checker, which is no skill; the claim's verification record is in the
   [setup contract](../../plugin-philosophy.md#setup-is-explicit-and-repeatable).
3. **(iii) Maintainer-only skills.** Operate on this marketplace's working tree (vendored-content
   sync, drift checks); meaningless or harmful for consumers to reach via the model.

A skill claiming `true` under none of these classes is wrongly graded: flip it to `false` (or make
the case for a new class *in this doc* first). The class list, not the skill, is the unit of
extension.

## The invocation-reach invariant

A `disable-model-invocation: true` skill **cannot be invoked by any other skill**, because cross-skill
reach requires model invocation. Confirmed against current official docs 2026-08-17 (see the
tracked strand in [`docs/upstream/mattpocock-skills.md`](../../upstream/mattpocock-skills.md)).
Consequences: any skill another skill chains to must be `false` (this is the rubric's
cross-skill-reach axis), and no skill body may instruct model invocation of a `true` target.
The audit-side trigger that guards this lives in the SSOT strand.

## Cross-skill invocation phrasing

When a skill body chains to another skill, name the mechanism explicitly, as in "invoke
`/plugin:skill` via the Skill tool" or an equivalent that names the Skill tool, never bare
`/name` prose, which reads as a suggestion to a human rather than an instruction the model
reliably executes. **Scope: unconditional.** It binds every operative chain in shipped skill
text, new and existing alike. Lesson record: lane 6 of the AI Hero course vetting
(`docs/upstream/aihero-course.md`). Upstream basis, named
provenance: mattpocock/skills standardized the same rule in `.agents/invocation.md` (upstream
PRs #878 and #880) on his asserted, unmeasured claim that explicit Skill-tool phrasing has a higher
cross-skill hit rate than bare `/name` prose: his changeset says the phrasing "is intended to raise
the hit rate", and `.agents/invocation.md` gives no data.

**What the rule binds: operative chains, not mentions.** An *operative* chain is text that
directs the executing model to hand work to another skill at some point in the flow: an
imperative or a routing construction ("invoke", "run", "hand off to", "delegate to", "chain to",
"route to", "fall back to", "use X instead"). Those carry the explicit phrasing. A *mention* does
not, and rewriting one is as much a defect as leaving an operative chain bare:

- a statement of identity or ownership ("that is `/x:y`", "`/x:y` owns the commit mechanic",
  "`/x:y` is SSOT for CLI invocation");
- a "Related skills" / "see also" list, a capability catalog, or a coverage table that maps a
  situation to the sibling that covers it;
- text that explicitly *recommends to the human* rather than invoking ("suggest", "offer",
  "recommend; let the user pull the trigger", "Handoff (not executed here)");
- sample output, emitted templates, eval fixtures, plugin `README.md`, and `CHANGELOG.md`.

A chain whose target carries `disable-model-invocation: true` is not rewritten either. The
invocation-reach invariant above makes it unreachable from a skill, so its text must keep
directing the human (`/plugin:setup` handoffs are the common case).

**A `/plugin:name` token is not automatically a skill.** The rule governs cross-*skill* chains;
a slash **command** from another plugin is a different surface and is not reached through the
Skill tool, so text directing one stays as written. Two live cases in this fleet, verified
2026-08-21 against the upstream sources: `/codex:review` and `/codex:adversarial-review` are
commands (`openai/codex-plugin-cc`, `plugins/codex/commands/review.md`, itself carrying
`disable-model-invocation: true`; that plugin's three `skills/` entries are all internal
`user-invocable: false` helpers), and `/code-review:code-review` is a command
(`anthropics/claude-plugins-official`, `plugins/code-review/commands/code-review.md`; that
plugin ships no `skills/` directory at all). Both are correct keeps wherever a skill body names
them. By contrast `/caveman:caveman-compress` **is** a skill, which `docs-hygiene:compress` reaches as
`Skill(caveman:caveman-compress, …)`, so it takes the explicit phrasing. Check the target's surface
before rewriting a token that names a plugin this repo does not own.

**Enforcement is author-side, and deliberately so.** No `skill-quality:check` criterion enforces
this phrasing; the decision was taken with the sweep and is recorded here rather than left
implicit. A static scan cannot separate an operative chain from a mention, and the separation is
the whole rule. Measured on the post-sweep fleet (2026-08-21) with these two commands, so any
reader can regenerate both numbers:

```bash
# denominator — body lines carrying a backticked `/plugin:skill` token
grep -rnE --include='*.md' '`/[a-z0-9-]+:[a-z0-9-]+' plugins/*/skills plugins/*/agents | wc -l
# numerator — those same lines that name the Skill tool (the operative set)
grep -rnE --include='*.md' '`/[a-z0-9-]+:[a-z0-9-]+' plugins/*/skills plugins/*/agents \
  | grep -c 'Skill tool'
```

1,635 lines carry the token; 189 of them are operative chains carrying the explicit phrasing. A
criterion keyed on the token alone would therefore have been **88.4% false positives**. (Both
figures move as the fleet grows, so re-run the commands rather than trusting the recorded pair.)
Narrowing to an unambiguous handoff verb on the same line does not rescue it: run against the
post-sweep tree, that pattern returns overwhelmingly non-offenders (wrapped lines whose "via the
Skill tool" sits on the next line, index rows, self-references, ownership and "Handoff (not
executed here)" annotations, deliberate `true`-target handoffs). The
sibling criterion this doc already owns, check 24, sets the precedent for the undecidable half of
a rule, emitting a hand-verify note rather than a warning nothing can clear, but check 24's
note fires on the 57-skill `true` subset, whereas this one would fire on nearly every skill in
the fleet, which is how check output gets ignored. Authoring-time pointers carry the rule instead:
`playbooks:skill-authoring` ("Skill-tool composition") and `docs-hygiene:write-for-agents`, both
of which point here. Revisit if a future check gains paragraph-scoped context or a way to mark a
mention.

## Splitting by invocation

When one skill serves both an autonomous-reach audience and a manual-timing audience, split it so
each half takes its honest mode (upstream's "splitting by invocation", adopted via this rubric).
The write-side authoring skill (`docs-hygiene:write-for-agents`, #2962) points here for its
when-to-split doctrine.

## Router-skill verdict: REJECTED (2026-08-17)

Upstream's router pattern, a model-invoked skill whose job is routing the agent to user-invoked
skills, is rejected for this fleet: under the model-invoked default, the always-in-context
listing already does that job, and this fleet's `true` set is *deliberately* model-invisible, so
a router reaching into it would defeat the exception classes. The human-side cognitive-load
problem is answered by `docs/skill-cheat-sheet.md` and `harness-ops:inventory`.
**Carve-out:** domain-scoped *composition* routers (`discipline:sweep-all`, whose membership is
derived from corrector metadata) are a distinct, admitted pattern; they compose model-invoked skills
rather than recovering discoverability for hidden ones.

## Fleet grade, 2026-08-17 (bounded by question)

Bounding question: *do the 10 non-setup `disable-model-invocation: true` skills fall into an
exception class?* (Fleet measurement, re-counted 2026-08-17 at the chain-close merge: 215
top-level skills = 141 `false` / 17 missing key / 57 `true` = 47 `*:setup` + these 10. The 47
setup skills are class (ii) by contract; the 141
`false` skills conform to the default and are not swept, per
the bounding question.)

| Skill | Class | Verdict |
|---|---|---|
| `harness-ops:lanes` | (i) machine-level session mutation, manual timing | KEEP `true` (re-graded 2026-10-18 under D3 on [#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458): still KEEP, `start` and `restart` pull, update the marketplace, stop sessions and launch `--permission-mode auto` lanes with no stop, `stop`, `run-once` and `consume-restarts run` stop or launch sessions with none either, and `--dry-run` is an opt-in the model can leave off; evidence in [the re-grade below](#re-grade-harness-opslanes-under-the-2026-10-18-decision-9710)) |
| `harness-ops:plugins` | (i) mutating fleet sync | KEEP `true` (re-graded 2026-10-18 under D3 on [#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458): still KEEP, `sync` updates, installs and enables with no stop, and its `--allow-downgrade`, `--install-new` and `--only-install` are model-passable; evidence in [the re-grade below](#re-grade-harness-opsplugins-under-the-2026-10-18-decision-9708)) |
| `discipline:wait-what` | (i) trigger is human-internal | KEEP `true` |
| `disk-hygiene:clean` | (i) destructive-capable, approval-gated removal | **FLIPPED → `false`** by the owner's decision on [#9572](https://github.com/melodic-software/claude-code-plugins/issues/9572) (2026-10-26), after the 2026-10-18 D3 re-grade had kept it `true`; both are recorded in [the re-grade below](#re-grade-disk-hygieneclean-under-the-2026-10-18-decision-9706) |
| `dometrain:update` | (iii) maintainer-only | KEEP `true` (retired 2026-12-02 with the `dometrain` plugin's deletion) |
| `education:teach` | (i) deliberate mode-entry, persistent coaching state | KEEP `true` |
| `firecrawl:update` | (iii) maintainer-only | KEEP `true` |
| `planning:questionnaire` | none: no side effects, not setup, not maintainer-only | **FLIPPED → `false`** ([#2969](https://github.com/melodic-software/claude-code-plugins/issues/2969); the re-check for a latent rationale found none, as recorded below; the skill was retired 2026-11-11 into `planning:interview`'s document surface) |
| `playbooks:update` | (iii) maintainer-only | KEEP `true` |
| `repo-fleet-hygiene:apply` | (i) mutating fleet apply incl. branch deletion | KEEP `true` (re-graded 2026-10-18 under D3 on [#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458): still KEEP, the local deletion gate is satisfied by a model-passable `--yes`; evidence in [the re-grade below](#re-grade-repo-fleet-hygieneapply-under-the-2026-10-18-decision-9707)) |
| `session-flow:recommend-skills` (graded as `show-options`) | none: a human-facing catalog surface with no side effect whose timing must be human-chosen, an *uttered* trigger rather than a human-internal one, not setup, not maintainer-only | **FLIPPED → `false`** ([#3024](https://github.com/melodic-software/claude-code-plugins/issues/3024); graded after the fact, and the re-check against its manual-only rationale did not hold it, as recorded below) |

The 17 missing-key skills were normalized to explicit `false` (all sat in the default class), and
the enforcement criterion shipped alongside them as `skill-quality:check` **check 24**, both under
[#2968](https://github.com/melodic-software/claude-code-plugins/issues/2968), filed rather than
edited in-lane. Fleet after that normalization (2026-08-19): 220 top-level skills = 161 `false` /
0 missing key / 59 `true`.

**The one flip, and the latent rationale it was re-checked against (2026-08-19, #2969).** The grade
found no exception class for `planning:questionnaire`, so the flip was gated on first looking for a
reason the grade could not see. The candidate was a trigger collision with `planning:interview`,
both plausibly firing on "I need to ask…"-shaped requests. There is none: the two are separated by
*who holds the knowledge*, and each description already routes to the other on that axis
(`questionnaire` says to run `/planning:interview` when the user can answer themselves;
`interview`'s phrases, "ask me questions first" and "what do you need to know", are about
interrogating the user, while `questionnaire`'s phrases name the third-party holder who is asked in
the user's place). Two costs of the `true` surfaced instead, both now paid: its trigger phrases were
deliberately left unoptimized because a
hidden skill's description is never matched against user text (planning CHANGELOG 0.30.1), and its
own description advertises a hand-off from an interview branch that the invocation-reach invariant
made unreachable while it stayed hidden. Fleet after the flip: 162 `false` / 58 `true` = 48 `*:setup`
plus 10 non-setup.

**The second flip: `session-flow:recommend-skills` (then `show-options`), graded after the fact (2026-08-21, #3024).** It
landed 2026-08-18, a day after the grade, so the table's population predated it and the question
bound left it unswept rather than silently covered, and check 24 emitted its hand-verify note for
exactly that case. It is now graded, and the verdict is a flip.

*It is not the rejected router.* That verdict names a model-invoked skill routing **the agent** to
user-invoked skills, and rejects it on two grounds: the always-in-context listing already does that
job, and a router reaching into the deliberately-hidden `true` set would defeat the exception
classes. Neither reaches this skill. The first is false here by measurement: ADR 0016 records the
listing omitting every `true` skill and dropping ~82% of descriptions, a never-invoked skill's first
by the usage score its 2026-08-31 revision records, which is
the whole reason this skill resolves from the installed catalog instead. The second turns on
*naming* versus *reaching*: `recommend-skills` renders a menu and explicitly does not execute what the
human picks, and both surfaces the router verdict itself blesses as the answer to the human-side
problem, `docs/skill-cheat-sheet.md` and `harness-ops:inventory` (itself `false`), already name the
`true` set to a human from a model-reachable surface. Naming hidden skills to a human is settled
practice in this fleet; only the agent invoking them is what the exception classes forbid. Nor is it
the composition-router carve-out, which composes model-invoked skills rather than surfacing hidden
ones.

*No exception class fits.* Not (ii) or (iii), since it is consumer-facing and neither setup nor
maintainer-only. Not (i) on any of its three limbs: the Spotlight ledger is incidental bookkeeping,
not state whose timing must be a deliberate human choice; the skill is a one-shot render
("presentation only"), not a persistent mode-entry; and its trigger is the opposite of
`discipline:wait-what`'s human-internal one: "what should I run next", "what are my options",
"what am I forgetting" are *utterances*, fully observable in the transcript, not an unspoken state
only the human can detect.

*The latent rationale it was re-checked against, per the #2969 precedent.* Here one existed and was
dated: [ADR 0016 (retired)](https://github.com/melodic-software/claude-code-plugins/blob/f8c914f12d1dd10931013bb459130e8d6ab5c9d4/docs/adr/0016-source-skill-recommendation-from-the-catalog-not-the-listing.md)
shipped V1 manual-only for three stated reasons. None holds as an exception class. (1) *Costs no
listing-budget description*, where the default section above rejects exactly this move: hiding a skill
from the model is a near-total trade, not a listing-budget optimization. (2) *Avoids a verbatim trigger
collision with `session-flow:workflow`*, the same shape as #2969's candidate, and it dissolves the
same way: the ADR itself resolved that collision reciprocally, amending `workflow`'s
"never present both" mandate to govern **stage** routing and cede option surfacing, and each
description now routes to the other on that axis. Hiding adds nothing, since another
mechanism already fixed the collision. (3) *Graduation is evidence-gated*, the real
objection, but its own criterion measures the bucket cut rather than the mode (the ADR says to
revisit the buckets first and the posture second), and the evidence cannot accrue while the
recursion the ADR names goes unsolved: the operator must remember to invoke the skill about
forgetting skills.

*The two costs of the `true`, both now paid*, are the same pair #2969 surfaced. Its trigger phrases
were dead, because a hidden skill's description is never matched against user text: a human who
says "what are my options" out loud got nothing. And the invocation-reach invariant made
`workflow`'s shipped boundary paragraph a pointer to a target the model could not
reach. The cost the flip incurs is one description entering the listing budget, which the default
section holds is manageable and not a forcing function.

*What the flip does not buy, stated rather than left implicit.* It does not guarantee trigger
matching. The fleet's aggregate listing estimates at **130,470 description chars against an
8,000-char budget (~16.3× over)**. Reproduce with
`bash plugins/skill-quality/scripts/check-listing-budget.sh plugins/*/skills` (2026-08-31; recheck
trigger: each fleet audit re-runs the instrument and refreshes this reading). Read
that as an order-of-magnitude bound, not a reading: the instrument says so itself, since the budget
scales with the live model's context window via `skillListingBudgetFraction` and 8,000 is the
documented `SLASH_COMMAND_TOOL_CHAR_BUDGET` fallback a consumer's `settings.json` can move. `/doctor`
in a live session is the authoritative resolved cost. At any plausible resolved budget the aggregate
still overflows by an order of magnitude, which is all this paragraph needs. Under overflow Claude
Code drops descriptions to **name-only** in a
drop order a never-invoked skill sits at the front of. The floor this flip establishes is therefore
name-only visibility, not description matching. That floor is still strictly above where `true`
sat: `disable-model-invocation: true` removes the skill from context *entirely*, name included,
and blocks cross-skill reach and subagent preload, whereas a name-only entry is listed,
model-invocable, and chainable. Whether any given description survives the aggregate is a
fleet-wide budget question, owned by `harness-ops:audit-skill-visibility` and measured by the
instrument above; it is not a reason to hide a skill, which the default section forecloses in
terms ("hiding a skill from the model is therefore a near-total trade, not a listing-budget optimization").

The revised posture stands; the skill's core decision, to resolve candidates
from the catalog rather than the listing, is untouched and is what makes this skill worth reaching.

Fleet after this flip (2026-08-21): 222 top-level skills = 165 `false` / 0 missing key / 57 `true`
= 48 `*:setup` plus 9 non-setup, each of the 9 graded in the table above; the table's two flips are
the only entries that are not KEEP. (Since 2026-10-26 a third: `disk-hygiene:clean`, flipped by
owner decision on #9572.)

## Fleet grade, 2026-10-18 (the six ungraded human-only skills, #7974)

Bounding question: *do the six non-setup `disable-model-invocation: true` skills added after the
2026-08-17 grade fall into an exception class?* The population is exactly the six skills below;
the `setup` skills (class (ii) by contract) and the nine skills the 2026-08-17 table graded KEEP are
not re-swept, since the bounding question names the population.
Grading follows the owner's 2026-10-05 direction on
[#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458): model-invocable by
default, so a skill whose mutating step already asks for approval is graded FLIP, since the
approval is the gate and hiding the skill adds nothing. A write that is additive (never
overwrites), uncommitted and undone by deleting the new files is not a side effect "whose timing
must be a deliberate human choice" either. The owner's 2026-10-22 decision on #6458 overrides that
rule for `repo-fleet-hygiene:sync` and `session-flow:tidy-work`: both stay human-started, because
when no person is present their approval is only skill text. This item records grades only; it changes no
`SKILL.md`, and the flips are the sibling item's.

| Skill | Class | Evidence from the skill's own body | Verdict |
|---|---|---|---|
| `discipline:be-ambitious` | (i) trigger is human-internal | "Typed by the user who suspects they asked for less than they want; only the user knows that." (description); "only the user knows they want more than they asked, so the model never fires it" (body). The trigger is a private suspicion, the same shape as `discipline:wait-what`. It has no side effect of its own: it "Write[s] no file, run[s] no command and invoke[s] no skill until I answer." | KEEP `true` |
| `docs-naming:generate-file-name-gate` | none | Its only mutation is emitting new files: "Refuses to overwrite without --force" (description) and "A refused run writes nothing at all." It does not wire what it emits ("Wire the gate into CI, a registry, or a decision record. It names each one and stops.") and does "Commit, stage, or push" nothing. Additive, uncommitted, inert until the operator wires it, so its timing is not a human-only call; not setup, not maintainer-only, and its triggers ("generate the file-name gate", "add a CI check for doc filenames") are utterances. | **FLIP → `false`** |
| `playbooks:repo-sweep` | none | Each mutating step already asks for approval: `plan` "open[s] the selection page" before it creates the branch and draft PR; `next` runs "audit, review findings with the user, fix, one commit, tick"; `review` will "audit and file each problem after approval". The sweep opens a draft PR, never merges, and its triggers ("sweep this repo", "next sweep step") are utterances. Not setup, not maintainer-only. | **FLIP → `false`** (approval-gated mutation) |
| `repo-fleet-hygiene:sync` | (i) manual-timing fleet sync, by owner decision, 2026-10-22 on [#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458#issuecomment-6350850881): stays human-started | The mutation is approval-gated twice over: "Bare invocation prints a dry-run plan. Mutation requires --apply and one confirmation." (description); "`--yes` skips the script's prompt, not the user. Pass it only after you have shown the user the dry-run plan ... and the user has explicitly said to go ahead." Dirty work is parked, not deleted, and "The script does not reset a branch." Not setup, not maintainer-only. The 2026-08-17 KEEP of `repo-fleet-hygiene:apply` is an owner-decision sibling and is not revisited here. When no person is present, both approvals are only instructions in the skill text. | KEEP `true` |
| `session-flow:tidy-work` | (i) manual-timing removal and moves, by owner decision, 2026-10-22 on [#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458#issuecomment-6350850881): stays human-started | Removal and moves are approval-gated: "Does not delete or move anything without `--apply` and a confirmation naming the paths."; "Ask one confirmation covering exactly the listed paths. A refusal, or silence, ends the run with nothing changed."; the `--apply` call "is not pre-approved, so it goes through the normal permission flow." The "Nothing runs unless the user invokes this skill" line says it is opt-in, which is not a class. Not setup, not maintainer-only. When no person is present, the confirmation is only an instruction in the skill text. | KEEP `true` |
| `testing:map-features` | none | "This skill writes files into the repository and commits nothing. It writes a new map; it never overwrites one." Where a `SKILL.md` already exists it "stop[s] and write[s] nothing." Additive and uncommitted, and it proves the map by invoking `/testing:run-e2e`, which is `false`, so the invariant does not block that call; a flipped `map-features` could itself be chained to, though `refresh-feature-map` and `run-e2e` only name it for the human to type. Its description's "User-invoked only." states the current flag, not a class. Not setup, not maintainer-only, and its triggers ("map the features of this app", "write a feature map") are utterances. | **FLIP → `false`**; retired, replaced by `/app-control:map` |

Result: three KEEP, all class (i) (`discipline:be-ambitious`; `repo-fleet-hygiene:sync` and
`session-flow:tidy-work`, by the owner's 2026-10-22 decision on #6458) and three FLIPs. Fleet-wide,
the non-setup `true` population after the 2026-08-21 grade (9) plus these six is 15 skills, of which
this section grades the six that had no recorded class. The three flips are applied: none of the
three carries `disable-model-invocation: true`.

## Re-grade: `disk-hygiene:clean` under the 2026-10-18 decision (#9706)

Rule, from the owner's 2026-10-18 decision on
[#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458) (D3, option b): a
destructive-capable skill becomes model-invocable only if every destructive step provably stops for a
person even when it runs unattended. A stop that is a model-passable flag or a prose instruction does
not hold. Read: `plugins/disk-hygiene/skills/clean/SKILL.md`, `reference/safety-model.md`,
`reference/unsupported-platform-handoff.md`, and the guard's dispatch in
`scripts/destructive_guard.py` (`_decide`, `_MUTATING_ENGINE_SUBCOMMANDS`).

| Destructive step | The line that stops it | Holds unattended? |
|---|---|---|
| `hygiene.py apply --execute` (Linux engine lane, SKILL.md §6) | Guard: `command_kind in _MUTATING_ENGINE_SUBCOMMANDS and enabled` returns hook `ask`. Safety model: "in each mode its `ask` reaches a person or is denied", probed headless default (denied), `--bg` (parked at the prompt), headless `bypassPermissions` and auto (call listed in `permission_denials`, target intact), interactive bypass (prompt shown) | Yes. Not the `--execute`, `--confirm-tier` or `--approval-token` arguments: the model can read the preview's token and pass all three, and SKILL.md's "A tick is a policy-file default, not a user message" and "Take the user's own answer" are prose |
| `hygiene.py handoff-apply` (Linux standalone-checkout deletion, SKILL.md §Arguments) | Same guard branch (`_MUTATING_ENGINE_SUBCOMMANDS`, `_HANDOFF_APPLY_ASK_REASON`) | By the same code path, but the probe above names only `apply`; `handoff-apply` is unprobed, so it is not proven |
| Manual deletion on Windows/macOS (SKILL.md §6, `unsupported-platform-handoff.md`) | "The PowerShell guard lane turns deletion spellings into a hook-issued `ask`"; but "The lane is a raised bar, not fail-closed; its flagged set is enumerated, so an unflagged mutation spelling passes it" (SKILL.md Gotchas), and the probe record says "Not probed: the Windows PowerShell tool", with upstream [anthropics/claude-code#79356](https://github.com/anthropics/claude-code/issues/79356) (hook `ask` not enforced on the PowerShell tool in default mode) | **No.** An unflagged spelling runs with no prompt; the approval gate is prose only |
| Opt-in elevated script, `Start-Process -Verb RunAs -Wait` (SKILL.md "Arguments and boundaries") | "show its full contents, launch it with `Start-Process -Verb RunAs -Wait`"; the safety model says the engine's authority holds "except inside the opt-in elevated script, which no guard sees" | **No.** No hook sees it; the stop is the UAC prompt and prose |
| Confirmation gate (large-scan, root-children, removal approval) | "Take the user's own answer, given in this interactive session. Never supply, infer, or fabricate it"; "Automated, scheduled, remote, unattended, or no-human-in-loop sessions always audit and stop." | No. Instructions to the model, not a mechanism; only the `apply` hook `ask` above backs them |

Verdict: **KEEP `true`.** The Linux `apply` lane holds, but the skill is graded as a whole and two
destructive steps (the Windows/macOS manual deletion lane and the opt-in elevated script) have no
deterministic stop that survives an unattended run. `handoff-apply` is unproven for want of a probe.
What would flip it under that rule: a probed fail-closed stop on the PowerShell deletion lane (or
removing that lane and the elevated script), plus a `handoff-apply` probe row.

**Flipped by owner decision, 2026-10-26 ([#9572](https://github.com/melodic-software/claude-code-plugins/issues/9572)).**
The owner set the order on 2026-10-25: decide #9853, close #5609, then drop
`disable-model-invocation`. #9853's resume notice landed and #5609 closed, so `SKILL.md` now sets
`false`. The flip is the owner's call, not a pass of the D3 test above. The manual deletion lane and
the elevated script still have no deterministic stop, and the confirmation gate is unchanged.
The #9853 notice covers both load paths: a typed `/disk-hygiene:clean` writes the resume marker
through the `UserPromptExpansion` row, and a `clean` loaded through the Skill tool writes it through
the `PreToolUse` `Skill` row in `plugins/disk-hygiene/hooks/hooks.json`. A model-invoked run still
gets no `disk-hygiene guard values` note, which only the typed expansion carries.

## Re-grade: `repo-fleet-hygiene:apply` under the 2026-10-18 decision (#9707)

Rule, from the owner's 2026-10-18 decision on
[#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458) (D3, option b): a
destructive-capable skill becomes model-invocable only if every destructive step provably stops for a
person even when it runs unattended. A stop that is a model-passable flag or a prose instruction does
not hold. Read: `plugins/repo-fleet-hygiene/skills/apply/SKILL.md` and
`skills/apply/scripts/apply-plan.sh`. The plugin ships no `hooks/` directory and no guard, so no
hook `ask` backs any step.

| Destructive step | The line that stops it | Holds unattended? |
|---|---|---|
| Local `branch -D` (`delete-merged-local-branches`) | Script: `elif [[ "$YES" -eq 0 ]]; then if ! is_tty_stdin; then ... mutate nothing` and `else printf 'Confirmation: --yes supplied; proceeding ...'`. SKILL.md table: "Non-interactive \| `--apply --yes` \| Apply" | **No.** The model passes `--apply --yes` and the script proceeds with no person. SKILL.md's own Workflow says "`--apply --yes` (headless)" |
| Local `git worktree remove` + branch delete (`cleanup-worktrees`) | Same batch gate | **No.** Same `--yes` bypass |
| Local `git worktree prune` | Same batch gate; the script notes "prune is metadata-only" | **No.** Same `--yes` bypass (low impact, but the gate is the same flag) |
| Remote `git push --delete` (`--remote-branches`) | Script: `if [[ "$remote_mutable" -gt 0 ]] && ! is_tty_stdin; then ... mutate nothing ... exit 3`, and a per-branch `IFS= read -r confirm` where "`--yes` is not consulted; anything but an explicit yes skips the branch" | Yes, in practice: it needs a terminal on stdin and a typed `y`, and a headless Bash call has no terminal. Not proven by a probe in this repo, so it is a script property, not a recorded harness result |
| Confirmation gate prose ("Never treat plan tips as authorization", "`--yes` never answers this flag's prompts") | SKILL.md Non-negotiable boundary and Arguments (`--remote-branches`) | No for the local rows: instructions to the model, with no mechanism behind them. It holds only for the remote prompt, as above |

Verdict: **KEEP `true`.** The skill is graded as a whole, and its three local destructive steps stop
only on the absence of `--yes`, a flag the model can pass. The remote lane would hold, but that does
not carry the local ones. `disable-model-invocation: true` stays in `SKILL.md`, so
`git show HEAD:plugins/repo-fleet-hygiene/skills/apply/SKILL.md | grep -c '^disable-model-invocation: true'`
prints 1. What would flip it: a hook `ask` on `apply-plan.sh --apply` that reaches a person in every
mode (probed, as `disk-hygiene` did for its `apply` lane), or removing `--yes` for the local rows so
the batch prompt needs a terminal. No `SKILL.md` or changelog change follows from a KEEP.

## Re-grade: `harness-ops:plugins` under the 2026-10-18 decision (#9708)

Rule, from the owner's 2026-10-18 decision on
[#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458) (D3, option b): a
destructive-capable skill becomes model-invocable only if every destructive step provably stops for a
person even when it runs unattended. A stop that is a model-passable flag or a prose instruction does
not hold. Read: `plugins/harness-ops/skills/plugins/SKILL.md`, `context/sync.md`,
`context/sync-install-enable.md`, `context/converge.md`, and the mutating calls in
`scripts/sync-run.sh` (`run_cli`, `install_one`, `enable_one`). The plugin's `hooks/hooks.json`
registers no `PreToolUse` hook, so no hook `ask` backs any step.

| Mutating step | The line that stops it | Holds unattended? |
|---|---|---|
| `claude plugin marketplace update` (`sync` Step 1) | None. On a first pass (not an `--only-install` re-entry) `sync-run.sh` calls `run_cli "claude plugin marketplace update $mp"` whenever the mode is not `audit` | **No.** No stop at all |
| `git -C <path> pull --ff-only` on a `directory` source (`sync` Step 1, `--pull-source`) | SKILL.md: ask once per marketplace whose `source_pull` is `offered`, never in an autonomous or ambiguous session; `sync-run.sh` refuses when `CLAUDE_CODE_REMOTE` is set, the policy is `never`, or the checkout is not clean, tracking, not ahead and behind | **No.** `--pull-source` is a model-passable argument and the ask is an instruction to the model; the script's guard keeps the pull to a fast-forward that discards no local work, and its `CLAUDE_CODE_REMOTE` refusal covers only remote sessions |
| `claude plugin update <id> -s <scope>` (Steps 2 and 3) | None. sync.md Step 2: "run `claude plugin update <id> -s <that record's scope>` for **every one of them the downgrade guard does not withhold**"; Step 3: "Update the catalog plugins installed at `user` scope with `claude plugin update <id> -s user`." | **No.** No stop at all |
| Downgrade rollback (Step 3 with `--allow-downgrade`) | sync.md: "**The opt-in is explicit: the `--allow-downgrade` argument to `sync`.**" | **No.** A flag the model can pass |
| `claude plugin install <id> -s user` under `install_new: all` (Step 4) | sync-install-enable.md: "**`all`**: `claude plugin install <id> -s user` for every entry, no prompt"; SKILL.md's "do not proceed unattended" against an `all` target is prose | **No.** No stop, and the one guard is an instruction to the model |
| `claude plugin install` (and `enable -s user` for a pick installed disabled) under `ask` (Step 4 re-entry) | `sync-run.sh` stops before install and reports `stopped_before_install`; the model then runs `AskUserQuestion` and re-enters with `--only-install "<ids>"` | **No.** The script installs whatever ids `--only-install` names (`for id in $wanted; do ... install_one "$id"`) and checks no answer, so the model can pass them without asking. The model also types the policy word itself (SKILL.md: "`<policy>` is the word from the **Configured value** line"), and the script trusts `--install-new all` and never stops, so the `ask` stop is skippable on the first pass too |
| Pending-enable recovery (`recover_pending`, before the Step 4 gate) | None. It runs `enable_one "$id" user` for each id a cut-off earlier run journaled, even on a pass that stops before install | **No.** No stop at all |
| `claude plugin enable <id> -s user\|local` (Step 5) and the user-scope key reorder | sync-install-enable.md: "**`user` and `local`: enable automatically.**" | **No.** No stop at all (by design: neither file is team-shared) |
| `converge` uninstall/update, which can rewrite a committed `.claude/settings.json` | converge.md: "**abort immediately** when the session is autonomous, meaning `CLAUDE_CODE_REMOTE` set, or the invocation arrived via `/loop` or `/schedule`", then an `AskUserQuestion` per row; `converge-plan.sh` is read-only and runs no `claude plugin` command | **No.** The abort and the per-row confirm are instructions to the model; the confirmed commands run as plain Bash calls with no hook behind them |

Verdict: **KEEP `true`.** The skill is graded as a whole, and no mutating step has a deterministic
stop: `sync` mutates the fleet with no prompt by design ("`sync` is the on-demand and headless
maintenance action with no such abort", sync-install-enable.md), its opt-ins (`--allow-downgrade`,
`--install-new`, `--only-install`) are model-passable arguments, and `converge`'s gates are prose. `disable-model-invocation: true` stays in `SKILL.md`, so
`git show HEAD:plugins/harness-ops/skills/plugins/SKILL.md | grep -c '^disable-model-invocation: true'`
prints 1. What would flip it: a hook `ask` on the `claude plugin` mutating verbs this skill issues
that reaches a person in every mode (probed, as `disk-hygiene` did for its `apply` lane), or a split
that leaves the model-invocable half read-only (`audit`). No `SKILL.md` or changelog change follows
from a KEEP.

## Re-grade: `harness-ops:lanes` under the 2026-10-18 decision (#9710)

Rule, from the owner's 2026-10-18 decision on
[#6458](https://github.com/melodic-software/claude-code-plugins/issues/6458) (D3, option b): a
destructive-capable skill becomes model-invocable only if every destructive step provably stops for a
person even when it runs unattended. A stop that is a model-passable flag or a prose instruction does
not hold. Read: `plugins/harness-ops/skills/lanes/SKILL.md`, `context/config.md`,
`context/refresh.md`, `context/restart-consumer.md`, and the mutating calls in
`scripts/lane-launcher.sh` (`refresh_repo_and_plugins`, `launch_lane`, `stop_lane_if_running`,
`launch_cloud_lane`, `ensure_lane_worktree`, `_run_once_one`) and `scripts/restart-consumer.sh`.
Neither script reads a confirmation from stdin, and the plugin's `hooks/hooks.json` registers no
`PreToolUse` hook, so no hook `ask` backs any step.

| Mutating step | The line that stops it | Holds unattended? |
|---|---|---|
| `git pull --ff-only` and `claude plugin marketplace update` (`start`, `restart`) | None. `refresh_repo_and_plugins` runs `run git -C "$REPO" pull --ff-only` and `run claude plugin marketplace update` unless `--no-pull`/`--no-update` is passed | **No.** No stop at all |
| Launch a lane: `claude --bg -n <name> --permission-mode auto [--permission-prompts none]` (`start`, `restart`) | None. `launch_lane` runs the command with the prompt file's contents; SKILL.md: "`--permission-mode auto` is what makes an unattended lane run past its first permission prompt" | **No.** No stop, and the session it starts is itself built to run with no person |
| `claude stop <sessionId>` (`stop`, and the stop half of `restart`) | `stop_lane_if_running` acts only on a name in the resolved config ("never touches a session whose name is not a configured lane"); `restart` "always stops-and-relaunches (discarding the running lane's in-flight conversation)" | **No.** The name check limits what is stopped, not whether a person agrees; and config.md says "The lanes file is lane-writable" |
| `claude --cloud` launch and linked-worktree `git worktree add` / `checkout --detach` (`cloud-session`, `local-background` targets) | Only an untrusted stage is refused outright (`launch_cloud_lane`). A missing GitHub App, a dirty worktree, unreadable telemetry or a lane-stop gate request goes through `refuse_cloud`, which launches the lane as `local-worktree` instead; `local-background` uses a dirty worktree "as it stands" (`ensure_lane_worktree`) | **No.** Those checks reroute the launch more often than they stop it, and none asks a person |
| `run-once <lane>`: one `claude -p --permission-mode auto` pass | A per-lane `mkdir` lock that keeps two passes apart (config.md "Scheduled runs") | **No.** The lock serializes runs; it is not a stop |
| `consume-restarts run`: relaunch through `lane-launcher.sh restart` | SKILL.md: "meant to run unattended on an **OS-owned schedule**"; the circuit breaker (by default 3 attempts per lane per 24 h; `--max-restarts` and `--window-hours` are passable, and "0 disables the breaker") and the liveness recheck | **No.** Unattended by design; the breaker bounds retries and asks no one |
| `consume-restarts run`: create or edit its own telemetry comment on GitHub (`upsert_own_telemetry` through `telemetry-upsert.sh`) | None; only `--dry-run`, `--no-telemetry` or no resolvable issue skips it | **No.** An external write with no stop |
| `git fetch origin +refs/heads/<branch>:refs/remotes/origin/<branch>` to read the execution target (`start`, `restart`, `run-once`), and the `git fetch origin -q` in the refresh.md staleness probe | None. refresh.md calls its own fetch "neither bounded nor pure-read" | **No.** It updates remote-tracking refs only, so the impact is low, but nothing stops it |
| `print-schedule --write-script` (writes the per-lane script and config snapshot) | None beyond the flag; config.md: "Registering an entry is the operator's step." | **No.** A flag the model can pass. The write replaces any earlier script and snapshot (`mv -f`), and the snapshot is what keeps a lane's edits to the lane-writable `lanes.json` from reaching a registered schedule, so a model-passed `--write-script` re-approves whatever config the checkout holds |
| Preview advice ("Preview any mutating run first with `--dry-run`") | SKILL.md "Run it" | No. A prose instruction; `--dry-run` is an opt-in the model can leave off |

Verdict: **KEEP `true`.** The skill is graded as a whole, and no mutating step has a deterministic
stop: `start` and `restart` pull, refresh the marketplace, stop sessions and launch
`--permission-mode auto` lanes with no prompt, and `consume-restarts run` and `run-once` exist to run
with no person present. The config-name scope guard and the run locks limit what runs; they do not
ask anyone. `disable-model-invocation: true` stays in `SKILL.md`, so
`git show HEAD:plugins/harness-ops/skills/lanes/SKILL.md | grep -c '^disable-model-invocation: true'`
prints 1. What would flip it: a hook `ask` on `lane-launcher.sh` and `restart-consumer.sh` mutating
actions that reaches a person in every mode (probed, as `disk-hygiene` did for its `apply` lane), or a
split that leaves the model-invocable half read-only (`status`, `print-schedule` without
`--write-script`, `consume-restarts check`). No `SKILL.md` or changelog change follows from a KEEP.

## Cross-references

- plugin-philosophy: setup contract (class ii source), Instruction economy (listing-cost
  doctrine), Convention registry (this doc's row).
- [invocation-context](../invocation-context/README.md): whether the body runs inline or as
  `context: fork`; orthogonal to this rubric's invoke-or-not axis.
- `skill-quality:check`: `listing-budget` (measurement) and check 24, the explicit-key criterion
  (enforcement: FAIL for a marketplace plugin skill, WARN elsewhere; class attribution is
  hand-verified against this doc, since only a `setup` skill's `true` is decidable by a static scan).
- `playbooks:skill-authoring`: authoring-time pointers here ("Choosing the mode at authoring time"
  for the mode, "Phrasing a chain to another skill" for the cross-skill phrasing rule this doc
  leaves author-enforced).
- Steering-lane provenance and lesson decision rows:
  `docs/upstream/aihero-course.md` (lane 8 section; the interim steering record dissolved into
  it at harvest).
