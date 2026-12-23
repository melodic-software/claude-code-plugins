# Skill criteria

The house standard for writing a skill or a plugin agent in this marketplace. Cite it as
`/playbooks:skill-authoring` plus a heading below; the headings are stable.

Precedence: official Anthropic guidance wins. Where it is silent, follow the concise style of
Pocock's skills. Upstream-owned specifics (caps, defaults, listing behavior) are never restated
here: read them live from the pointers [Sources](#sources) holds. Where a cap is enforced, `/skill-quality:check` enforces it and its script holds
the constant. Figures this page does state are our own measurements, dated. A house
setting is named as one: a `/skill-quality:check` setting, or a choice of this page's protocol.

The deletion test governs every line, in the description, the body, a reference file or an agent:
could the model already know this, or do the job without it? If so, cut it. Cruft is not length:
the test asks whether the model needs a line, not how long it is, so never justify a deletion by
character count alone, and never keep a line because it is short. Explaining what the agent already knows doesn't just waste space, it
dilutes the lines that actually matter, because the agent's attention is spread across everything
you wrote. The agent already knows how to write decent UI code; it doesn't know the nuances,
like increasing the duration of an animation if the object is larger. Domain expertise is what
belongs in a skill: not how to add padding to a button, but adding a subtle scale down when a
button is pressed.

The deletion test proposes; the evals decide. Whether a model needs a line cannot be read off the
text: a rule's stated reason can carry behavior, and a plausible explanation for a regression can
be wrong. Unsure whether a line matters? Run the skill with the line and without it, and compare
the two versions with `/evals:plugin-eval`. A cut to an existing skill ships only when its evals show no loss,
except the pointer swap that **Cutting text** exempts ([Measurement](#measurement)).

## Frontmatter

- Write `disable-model-invocation` explicitly on every skill (`/skill-quality:check` enforces the
  key) and decide it against the
  [invocation-mode rubric](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/invocation-mode/README.md).
  Read the keys' current defaults from the Claude Code skills docs in [Sources](#sources).
- **Invocation convention.** Before setting `disable-model-invocation: true`, list every starter
  that is not a person typing `/name`: another skill, a subagent preload, `/loop`, a routine, a
  Desktop task, a workflow prompt, an event trigger. An automation starter, present or planned, is
  a reason against `true`. The rubric's
  [exception classes](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/invocation-mode/README.md#exception-classes-the-only-reasons-to-write-true)
  decide: write `true` only under one of them, and a `setup` skill stays `true` under class (ii)
  whatever starts it. Listing starvation alone is not a class. Why: the rule keys
  on the starter, not on reach. Which starters can reach a user-invoked skill is the rubric's
  [first default bullet](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/invocation-mode/README.md#the-default-and-why),
  which carries the probe record and its recheck trigger.
- Shape arguments and `argument-hint` per the
  [skill argument shape convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/skill-argument-shape/README.md)
  and the [argument-hint house style](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/argument-hint/README.md);
  a skill with no arguments omits the key.
- Set `model` only for work that needs it for the rest of the invoking turn; the hub's Skill
  `model` section carries the record.
- Default to inline execution. Set `context: fork` only when the
  [invocation-context rubric](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/invocation-context/README.md)
  says it pays, and give a forked skill `background: false` unless a skill-specific confirmation
  chooses async.
- Grant an exact command through `allowed-tools` with a rule in the form of the tool that runs it,
  never a broad interpreter wildcard.
- Give every injected line a narrow `allowed-tools` grant covering each subcommand on it, fallback
  and output cap included, in the rule form of the tool that runs it. Move a line no narrow rule
  covers to a body instruction.
  [Grant every injected command](precompute-context.md#grant-every-injected-command) has the rest.
- `metadata` holds only the keys [Metadata](#metadata) allows.

## Descriptions

- **Model-invoked:** one sentence saying what the skill is, then "Use when" with one trigger per
  branch of what the skill does, then at most three hook terms:
  `Noun phrase. Use when <branch>, <branch>.` (Pocock's shape, as of 2026-10-06; recheck when his repository's descriptions change shape).
  Enumerating
  every phrasing a user might type is the trigger-case defect the prompt audit flags. Use the
  nouns a user would type, and lead with the main use case. Why:
  [Skill descriptions are cut short](https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short).
- **Hook terms.** Models latch onto particular words, and which ones is found by trial, not
  guessed. Keep at most three, each a quoted user idiom that shares no word with the rest of the
  description (a jargon or slang name for the job) and that probes show moves triggering
  ([Measurement](#measurement)); cut a paraphrase of words already present, and cut a term no
  probe has tested. Our untested hypothesis is that weaker models lean on these terms more, so
  measure on each model the skill targets.
- **Trigger text goes in `description`**, never in a `when_to_use` key, so it reaches the model
  in every host the plugin loads in. Why: the frontmatter-fields section of the Cursor skills
  docs in [Sources](#sources).
- **User-invoked** (`disable-model-invocation: true`): a one-line summary, no trigger list. Why
  trigger text does nothing there: the invocation-control section of the Claude Code skills docs
  in [Sources](#sources).
- Third person. No first or second person in the prose; a quoted user utterance keeps the user's
  voice. Trigger text may keep calibrated urgency.
- Name a sibling skill only when probes show the two are confused (see [Measurement](#measurement)).
- Length: aim for the target, 250 characters; above 350 warns, and above the spec's field
  maximum fails. The target and the warn threshold are `/skill-quality:check` settings
  (`description_target`, `description_warn`, read from the repository's convention home); the
  field maximum is fixed. The upstream description caps, the listing truncation and the shared
  listing budget live in the pages [Sources](#sources) names; `/skill-quality:check` holds the
  current values, enforces the caps and estimates the budget (`listing-budget`). Our own measure
  of Pocock's skills: descriptions run median 130 and max 419 characters (as of 2026-10-06; recheck when a re-measure at a newer commit moves it).

## Body

- **Bare invocation.** Run with no action, a skill infers the action and its arguments from the
  conversation. A read-only action proceeds and names what it inferred. A state
  change proposes the action and waits for a yes, a fixed floor. With nothing to infer, ask one multiple-choice question. Unattended, a state change
  stops and reports instead of proposing. Why: a read-only guess costs a rerun at worst, while a
  guessed write needs the person's yes, and an unattended run has no one to give it.
- Apply the deletion test, then the prompt audit's flags: trigger-case enumeration, step
  choreography for a judgment task, history narratives (see
  [History and provenance](#history-and-provenance)), and restated volatile specifics, which
  become a pointer record instead.
- **Degrees of freedom.** A judgment task gets the goal and the constraints, each written as what
  to do, not a step script. A fragile or mandatory sequence gets the exact command (a bundled
  script) and an instruction not to alter it; only such a sequence earns a copyable checklist.
  Decide per section. Why: agents are probabilistic, so the same question asked twice gets two
  different answers; a skill prevents that to some degree by forcing the same process when coming
  up with the answer, and for a judgment task the goal and the constraints are that process. The
  outputs still differ, as every context does, but the reasoning is yours. When a skipped gate is
  costly, a hook is the escalation, charged to the hook budget
  (`docs/contracts/hook-budget/README.md`).
- **State the action.** At every level, write the instruction as the action, and give its reason
  unless the rule's wording already shows why. With enough expertise in a topic, almost every
  taste decision has a logical reason, so a judgment rule can carry one too. When a rule doesn't
  cover a situation, the agent has to guess; a rule without reasoning is applied blindly, including in
  places where it shouldn't be, while a rule with reasoning can be applied more broadly, because
  the agent can extend the logic to cases you never wrote down. The reason matters most for a
  required step that reads as optional without one, and for a narrow rule that would otherwise be
  applied everywhere. Background that changes no action (how the rule came about, who was
  bothered) is left out. When a rule stated this way is still missed, test a reasoned wording
  against it ([Measurement](#measurement)). An example of the form:

  ```text
  Bad:  Start scale animations from 0.95.
  Good: Start scale animations from 0.95, not 0. Elements appearing from nothing feel
        unnatural, real objects always have a visible shape. The higher the initial value,
        the more gentle and elegant the entrance.
  ```

- **Choose leading words on purpose.** Prefer a term the model already holds (TDD, tautological,
  tracer bullet, a loop that goes red) over a spelled-out description. Keep a chosen term only
  when a with-and-without comparison (`/evals:plugin-eval --baseline`) shows it moves behavior.
  The doctrine lives in `/docs-hygiene:write-for-agents` ("Leading words").
- **Word each rule precisely.** A soft word in a rule the skill needs ("reasonably", "where
  appropriate") is replaced by the condition or boundary it stands for, or by a number only where
  the requirement itself fixes one; the rule is not cut for being soft. How:
  `/docs-hygiene:write-for-agents` (if enabled), "Be strict with precise words" and "The no-op test".
- **Take taste values from the project or the person.** A value set by taste (a duration, an
  easing, a size) is written into a skill only when the project or the person gives it, with its
  reason. When neither does, the skill says where to read the value or whom to ask. Why: an
  invented value reads as the project's own decision and gets copied as one.
- **Contract sections stay explicit.** A section that defines a contract (an argument grammar,
  mode selection, when to ask instead of proceed, a stop or destructive-action gate) keeps each
  rule and its reason. Tighten its prose only with an eval case behind every edge the cut
  touches. Judgment sections take the concise style in full.
- **Scope is a vertical slice.** A skill holds what changes together. Grow a well-encapsulated
  skill by progressive disclosure (reference files, scripts, a spoke per use case) instead of
  splitting it. Depth costs nothing until it's used (a file read then meets the deletion test like
  the body), while every extra model-invoked skill costs listing context
  ([Control who invokes a skill](https://code.claude.com/docs/en/skills#control-who-invokes-a-skill)).
  A split is the exception: split only when the parts change independently or answer different
  requests.
- **Layer on a skill, never restate it.** When another skill owns a behavior this skill needs,
  call that skill by name and write only this skill's own steps around the call. Its
  instructions, checklist and defaults stay out of this body. Why: a copy goes on being followed
  after the owning skill changes, so the two then disagree and nothing flags it. When the owning
  skill may not be installed, one line says what this skill does without it; that line is not a
  second copy of the procedure.
- **Config before a generated skill.** A shipped skill generates a repository-specific skill (as
  `/app-control:map` generates a project's control skill) only where repository configuration
  cannot express the difference. When config can carry it, such as a tool name the skill reads
  from the repo's config (`docs/contracts/config-cascade/README.md`), keep one shipped skill and
  read the config. Why: a generated skill is a copy that stops receiving the shipped skill's
  fixes, while config is read by the current skill on every run.
- **SKILL.md is a router, under 5,000 tokens.** It is the hub: it holds the standing rules and
  routes each action to its own spoke under `actions/`, one file per action, so a run loads the
  router and the one action it needs. The cap is a house setting; `/skill-quality:check` estimates the count at 4
  characters per token and WARNs above it (check 30). Every skill carries evals
  ([Measurement](#measurement)).
- Standing rules go in the body; bulk goes in reference files. Put a workflow or checklist first
  after the frontmatter, so it survives compaction
  ([Skill content lifecycle](https://code.claude.com/docs/en/skills#skill-content-lifecycle)).
- For structured output, the framing sentence sets strictness: an exact template for
  machine-read output, a default with a release line otherwise. Give a few diverse, canonical
  examples that portray the expected behavior, not a laundry list of edge cases that tries to
  state every possible rule; where style matters, make them labeled input/output pairs and add a
  line naming the rule. Each pair shows the input the skill is given (a described change, a
  request) and the output it should produce from it, labeled apart, as in `Input:`/`Output:`.
  A `Bad:`/`Good:` contrast of two outputs is not such a pair, because it never shows which
  input calls for the good output. Set each multi-line example apart from the instructions, in
  its own fenced block or `<example>` tags (several in `<examples>`). Name a default tool, and an escape hatch
  only with its trigger.
- Deterministic work goes in a bundled script. SKILL.md cites it as
  `${CLAUDE_SKILL_DIR}/scripts/<name>` with the verb ("Run" to execute, "See" to read), forward
  slashes only. State each dependency's install command, kept local to the project.
- A script's usage (flags, arguments, examples) lives in its `--help`. The skill names only the
  command, never a copy of the usage.
- In this marketplace, a file several plugins share (a script or a reference page) stays a plain
  copy in each plugin, because an installed plugin sees only its own directory.
  Register each copy in `scripts/shared-copies.txt`, the one shared-copies record, edit only the
  canonical it names, and generate the copies with `scripts/sync-shared-copies.sh`. Copies at the
  same path in two or more plugins also need their cluster listed in
  `scripts/cross-plugin-source-registry.txt`, or the cross-plugin drift check fails them as
  unregistered.
- Name MCP tools fully: `mcp__<server>__<tool>`, or `mcp__plugin_<plugin>_<server>__<tool>` for a
  plugin-bundled server.
- Keep a gotchas surface (`## Gotchas` or a gotchas spoke) and a `## Next` section per
  `docs/review/skills-and-agents.md`.
- Length: the upstream line guidance for SKILL.md lives in the platform best practices
  ([Sources](#sources)); `/skill-quality:check` holds the current value and enforces it. Our own
  measure of Pocock's skills: bodies run median 70 and max 160 lines (as of 2026-10-06; recheck
  when a re-measure at a newer commit moves it). Length is the symptom; the deletion test is the
  remedy. Aim for a short router, not a short skill: a large skill is sound when the agent loads
  only what the work in front of it calls for. Never cut to reach a line count.

## Stack-specific tools

A skill whose job needs a tool tied to the project's stack (a formatter, linter, test runner or
build tool) takes these steps in order:

1. Detect what the project already uses, from its manifests, lockfiles and config. When a tool for
   the job is there, use it as configured, without an interview: the project has already chosen.
2. Otherwise research the current options live (`/discovery:research`), since a tool list written
   into the skill goes stale between releases.
3. Interview the user to choose among the researched options.
4. Write the chosen setup into the project (its config file or manifest entry), not into the
   skill, so the next run finds it at step 1.

## Reference files

- One level deep: every reference file links from SKILL.md (our rule, following the platform best
  practices in [Sources](#sources)).
- Each pointer says what the file holds and when to read it; a bare "see X" is a missed
  connection.
- **A reference works without the steps.** Another skill or a person loads it through this
  skill's invocation or a documented action, never by its path, and acts on it without running
  the step sequence. So a reference names its own inputs and never leans on a value an earlier
  step set or on steps having run. Why: a reference that only makes sense mid-sequence cannot be
  reused, and a caller after one rule has to run steps it does not need.
- A spoke is read, not rendered, so no substitution variable resolves in it: cite
  `<skill-dir>/scripts/<name>`. `scripts/check-spoke-plugin-root.sh` gates the plugin-root
  and skill-dir variables in this marketplace.
- A long spoke opens with a `## Contents` block; `/skill-quality:check` warns when a spoke over
  its own line setting lacks one.
- A spoke is free until read and then costs like the body: the deletion test applies in full.

## Metadata

`metadata` holds only keys an agent or a named script consumes. `/skill-quality:check` owns the
registry of allowed keys, each with its consumer; a new key lands there with the consumer that
reads it. A key nothing reads is cut.

## History and provenance

- No PR or issue numbers, "added in" notes, incident narratives or date-conditional guidance in a
  skill. Git, the CHANGELOG and issues hold history.
- Exempt: cross-repo `owner/repo#N` pointers to an upstream bug; a bare `#N` its block also cites
  upstream (as `owner/repo#N` or an `/issues/N` or `/pull/N` URL); and stored-value records
  carrying an as-of date and recheck trigger, per the
  [upstream-drift convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#required-parts).
- A skill whose users still meet renamed names may keep a names-only "Old patterns" table, within
  the upstream-drift convention's limits.
- Attribution lives outside the skill: README, LICENSE or NOTICE, CHANGELOG.

## Agents

- `agents/*.md` bodies follow the same deletion test, history and degrees-of-freedom rules.
  `/harness-config:audit-instructions` audits them; `/skill-quality:check` does not.
- The `description` says when to delegate to the agent, in the same one-trigger-per-branch shape.
- Grant only the tools the agent needs.
- Pin `model` in frontmatter. `inherit` only for an agent that must run on the orchestrator's
  model, with the reason on the same line: `model: inherit  # reason: <why>`. An omitted field
  leaves nothing in the definition to show a model was chosen; what an omitted, pinned or
  per-call value resolves to is read at the [Subagent docs](#sources) entry's pointers.
  `scripts/validate-plugin-contracts.mjs` fails a definition that breaks either rule.

## Measurement

This section runs `/skill-quality:check`, the `/evals:*` skills, `/docs-hygiene:compress` and
`/skill-creator:skill-creator` when the `skill-quality`, `evals`, `docs-hygiene` and
`skill-creator` plugins are enabled. When one is not, say which check did not run and that
enabling that plugin would run it; never report that check as passed.

**Authoring a new skill.** Write the evals before the body: note what Claude gets wrong without
the skill, build cases for those gaps, measure a baseline, write the minimum that passes. Draw
that minimum from the expert's written knowledge: dump what is known about the topic into a
document (a plain note will do), then have an agent extract from it only what the cases show
Claude lacks, under this page, and refine it from the expert's feedback, since agents are the ones
consuming the skills. Test in
a fresh session (the authoring session knows what the text leaves out), once without the skill and
once with it. Score triggering and output separately. Read the test transcript for these signals:
files read out of order, a reference never followed, one file read repeatedly (promote it), a
bundled file never read (cut it). Carry a failure back as its general cause in your own words;
never copy a case's text and never use held-back cases.

**Rewriting an existing skill.** To run these steps across a whole plugin, follow
[rewrite-a-plugin.md](rewrite-a-plugin.md).

1. Snapshot the before state: description, body, eval results.
2. Cases first. Give every contract edge the rewrite will touch an outcome case, written from the
   before contract by a fresh agent. Check each `llm` grader against labeled samples before its
   verdict counts, and prefer deterministic graders on long output. Freeze the cases before any
   after-version run; a grader fixed later must accept every reply that meets the case's stated
   outcome, never the before version's wording.
3. Freeze a probe set of 16 to 20 queries (this protocol's house setting), written by a fresh
   agent from the before description,
   including near-misses aimed at same-plugin competitors. Add a held-out set written blind from a
   neutral statement of the skill's purpose, kept from the rewriter, and decide on it. A held-out
   set is spent once it is committed or read query by query: each rewrite round writes a fresh one.
4. Measure before and after: the model-graded trigger rate on the probes
   (`/skill-quality:check measure-invocation`, or `claude plugin eval` on the cases it emits) and
   the plugin's eval cases, per model the skill targets. Run the versions concurrently with the
   same flags: run conditions drift, so before and after runs made hours apart are not
   comparable. Read a number only from a run `/evals:plugin-eval` judges valid, and compare the
   versions with its two-version noise report. Trust a pass only from a suite that can detect a
   loss: run the negative control in [rewrite-a-plugin.md](rewrite-a-plugin.md#order-of-work)
   step 4, and keep the before text of any part it finds unmeasurable. **Cutting text** below holds
   two exceptions. A whole-page deletion is
   proven with a sensitivity control instead, the page replaced by a plausible but wrong version
   and run beside the before version; a page it finds unmeasurable stays. Every other cut keeps
   the negative control.
5. Diff meaning with `/docs-hygiene:compress compare`, labeled by a fresh agent.
6. Ship on non-inferiority: no lost trigger, case or directive, with a margin of 5 points on
   mean case score and trigger rate (this protocol's house setting), and no single case dropping
   by a third or more without a measured cause. Decide the description and the body separately,
   and ship only parts that were measured. A named cause for a regression is a hypothesis until
   restoring the text moves the number; when no restore closes the gap, keep the before text. A
   deterministic lexical score is a tripwire only, never the verdict.
7. Commit the skill's own artifacts: its outcome cases and its frozen probe file. Never commit
   what a run regenerates: cases emitted from probes, judge-calibration suites, run results, or
   copies of the plugin made for the run.

**Cutting text.** Run Anthropic's skill-creator as it ships (`/skill-creator:skill-creator`); no
skill here wraps it, because a wrapper restates upstream behavior that then drifts (the
precedence rule at the top of this page). Cut text from a shipped skill by this route: make the cut
(by hand or with `/docs-hygiene:write-for-agents`, which took over shortening from
`/docs-hygiene:compress`), label what it changed with
`/docs-hygiene:compress compare`, then run the skill's cases with the removed text and without it
(`/evals:plugin-eval --baseline <before.json> --margin <m>`). The cut ships only under step 6's
non-inferiority rule; otherwise the removed text stays. When the skill-creator plugin is
enabled, its
[comparator agent](https://github.com/anthropics/skills/blob/main/skills/skill-creator/agents/comparator.md)
adds a blind A/B judgment of the two versions' outputs; without it, the eval run above is the
comparison. Replacing a restated upstream fact with a
pointer to its live upstream section, as the
[upstream-pointer rule](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/review/skills-and-agents.md)
requires, needs no eval run; a removed sentence giving a reason the skill acts on still does, or it
stays. A cut to a description also re-measures triggering on the probes (steps 3 and 4).

Two exceptions follow the marketplace's
[instruction economy rule](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#instruction-economy).
Remove generic advice, or a whole skill, that scores no higher than the no-plugin arm on the target
models. Generic advice no case can measure may go on the owner's approval. Neither covers a safety
rule, a tool contract, an output format or an owner decision.

For a skill run on Claude Fable (the Fable 5 guide says skills written for earlier models can be
too prescriptive), judge removing older prescriptive text by a blinded ablation: the comparator above
plus the eval run, for each candidate skill. Step 6 stays the ship bar. Edit a skill only in a
reviewed change, never mid-task from the session that is using it.

- **Pointer**: see [Fable 5 guide, recommended scaffolding
  changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#recommended-scaffolding-changes).

**Re-auditing shipped skills.** On each model release, re-audit every shipped skill against this
page on the new model, since a line the previous model needed may now fail the deletion test. Each
cut the re-audit proposes takes the cutting-text route above, tested with and without the removed
text.

Re-run on any change: a description change re-measures triggering, a body change re-measures
output (`/evals:plugin-eval` for a plugin suite). Every skill has evals, since a change to a
skill without them cannot show it lost nothing; the only exception is a recorded skip in
`scripts/evals-warrant-exemptions.txt`, which check 14 honors. A skill's cases are `case.yaml` cases in its
plugin's `evals/` directory (`/evals:design skill <name>` writes them); `/evals:validate` checks
them before a run.

**Pre-share checklist.** Each row is mechanical (a `/skill-quality:check` check decides it),
judgment (a reviewer reads) or attestation (the author states it).

- Frontmatter and body: description caps (mechanical, checks 2 and 2b); "Use when" phrasing
  (mechanical, check 12); SKILL.md line cap (mechanical, check 4); SKILL.md router cap of
  5,000 tokens (mechanical WARN, check 30); one `actions/` file per action (judgment);
  skill-internal paths resolve with forward slashes (mechanical, check 5); spoke directories
  referenced from the hub (mechanical, check 15); `## Contents` on a long spoke (mechanical,
  check 26); explicit `disable-model-invocation` (mechanical, check 24); gotchas surface
  (mechanical, check 11); arguments follow the skill argument shape (judgment); every other rule
  on this page (judgment).
- Scripts: `scripts/*.test.sh` pass (mechanical, check 7); no committed cache or build artifacts
  (mechanical, check 13); injected `!` commands portable with a fallback (mechanical, checks 19
  and 20); output names what the script did, including on failure (judgment).
- Evals and testing: suite cases present (judgment) and valid (`/evals:validate`); under
  `--require-evals`, check 14 passes when a suite case lists the skill's directory name in a
  one-line `tags: [...]` (mechanical); fresh-session baseline captured
  (attestation); models exercised, from the Agent-tool model aliases (the [Subagent docs](#sources)
  entry holds the pointer) (attestation); a skill
  run under a `model` override or inside a subagent names every target model, or says which are
  untested (attestation).

Close with `/skill-quality:check <skill>`: it answers the mechanical rows, and its WARN lines are
the reviewer's reading list for the rest.

## Sources

Each record is a section-anchored pointer; a record of our own measurement adds its as-of date and
recheck trigger. Re-read the pointer before acting on a figure.

- **Claude Code skills docs**: listing cap and budget at
  [Skill descriptions are cut short](https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short);
  invocation defaults at
  [Frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference); the
  user-invoked context rule at
  [Control who invokes a skill](https://code.claude.com/docs/en/skills#control-who-invokes-a-skill);
  compaction at
  [Skill content lifecycle](https://code.claude.com/docs/en/skills#skill-content-lifecycle); the
  fresh-session loop at
  [Evaluate and iterate on a skill](https://code.claude.com/docs/en/skills#evaluate-and-iterate-on-a-skill).
- **Platform best practices**: description cap at
  [YAML frontmatter requirements](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#yaml-frontmatter-requirements);
  voice at
  [Writing effective descriptions](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#writing-effective-descriptions);
  [Set appropriate degrees of freedom](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#set-appropriate-degrees-of-freedom);
  line limit at
  [Progressive disclosure patterns](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#progressive-disclosure-patterns);
  [Avoid deeply nested references](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#avoid-deeply-nested-references);
  [Evaluation and iteration](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#evaluation-and-iteration);
  [Checklist for effective Skills](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#checklist-for-effective-skills).
- **Agent Skills specification**: the portable `description` limit at
  [description field](https://agentskills.io/specification#description-field).
- **Cursor skills docs**: the skill frontmatter fields at
  [Frontmatter fields](https://cursor.com/docs/skills#frontmatter-fields).
- **Prompt audit**, `shared/prompt-audit.md` in the `claude-api` skill bundled with Claude Code
  (read at 2.1.292). As of 2026-10-06. Recheck: a Claude Code release changes that file.
- **Subagent docs**: [Choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model)
  for the model resolution order and the Agent-tool alias set,
  [Run every subagent on one model](https://code.claude.com/docs/en/sub-agents#run-every-subagent-on-one-model)
  for the force setting that overrides frontmatter `model`, and
  [Available tools](https://code.claude.com/docs/en/sub-agents#available-tools).
- **Pocock's skills**, <https://github.com/mattpocock/skills> at commit `6fd9479`, measured by us
  over 38 skills. As of 2026-10-06. Recheck: a re-measure at a newer commit moves a median or a
  shape.
- **Skill-creator**, <https://github.com/anthropics/skills/blob/main/skills/skill-creator/SKILL.md>
  (eval modes, description voice).
- **Skill-creator reasons**,
  [How to think about improvements](https://github.com/anthropics/skills/blob/main/skills/skill-creator/SKILL.md#how-to-think-about-improvements).
- **Skill-creator comparator**,
  [agents/comparator.md](https://github.com/anthropics/skills/blob/main/skills/skill-creator/agents/comparator.md)
  (blind A/B judgment of two versions' outputs).
- **Context engineering post**,
  [The anatomy of effective context](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents#the-anatomy-of-effective-context).
- **Vendored playbook**, `vendor/upstream-skill.md`, maintained by `/playbooks:update`. For its current
  drift state, read `/playbooks:update --check` and the `SKILL.md` metadata. Recheck: the next
  `/playbooks:update` run.
