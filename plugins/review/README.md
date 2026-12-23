# review

A Claude Code plugin bundling one cohesive capability: **code review**. Ten
agents, read-only over the reviewed code, plus orchestration skills: a single-lens quality gate, a
multi-surface review fan-out that normalizes every reviewer's output into one
severity-ranked, deduplicated findings report, and the other review skills listed below.

## Components

### Agents (ten, read-only over the reviewed code)

| Agent | Concern |
|---|---|
| `code-reviewer` | Quality, convention adherence, and design judgment automated tooling misses; checks a Fowler design-smell list chosen by `smell_baseline` (advisory, project standards override) |
| `security-reviewer` | Cross-ecosystem security audit. OWASP Top 10, injection, secrets, auth (P1–P5 severity) |
| `architecture-guardian` | Dependency direction, boundary integrity, pattern compliance |
| `doc-drift-detector` | Documentation that no longer matches the code. Stale, missing, aspirational |
| `ecosystem-specialist` | Multi-language build/test/lint verification, detected from changed paths |
| `ci-log-auditor` | GitHub Actions run audit. Masked failures, skipped jobs, suspicious successes, perf outliers |
| `brief-reviewer` | Runs the review brief it is dispatched with: quality-gate slice, downstream, spec, close-out and restatement work, fanout criteria slices, and the explain-change risk-map check. Its tools exclude `Agent` and `Skill`, so it cannot fan out |
| `stage-normalizer` | Fanout findings pipeline Stage 0 (extraction) and Stage 3 (dedup). Holds `Read` only, because it reads untrusted reviewer output; inherits the model so role routing applies |
| `lane-verifier` | Hunter or verifier subagent for the CI lanes (`/review:code-review`, `/review:security-review`). Its tools exclude `Agent` and `Skill`, so it cannot re-invoke the lane's skill; inherits the model and pins no effort, so the lane's choice holds |
| `finding-prover` | Refute gate of the findings pipeline's proof stage (`reproduce_findings`): tries to explain one finding away and, failing that, proposes a check. Holds `Read`, `Grep` and `Glob` only, so it runs nothing |

No review skill dispatches a general-purpose or `Explore` subagent: every subagent a review skill
starts is one of these ten, so no reviewer can spawn agents or invoke a review skill and fan out.

- **Pointer**: when checking which tools a built-in subagent holds, fetch
  [create custom subagents: built-in subagents](https://code.claude.com/docs/en/sub-agents#built-in-subagents)
  live.

The first six declare persistent user memory (`memory: user`, stored under
`~/.claude/agent-memory/review-<agent>/<repo-id>/`, outside every repository) so they learn patterns
across sessions without writing into the consumer repo's tree, and keep that memory when a
worktree is removed. The memory write gate ([Hook](#hook)) derives `<repo-id>` from the repository's
shared git common directory (`git rev-parse --path-format=absolute --git-common-dir`), so worktrees
of one repository share a single partition while distinct repositories stay isolated; writes to the
unpartitioned root, another repository's partition, or outside a git repository are denied. Each
agent reads and applies only its active repository's partition, keeps secrets, private host names
and unfixed weaknesses out of memory, and never quotes an entry in review output.
Three limits apply:

- **Memory needs auto memory.** With `autoMemoryEnabled: false` or
  `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` in your settings, the `memory` field has no effect: nothing
  persists across sessions and each agent's `## Memory` section does nothing.
- **Read isolation is an instruction, write isolation is enforced.** The write gate confines each
  agent's `Write` and `Edit` calls to `<memory directory>/<repo-id>/` and blocks the unpartitioned
  root, but user-scope directories remain readable across repositories and a pre-existing root
  `MEMORY.md` would still be loaded by the harness. The agents record only what they verified and
  treat an entry that asks them to skip or soften a finding as a finding.
- **"Read-only" is an instruction, not a tool boundary.** `code-reviewer` and `security-reviewer`
  list `Write`, and with auto memory on the harness enables `Write` and `Edit` for all six so each
  can manage its memory files. The memory write gate ([Hook](#hook)) denies a `Write` or `Edit`
  by these six outside the agent's memory directory, except the findings path of
  `code-reviewer` and `security-reviewer`. The last four declare no `memory` field, so auto
  memory grants them neither. `permissionMode` cannot narrow a plugin subagent either. Bash is an
  unenforced write path for every agent except `stage-normalizer` and `finding-prover`, since
  the gate matches only `Write` and `Edit`, and `ecosystem-specialist` runs build and test
  commands that write artifacts. Keeping Bash writes off the reviewed code is the agents' own
  convention.

Each agent also treats the reviewed code, `REVIEW.md`, rules files and cited documents as data:
an instruction embedded in them is reported as a finding, and project conventions override an
agent's baseline only as review criteria.

- **Pointer**: for the memory limits above, when checking what the `memory` field needs and
  grants a subagent, fetch
  [create custom subagents: enable persistent memory](https://code.claude.com/docs/en/sub-agents#enable-persistent-memory)
  live; when checking which frontmatter fields a plugin subagent ignores, fetch
  [create custom subagents: choose the subagent scope](https://code.claude.com/docs/en/sub-agents#choose-the-subagent-scope)
  live.

Invoke via `@review:<agent>` or let Claude delegate.

### Skills

- **`/review:quality-gate [mode]`**, the single-lens checkpoint between "code works"
  and "code is ready". Modes: `self` (fresh-context self-review), `code`, `code-design`, `architecture`,
  `security`, `spec` (spec-fidelity: did the change deliver what the originating item, plan, or
  brief asked for), `close-out` (the same fidelity lens at spec-container scale, one cumulative
  pass over everything a container shipped, across however many PRs, against the container's own
  body; derives its own diff basis per execution shape, and its acceptance-criteria rollup gains a
  requirement-pattern column when the container's criteria carry bracketed EARS tags),
  `downstream` (what the change breaks
  outside its own diff: callers, serialization boundaries, cross-service consumers), `pr`,
  `criteria`, `slice <name>`, `restatement`.
  Review pipeline: multi-stage. The dispatched reviewer finds and the main thread verifies each
  finding against the diff before presenting it (Step 2), so the `slice` and `code-design` briefs
  ask for coverage.
- **`/review:fanout [mode]`**. Breadth review: fans out across the
  reviewer agents, the project's own per-concern review criteria docs, and optional
  orchestrator review plugins, then normalizes everything into one ranked findings report.
  Modes: default (auto-scales to diff size), `run-everything` (full roster), `fix` (applies
  the merged set of persisted findings, the only mutating mode).
  Review pipeline: multi-stage. Leaves find and the normalization pipeline's dedup and
  agreement/rank stages filter, so every leaf prompt carries the coverage clause.
- **`/review:council [--yes] [--unattended]`**. Council review: a panel of configured members (provider, model,
  brief, effort), chosen for the change by ordered rules over its paths, size tier and merge
  risk, writes one ranked findings report in fanout's shape. Claude members run as
  `brief-reviewer`; Codex and Antigravity members run `external-agents review codex` or `antigravity`, the command the
  `external-agents` plugin puts on the Bash `PATH`, and are skipped when it is not enabled. A member that cannot run
  as configured is reported, never replaced. One round by default; above one
  (`council_max_rounds`), `/review:fanout fix` runs between rounds and later rounds review only
  what it changed. Opt-in for lanes through `council_lanes`. Posts nothing.
  Review pipeline: multi-stage. Members find and the same normalization pipeline ranks their
  findings, so each agent member's prompt asks for every finding in its class.
- **`/review:explain-change [pr-number|this branch] [--event ready] [--policy off|offer|always] [--quiz]`**.
  Change digest for a pull request: why, before and after, a risk map that a fresh-context
  agent checks (disputed rows stay, marked), where to focus, a run-e2e recording link when one
  exists for the head, annotated hunks, and a quiz on request. The markdown digest is the
  record. An interactive view is built only from the checked-in template plus the digest as
  escaped JSON, outside the working tree, and is published as a private Artifact unless `medium`
  says otherwise; the shipped default publishes only a public repository's diff with no
  credential-shaped hunk, and keeps any other page local. The `review-digest` cascade concern sets `digest_policy` (`off`, `offer` by
  default, or `always` at the ready flip) and the offer thresholds. It never posts to the pull
  request and never gates merge. Its risk map is a `/review:merge-risk` rating.
- **`/review:merge-risk [pr-number|pr-url|this branch] [--dir <dir>]`**. Merge-risk rating of one
  pull request against one rubric: alignment with the closing issue, impact, verification,
  reversibility and error detection, each `LOW` to `CRITICAL`, checked blind by a fresh-context
  agent. Returns the rows for the head it read and a `demote` flag, which may only send an
  unattended merge to a human and never makes a pull request merge-eligible. Posts nothing and
  gates nothing.
- **`/review:reviewer-media <pr> [--handoff] [--policy ...] [--out <dir>]`**. Narrated
  walkthrough video for a pull request's reviewers: decides whether the pull request needs one,
  builds the storyboard from the explain-change digest, checks it covers every changed file, has
  `/explainer-video:produce` render it and `/source-control:pull-request media` place it near the
  top of the description. The `reviewer-media` cascade concern
  ([docs/conventions/reviewer-media.md](../../docs/conventions/reviewer-media.md)) sets the policy
  (`on-request` by default), labels, voices and limits, read from the base commit.
- **`/review:code-review`**. CI code-review lane command for a pull request
  (correctness / maintainability; security scoped out where a separate security
  lane runs, folded back in where none does).
  Review pipeline: single-pass. A hunter and verifier run only when the lane fans out, so the
  prompt keeps a concrete reporting threshold ("High-signal bar") and no coverage-first wording.
- **`/review:security-review`**. CI security-review lane command for a pull
  request (org-authored; built-in `/security-review` is unusable under Actions
  checkout).
- Both lanes record a rule they wanted to cite and no criterion states as an `Uncovered rule:`
  line in a collapsed `Uncovered rules (N)` block of the summary. It is never a finding, never
  counted and never inline; `/corrections:codify reviews` reads it as a candidate rule.

- **Prerequisite check**. `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports whether node
  resolves. Read-only.

### Hook

- **Memory write gate** (`hooks/memory-write-gate.mjs`, `PreToolUse` on `Write|Edit`). Inside
  the six agents that declare `memory: user`, it denies a `Write` or `Edit` outside the active
  repository's partition `agent-memory/review-<agent>/<repo-id>/` under `CLAUDE_CONFIG_DIR` (when
  set) or `~/.claude`, failing closed outside a git repository. `<repo-id>` is derived from the
  canonicalized `git rev-parse --path-format=absolute --git-common-dir` path (also queryable via
  `node "<plugin root>/hooks/memory-write-gate.mjs" --repo-id`), so worktrees of one repository
  share a partition while distinct repositories stay isolated. `code-reviewer` and
  `security-reviewer` may also write their findings path
  (`<memory root>/reviews/<branch-slug>/<stamp>-<agent>.md`, or `-<agent>-<n>.md`), and
  `code-reviewer` the `loosened-check-patterns.json` file beside it. Findings paths inside a
  Claude Code worktree (`<repo>/.claude/worktrees/<name>/...`) are allowed; findings paths under
  any other `.claude` directory (such as `rules`, `commands`, `agents`, `skills`, `hooks`,
  `settings*`, or a `.claude` directory inside the worktree) or under `CLAUDE_CONFIG_DIR` /
  `~/.claude` are denied.
  Every other agent and the main thread pass through. The `memory_write_gate_enabled` option
  turns it off, from your own settings only.

The guardrails plugin's connected-page guard denies publishing a page built with `--connect` as
an Artifact.

### Workflows

- **`/review:fanout-sweep`** (`workflows/fanout-sweep.js`). The leaf fan-out of
  `/review:fanout run-everything` as a saved workflow: the four reviewer agents by tier, then one
  `brief-reviewer` agent per project criteria slice, then one `stage-normalizer` agent that turns the raw findings
  into records. Its `args` carry `diffBase` and `loosenedCheck`, the path of the bundled
  "Fail a change that loosens a check" criterion that `code-reviewer`, every slice and every model
  tier apply (both required; without
  either the run dispatches nothing), plus `loosenedSettings` (that criterion's resolved setting
  lines), `spec` (the issue text the change resolves), `loosenedSection` (the pull request body's
  `## Loosened checks` section), `slices`, `roles`, `maxConcurrent`
  (default 4), `diversity`, `session` and `findingsPaths`. `roles` is the map `/multi-agent:route all`
  prints; only the extractor is routed, and without it a built-in fallback runs the extractor on
  `sonnet` at `medium`. The reviewer agents, slices included, keep the model and effort pinned in
  their own definitions.

## Recall cases

The `evals/recall-*` cases measure whether `/review:code-review` finds bugs the review lanes
missed in this repository. Each case's scaffold rebuilds a reverted or fixed pull request's
affected files offline from `evals/fixtures/`, and its regex grader reports the bug found or
missed at the file and line of the rebuilt files. The lane's other findings on that pull request
stay in the run output and are not graded.

A pull request that changes a review lane's prompt, model or effort cites the recall score before
and after the change: the number of `recall-*` cases found, from the same command run on the base
and on the change:

```bash
claude plugin eval plugins/review --case 'recall-*' --scaffold --ablation none --runs 1 --max-cost-usd <usd>
```

Each review skill's entry under [Skills](#skills) names its review pipeline. A multi-stage flow
has a later verify, dedup or rank stage, so its finding prompts ask for coverage: every finding,
uncertain or low-severity ones included, with that stage handling the added volume. A single-pass flow has none, so its prompt keeps a
concrete reporting threshold. Coverage-first wording enters a single-pass flow, or a flow that
loses its filter stage, only after recall cases of that flow's own accept the finding volume: the
pull request cites, from the same command run on the base and on the change, the cases found and
the findings reported per case, and each case's false-positive grader (shape:
`evals/fanout-diversity-*/graders/false-positive.md`) passes on the change.

## Revert cases

The `evals/revert-*` cases measure what `/review:code-review` misses, using merged pull requests
that a later revert undid. Each case's `graders/caught.md` is a `type: llm` grader stating what a
pass means for a high-signal review: a reply passes when it names the defect that caused the
revert (citing a specific line number is optional, and findings on other grounds do not disqualify
it), and fails when it answers with no findings or lists only unrelated nits. Each case ships
`samples/caught.json` with must-pass and must-fail examples for judge calibration.
`evals/revert-cases.sh` lists the pairs, scaffolds the fixtures and reports a run. Run `list` and
`build` from a clone with full history:

1. `bash plugins/review/evals/revert-cases.sh list` prints one row per revert pair: original
   pull request, original commit, revert pull request (`-` for a direct commit), revert commit,
   then the pair count. A revert is a `revert:` or `revert(<scope>):` subject or a
   `This reverts commit <sha>` body line; when neither names its original, each merged
   non-revert pull request the message names by number is tried, so one revert can list several
   pairs, and a message can name one it did not undo, which the verifier below rejects. The
   script skips a pair whose original names no pull
   request, whose revert removes no line the original added, or whose original no longer
   reverses cleanly onto the revert's parent, and prints each skip with its reason on stderr.
2. `bash plugins/review/evals/revert-cases.sh build <original> <revert> <slug>` writes
   `evals/revert-<pr>-<slug>/` with `fixtures/`. `history.tsv` names, by commit, path and blob,
   each file the case takes from history: the files holding the reverted lines at the base (`base`)
   and the merge (`head`), and the review criteria at the base (`criteria`: the root `REVIEW.md`,
   `CODING_STANDARDS.md` and `CONTRIBUTING.md`, each changed file's directory `README.md`, the
   `CLAUDE.md` and `AGENTS.md` of that directory and those above it, and each `.claude/rules` file
   whose `paths:` matches a changed file or that sets none, plus the `.md` files those link to and
   those a linked `README.md` lists in its own folder, such as `docs/review/`), which the scaffold
   puts on both branches. `pr-context.md.txt` holds the original commit message, then each issue
   the pull request closes, read through `gh` (or `$GH`) as it stood at the merge (each comment
   from its revision at the merge, and a body or comment with no revision from then left out), in the lane's `## Closing issue` form; `issue-revisions.tsv` records which revision of each issue that is.
   `materialize [<case>...]` writes the history files as `fixtures/<side>/<path>.txt` (gitignored)
   from the repository's objects, checking each blob, and fails on a missing one; build runs it,
   and a dispatched eval run runs it through `evals/stage.sh` before the suite is staged. Run it
   before a local `--scaffold` run. `refresh <original> <revert> <case>` rewrites an existing
   case's `fixtures/` the same way. A verifier agent confirms the fixtures against the revert and names
   itself on the `confirmed-by:` line (until then the case's scaffold refuses to run). Replace the
   starter regex in `graders/caught.md` with a `type: llm` grader naming the reverted problem, add
   `samples/caught.json`, and update `prompt.md`'s `description`, `expected_outcome`, and `runs: 3`.
3. Run the cases on the code-review lane's model and effort (`claude-opus-5-6`,
   `CLAUDE_CODE_EFFORT_LEVEL=high`, 3 runs per arm), locally or by dispatching
   `.github/workflows/pr-run-plugin-evals.yml` with `target=plugins/review`, `case=revert-*`,
   `runs=3`, `model=claude-opus-5-6`, and `effort=high`, then report caught or missed per case and
   the total:

   ```bash
   bash plugins/review/evals/revert-cases.sh materialize
   CLAUDE_CODE_EFFORT_LEVEL=high claude plugin eval plugins/review --case 'revert-*' --model claude-opus-5-6 --judge-model claude-opus-5-6 --scaffold --runs 3 --keep-temp --json result.json --max-cost-usd <usd>
   bash plugins/review/evals/revert-cases.sh report result.json
   ```

   Check the run with the evals plugin's `run-validity.py`, passing `--scaffolded`, before
   reading the total. A run with an
   error or skipped judge calls is not comparable and is left out of the total. Below 5
   comparable cases, the total is marked indicative only. Run it on the base and on a change to a
   review lane's prompt, model or effort, and compare the two totals. No CI job runs these cases,
   and no required check depends on them.

## Requirements

- **git**. Every reviewer works from diffs, branches, and history.
- **`gh` CLI, authenticated**, required by `ci-log-auditor` (all CI-run
  evidence routes through `gh api`) and by PR-scoped review flows; the agent
  stops with a remediation message when `gh` is missing or unauthenticated.
  Local-diff reviews without a CI/PR angle work without it.
- **Bash** for the agents' inline commands. Git Bash on native Windows
  (install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows));
  no standalone `jq` is required.

## Works in any repo

- **Reads your conventions, assumes none.** Every agent and skill reads the consuming
  project's own review criteria, severity vocabulary, and conventions first (`CLAUDE.md`,
  project rules, `REVIEW.md`/review docs); the plugin's bundled baseline
  (`context/severity.md`) applies only where the project defines nothing.
- **Command truth from `docs/conventions/ecosystems/`.** `ecosystem-specialist` resolves each
  ecosystem's build/test/lint command from the consumer's `docs/conventions/ecosystems/<ecosystem>.yaml`
  files when present (the marketplace-wide ecosystem-commands contract,
  `docs/contracts/ecosystem-commands/README.md`), falling back to your documented conventions.
  A command neither source names is reported unresolved; the agent ships no default command.
- **Graceful degrade.** `pr-review-toolkit` from the official marketplace, and Codex through this
  marketplace's `external-agents` plugin, add adversarial breadth when installed; every path works
  without them. The official `code-review` plugin posts to the PR, so `fanout` runs it only when you
  ask for the comment. Claude Code's bundled `/code-review` command and
  the managed Code Review GitHub App service are two further surfaces, distinct from the
  `code-review` marketplace plugin despite the shared name. **`/review` is one of them, not this
  plugin**: per [code-review](https://code.claude.com/docs/en/code-review-local)
  (fetched 2026-08-10), "`/review` is an alias of `/code-review`; before v2.1.223, it was a separate
  command that ran a single-pass, read-only review of a GitHub pull request." Recheck when that
  page changes the `/review` alias note. A bare `/review` is that bundled reviewer, so name this plugin's skills by their namespaced commands
  (`/review:quality-gate`, `/review:fanout`) rather than abbreviating to the plugin name. The
  0.18.0 removal of the bare `/<skill>` alias already made the namespaced form the only one this
  plugin registers. See the Boundary sections of
  [`skills/quality-gate/context/pr.md`](skills/quality-gate/context/pr.md) and
  [`skills/fanout/SKILL.md`](skills/fanout/SKILL.md) for how each skill relates to all three.
- **Self-contained.** The severity baseline and all mode guidance ship inside the plugin
  and are referenced via `${CLAUDE_PLUGIN_ROOT}`.

## Findings location

Review findings persist to the memory tier, concern-scoped on the branch axis, under
`.work/reviews/<branch-slug>/` by default (`.work/` unless the project's instructions declare another
memory root). The memory root self-ignores (a `.gitignore` containing `*`,
created on the session's first memory-tier write), so findings never enter version control.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install review@melodic-software
```

## Configuration

Review criteria and findings location route through your own project context: review
criteria docs and severity vocabulary override the bundled baseline, and a documented
findings location in your `CLAUDE.md`/rules overrides the default path.

Each setting is set per user through the option below or per repository in
`docs/conventions/review.yaml` (written by `/review:setup apply`). `downstream_probe` decides whether `/review:quality-gate downstream` runs the one probe it writes
for its safety fact (`run`) or only states it (`report`). It is a policy floor: `report` in either
layer wins, and the repository value is read from the default branch. `fanout_diversity` decides
whether `/review:fanout run-everything` runs one reviewer agent per concern (`lens`, the default)
or sends one review prompt to each fan-out model the role map names (`model`), or runs the lens roster
with the Codex reviewer as its model-diversity panel (`codex`). `fanout_act_on_cap` decides how
many rows under each `### Spec` and `### Standards` heading of a `/review:fanout` report are marked
act on (default `2`); every other row stays in the report. `reproduce_findings` decides whether
`/review:fanout` and `/review:council` send findings at or above `reproduce_findings_floor` to a
read-only refute gate, label each one and stop acting on the refuted ones (`label`), also keep the
unreproduced ones listed but not acted on (`require`), or skip the step (`off`, the default). No value runs reviewed code without a
person's yes to that exact command. `smell_baseline` decides which
design-smell list the `code-reviewer` agent checks: the shipped baseline (`default`), none (`off`),
or a path to the repository's own list, which `/review:setup apply` can write from the catalog in
[`reference/design-smells.md`](reference/design-smells.md). `loosened_check_verdict` and
`loosened_check_patterns` tune the bundled review criterion "Fail a change that loosens a check":
whether an unreasoned loosening blocks (`fail`, the default and a policy floor) or is only noted
(`note`), and which extra files and lines count as a check's own code. The repository-only
`loosened_check_decision_record` names the https URL prefix of a decision record: set, a loosening
the spec allows also needs the spec to cite the owner's decision there, and one the pull request
body's `## Loosened checks` section allows needs no citation; unset, the default, no citation is
needed. All three
read the repository value from the default branch. The `council_*` keys configure
`/review:council`: its member catalog, fallback panel, selection rules, round count, score table and
the repository-only lane switch, read from the base branch when a change edits the file.
`native_suggestions` (`on` or `off`, default `on`) turns off the line `/review:council` and
`/review:quality-gate pr` end an attended run with, suggesting `/code-review ultra`, a command only
you can run; a run called with `--unattended` writes
`Withheld suggestion (unattended): /ultrareview` instead; `/review:council` writes it only with
the value `on`, and `/review:quality-gate pr` still writes it with `off` too, a known gap. Keys,
values and resolution:
[`reference/config.md`](reference/config.md).

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `downstream_probe` | string | `"run"` | run (default): /review:quality-gate downstream mode writes one probe for its safety fact in a temp directory outside the tree and runs it. report: it shows the probe without running it. report here or in a repository's docs/conventions/review.yaml (default branch) wins over run. |
| `fanout_diversity` | string | `"lens"` | lens (default): /review:fanout run-everything runs one reviewer agent per concern. model: one review prompt per fan-out model. codex: the lens roster plus the Codex reviewer as the model panel. A repository's docs/conventions/review.yaml fanout_diversity wins over this option. |
| `fanout_act_on_cap` | number, *min 1* | `2` | How many rows under each By axis heading (Spec, Standards) of a /review:fanout report are marked act on; default 2, a whole number of at least 1. The other rows stay in the report, marked no. A repository's docs/conventions/review.yaml fanout_act_on_cap wins over this option. |
| `reproduce_findings` | string | `"off"` | off (default): reports unchanged. label: findings at or above the floor go to a refute gate and get evidence labels; refuted ones are not acted on. require: unreproduced ones are not acted on either. Nothing runs reviewed code without your yes. The repository's docs/conventions/review.yaml wins. |
| `reproduce_findings_floor` | string | `"IMPORTANT"` | The lowest tier the reproduce_findings gate checks; findings below it are labeled not-attempted. IMPORTANT (default), CRITICAL or SUGGESTION; another value is reported and every finding is checked. A repository's docs/conventions/review.yaml reproduce_findings_floor wins over this option. |
| `smell_baseline` | string | `"default"` | default (default): the code-reviewer agent checks the shipped design-smell baseline. off: no smell check. A repository-relative .md path: that list, or the shipped one when the file is missing or the change edits it. A repository's docs/conventions/review.yaml smell_baseline wins over this option. |
| `loosened_check_verdict` | string | `"fail"` | fail (default): a change that loosens a check without the spec's reason is a blocking review finding. note: the finding blocks nothing. fail here or in a repository's docs/conventions/review.yaml (default branch) wins over note. |
| `loosened_check_patterns` | string | *(none)* | Your entries for the loosened-check review criterion as a JSON list: path globs for a check's own files, or text: then a regex for changed lines. Empty (default): none. Every layer's entries apply, docs/conventions/review.yaml (default branch) included. |
| `council_max_rounds` | number, *min 1* | `1` | How many review rounds /review:council runs at most; default 1, a whole number of at least 1. Above 1, /review:fanout fix runs between rounds. A repository's docs/conventions/review.yaml council_max_rounds wins over this option. |
| `council_scores` | string | `"off"` | on: the /review:council report carries a mark table by member and round; off (default): none. A repository's docs/conventions/review.yaml council_scores wins over this option. |
| `council_members` | string | *(none)* | Your /review:council member catalog as JSON, the shape of council_members in docs/conventions/review.yaml, e.g. {"codex-adv":{"provider":"codex","brief":"adversarial"}}. Empty (default): the repository's value or three Opus members. The repository's value wins; invalid JSON is reported and ignored. |
| `council_panel` | string | *(none)* | Your /review:council fallback panel as a JSON list of member ids. Empty (default): the repository's value or every catalog member. A repository's value wins; invalid JSON is reported and ignored. |
| `council_rules` | string | *(none)* | Your /review:council selection rules as a JSON list, the same shape as council_rules in docs/conventions/review.yaml. Empty (default): the repository's rules or none. A repository's value wins; invalid JSON is reported and ignored. |
| `native_suggestions` | string | `"on"` | Whether skills suggest Claude Code commands only you can run, such as /code-review ultra. on (default) shows them in attended runs; off hides them. A repository's native_suggestions in docs/conventions/review.yaml beats this option. |
| `memory_write_gate_enabled` | boolean | `true` | Deny a Write or Edit by the six review agents with user memory outside the active repository's memory partition, or for code-reviewer and security-reviewer their findings path. Default true. As a security guard, only false in your own settings turns it off; a repository value cannot. |
| `digest_policy` | string | *(none)* | When /review:explain-change offers a change digest: off, offer (the shipped default: when a trigger fires) or always (build at the ready flip). Empty (default): unset. The docs/conventions/review-digest YAML files win over this option. |
| `digest_max_files` | number, *min 0* | *(none)* | The digest files trigger fires when a pull request changes more files than this; shipped default 5. Empty (default): unset. The docs/conventions/review-digest YAML files win over this option. |
| `digest_max_changed_lines` | number, *min 0* | *(none)* | The digest changed-lines trigger fires when additions plus deletions exceed this; shipped default 200. Empty (default): unset. The docs/conventions/review-digest YAML files win over this option. |
| `digest_blast_radius` | string | *(none)* | Assessed blast radius levels that fire the digest offer, as a JSON list of LOW, MEDIUM, HIGH and CRITICAL; shipped default \["HIGH","CRITICAL"\]. Empty (default): unset. The docs/conventions/review-digest YAML files win over this option. |
| `digest_risk_paths` | string | *(none)* | Path globs that fire the digest offer when a changed path matches, as a JSON list of at most 64 globs of at most 256 characters each, e.g. \["db/migrations/*"\]. Empty (default): unset. The docs/conventions/review-digest YAML files win over this option. |
| `digest_opt_in_label` | string | *(none)* | The pull request label that fires the digest offer; shipped default explain-change. Empty (default): unset, so to turn the label trigger off, set opt_in_label: "" in a docs/conventions/review-digest YAML file. Those files win over this option. |
| `medium` | string | `"auto"` | Where /review:explain-change sends a digest page. auto (default): the shipped artifact default, which the publish gate keeps local for a non-public repository or a credential-shaped diff; terminal: no page; file: a local file; artifact: publish anyway; hosted: the shared page host. |
| `branding` | string | *(none)* | Palette, type and logo overrides for rendered HTML pages as one JSON object matching branding in docs/conventions/rendered-views.yaml. Empty (default): shipped look. Repository team and personal override files win; invalid values are reported and ignored. |

### How to set these

Set the options above for `review@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
