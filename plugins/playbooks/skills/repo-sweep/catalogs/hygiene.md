# Playbook: hygiene

File order is run order. Phase headings group entries for display only. Arguments in angle
brackets are resolved per repo by `plan` before the step runs.

## Phase 1: code

### dead-code

- skill: code-tidying:audit-dead-code
- args: .
- applies-when: repo has source code
- checked: true

#### Notes

Authorize the candidate-count consent gate for the whole repo. Tag any `alive` notes it adds with
`remove-comments-ignore` so the residue-dissolve step keeps them.

### batch-simplify

- skill: code-tidying:batch-simplify
- args: repo docs in-place
- applies-when: repo has source code
- checked: true

### residue-dissolve

- skill: code-tidying:remove-comments
- args: .
- applies-when: repo has non-config source code with comments outside CI workflows and synced files
- checked: true

#### Notes

This step's args run the remove pass, which does not read audit rows. Run
`/code-tidying:remove-comments audit .` first for history narration and ticket back-references,
and fix its findings in the same step. When the `code-tidying` plugin is not enabled, the step
does not run: report it as not run and say once that the `code-tidying` plugin would run it. CI workflows stay excluded unless the operator lifts them
by hand, for example `remove-comments override .github/workflows/ci.yml`; the skill's Hard rules
section owns the exclusion and its lift channels. Findings on files synced from another repository
are fixed upstream, never in this sweep; filter them out before fixing.

### testing-audit

- skill: testing:audit
- args: .
- applies-when: repo has tests in JavaScript, TypeScript, Python, or C# <!-- portability-ok: R6 kept-adapter language applicability for testing:audit -->
- prime: false
- checked: true

### scan-todos

- skill: work-items:scan-todos
- args: .
- applies-when: repo has TODO, FIXME, HACK, or XXX markers in source
- checked: true

#### Notes

Resolve or delete each marker in place. Do not file work items to a tracker; list any marker that
needs tracked work in the step's `Scope decisions:` instead.

### tidy

- skill: code-tidying:tidy
- args: `<area>` | `<area1>`,`<area2>`,... | all
- applies-when: repo has source code or prose that at least one tidy focus area covers
- checked: false

#### Notes

`code-tidying:tidy` runs one focus area per invocation. When the sweep should tidy more than one focus area,
resolve `args` to a comma-separated focus area list or `all` (every focus area in the union of bundled and
`.claude/tidy-areas/*.md` names that applies to this repo, excluding the maintainer-only
`self-update` focus area). `next` invokes tidy once per focus area in that list inside this single step.
Present findings from every focus area together for review; one step commit covers all focus areas. Pass
`in-place` on every tidy invocation: it stays on the current branch, opens no branch or PR, and
leaves the changes staged for the step commit. Glob scope runs through tidy's `<glob>...` row.

Claim: tidy takes one focus area per call, its catalog is the union of `.claude/tidy-areas/*.md` and its
bundled focus areas, `self-update` is maintainer-only, and `in-place` is a flag on every invocation.
Basis: `code-tidying` 1.0.0 `skills/tidy/SKILL.md` (argument-hint, Action Router `<glob>...`,
`in-place`, and `self-update` rows). As of: 2026-11-25. Recheck: tidy accepts several focus areas in one
call, changes where it reads focus areas from, or renames `in-place`; prefer the focus area list tidy's own
`help` prints over this note when they differ.

## Phase 2: existence and copies

### derivability

- skill: docs-hygiene:audit-derivability
- args: sweep .
- applies-when: repo has tracked markdown
- checked: true
- fleet-audit: true

### provenance

- skill: attribution:audit
- args: audit
- applies-when: repo has tracked markdown
- checked: true

#### Notes

Runs before every prose rewriter so fingerprints stay intact. `audit` is the read-only action;
`sweep` is the fix pipeline and would apply fixes before the user reviews the findings. Apply the
approved findings with `attribution:audit fix <file>`, one file at a time when the per-file
closure record is wanted.

### codebase-health

- skill: codebase-health:audit
- args:
- applies-when: repo has docs or config that describe its code
- checked: true

#### Notes

The audit's `--fix` applies nothing: it suggests `/implementation:implement` and then
`/verification:confirm`, and tells the model not to invoke either. The bare audit stops at the
report, and the step applies the agreed fixes itself.

### glossary

- skill: domain-driven-design:ubiquitous-language
- args: audit
- applies-when: repo has a ubiquitous-language glossary
- checked: true

#### Notes

Read-only: tick `report-only <n>` or `no-findings`. Removals and merges go through
`/domain-driven-design:ubiquitous-language prune` after a yes, renames through `/docs-hygiene:rename-references`, each in its
own change, never in this step.

### adr-audit

- skill: architecture:adr
- args: audit
- applies-when: repo has an ADR folder
- checked: true

#### Notes

Read-only: tick `report-only <n>` or `no-findings`. Retirements go through
`/architecture:adr prune` in their own change, after a yes, never in this step.

### overengineering

- skill: overengineering:audit, overengineering:realign
- args: agent-instructions repo-hooks vcs-hooks ci-lanes gate-scripts satellite-workflows
- applies-when: repo has hooks, CI workflows, rules, or gate scripts
- checked: false

#### Notes

The args are the layers the repository owns. `agent-hooks` also walks user- and machine-scope
settings and every enabled plugin's hook manifest, and `branch-protection`, `forge-apps`, and
`external-integrations` live on the forge or an outside service, so this sweep could only record
them as delegated. Audit those four in a separate org- or machine-level pass.

### native-overlap

- skill: harness-ops:audit-native-overlap
- args:
- applies-when: repo ships Claude Code skills or agents
- checked: false

### harness-config

- skill: harness-config:audit
- args: --fix
- applies-when: repo has .claude/settings.json or .mcp.json
- checked: false

#### Notes

Project scope only. Drop findings on user-scope or managed settings.

## Phase 3: instruction content

### prompt-audit

- skill: claude-api
- args: prompt-audit
- applies-when: repo has agent-instruction files or prompt strings in code
- checked: true

#### Notes

Audit agent-instruction files only (CLAUDE.md, AGENTS.md, rules, skill and agent bodies, prompt
strings in code), never human-facing docs. Ask it to apply the accepted edits. Apply deletes and
rewrites only; moves belong to the instruction-placement step.

### audit-instructions

- skill: harness-config:audit-instructions
- args: all
- applies-when: repo has Claude Code instruction surfaces
- checked: true

#### Notes

Apply repo-scope delete and rewrite findings only; moves belong to the instruction-placement step.
List findings on `~/.claude` in the step report; a listed finding counts toward `report-only <n>`,
never `no-findings`. When the repository being swept is the dotfiles source that renders a
finding's target file, apply its delete or rewrite findings to that source file instead, never its
moves. Re-derive each edit against the source file's own content, since a template or a hand-edited
render differs from it, and list a finding that does not map cleanly onto the source instead. Skip
a `~/.claude` finding the source file already has as a repo-scope finding.

### harness-memory

- skill: harness-memory:audit
- args:
- applies-when: repo has CLAUDE.md, AGENTS.md, or .claude/rules
- checked: true

#### Notes

Run the audit, then `fix`. Apply deletes and rewrites only; skip C1 and C3 moves, which belong to
the instruction-placement step. C9 additions are in scope too: one line per missing build or test
command, verified against the repo's manifest or task runner. List findings on `~/.claude` and
auto-memory in the step report; a listed finding counts toward `report-only <n>`, never
`no-findings`. When the repository being swept is the dotfiles source that renders a finding's
target file, apply its deletes, rewrites and C9 additions to that source file instead, never its C1
or C3 moves. Re-derive each edit against the source file's own content, since a template or a
hand-edited render differs from it, and list a finding that does not map cleanly onto the source
instead. Skip a `~/.claude` finding the source file already has as a repo-scope finding.

### prompting-postures

- skill: harness-config:audit-prompting-postures
- args:
- applies-when: repo has Claude Code instruction components
- checked: false

#### Notes

Project scope only.

### mcp-tools

- skill: mcp-tools:audit
- args:
- applies-when: repo defines MCP servers
- checked: false

## Phase 4: structure

### audit-noise

- skill: docs-hygiene:audit-noise
- args:
- applies-when: repo has tracked markdown
- checked: true
- fleet-audit: true

#### Notes

Accept its offered repo-wide tracked run rather than passing `.`.

### extract-ssot

- skill: docs-hygiene:extract-ssot
- args: identify
- applies-when: repo has tracked markdown
- checked: true
- fleet-audit: true

#### Notes

Apply the identified clusters with `batch --commit-mode=none`, which makes no commits and leaves the
migrations in the working tree for the step commit.

### instruction-placement

- skill: instruction-placement:audit, instruction-placement:realign, instruction-placement:check
- args:
- applies-when: repo has CLAUDE.md, AGENTS.md, or .claude/rules
- checked: true

#### Notes

One step: audit, then realign, then check. Realign is user-only (its frontmatter sets
`disable-model-invocation: true`): run audit and check yourself, and leave realign to the user.

When the audit reported a finding the user decided, accepted or declined, ask the user to type
`/instruction-placement:realign` before check, so realign can offer the
`<home>/instruction-placement.yaml` suppression entry for each decline. When realign writes
that file, the change is the step commit even if every finding was declined. When there are no
findings, or the user did not run realign, the checklist done line and the `Playbook-Step` trailers
list only the skills that ran (audit and check), because `history.sh` reads each listed
`skill@version` as run.

Claim: `instruction-placement:realign` writes a declined finding to the tracked
`<home>/instruction-placement.yaml` (default home `docs/conventions`), on an explicit yes. Basis:
`instruction-placement` 1.10.0 `skills/realign/SKILL.md` (`Recording a
decline so it survives the checkout`). As of: 2026-11-22. Recheck: realign changes the decline write or the suppression
file path.

### progressive-disclosure

- skill: docs-hygiene:audit-progressive-disclosure
- args: `<instruction roots>`
- applies-when: repo has agent-instruction markdown
- checked: true
- fleet-audit: true

#### Notes

Pass the instruction roots (CLAUDE.md, AGENTS.md, .claude/, skill directories), not `.`.

### encapsulation

- skill: docs-hygiene:audit-encapsulation
- args: sweep
- applies-when: repo ships skills
- checked: true
- fleet-audit: true

### file-names

- skill: docs-naming:audit-file-names, docs-naming:realign-file-names
- args:
- applies-when: repo has a docs tree and a file-name casing rule
- checked: false

### coupling

- skill: coupling:reduce
- args:
- applies-when: repo has several modules or cross-linked docs
- checked: false

#### Override

Stay on the current branch. Do not create a branch or a pull request, and do not commit per reduction; leave all changes uncommitted, repo-sweep makes the step commit. Record route-step findings in the ledger; file tracker items only when the user approves.

## Phase 5: prose

### be-concise

- skill: writing:be-concise
- args: `<human-facing markdown files>` edit in place
- applies-when: repo has human-facing markdown such as READMEs or docs
- checked: true

#### Notes

Name each human-facing file explicitly. Never pass agent-instruction files.

### compress

- skill: docs-hygiene:compress
- args: audit `<markdown files>`
- applies-when: repo has prose markdown the be-concise step did not cover
- checked: false
- fleet-audit: true

#### Notes

Exclude always-loaded instruction files (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/**`, `**/SKILL.md`) from the file list.
Run only on files the be-concise step did not edit.
When no files remain, tick `not-applicable` during `next` instead of running the step.
The audit scan classifies each file; only COMPRESS-classified targets go on to compression.

Claim: `docs-hygiene:compress` has a read-only `audit` action that classifies each file SKIP,
COMPRESS, or UNCERTAIN, and compression of the COMPRESS targets is a separate, confirmed step.
Basis: `docs-hygiene` 0.23.16 `skills/compress/SKILL.md` (action table `audit [target]` row and the
audit-first step). As of: 2026-09-29. Recheck: compress renames or removes `audit`, changes its
classes, or lets `audit` write files; prefer the classes `audit` prints over this note when they
differ.

### ai-slop

- skill: ai-slop:audit
- args: audit .
- applies-when: repo has tracked markdown
- checked: true

#### Notes

Run the audit, then `fix` on the findings the user approves. `audit fix` chains both in one
invocation and would rewrite prose before the review.

Claim: ai-slop:audit `audit fix` chains audit then fix in one invocation while `audit` is
read-only and `fix` is an explicit separate action. Basis: `ai-slop` 0.11.4 `skills/audit/SKILL.md`
(Action Router `fix [target]` row and the `Does not fix on bare invocation` line). As of:
2026-09-29. Recheck: `audit` starts applying fixes, or `audit fix` stops chaining.

## Phase 6: checks

### lint

- skill: toolchain:lint
- args: all --fix
- applies-when: always
- prime: false
- checked: true

#### Notes

`--fix` runs only each ecosystem's format-only `fix-cmd`. After it, run `/toolchain:lint all` in
check mode so every ecosystem's `check-cmd` also covers the whole repository, and report its
failures. When the `toolchain` plugin is not enabled, run each ecosystem's own lint command
instead and say once that the `toolchain` plugin would run every ecosystem's lint through `/toolchain:lint`.

Claim: `toolchain:lint` with `--fix` runs only each ecosystem's format-only `fix-cmd`, check mode
runs `check-cmd`, and the `all` filter widens the file list to the whole repository. Basis:
`toolchain` 0.13.18 `skills/lint/SKILL.md` (Mode flags table, command-selection table, and the
`all` filter rule). As of: 2026-09-29. Recheck: `--fix` also runs `check-cmd`, the check-mode
default changes, or `all` stops widening the file list.

### skill-quality

- skill: skill-quality:check
- args: check
- applies-when: repo has skills
- prime: false
- checked: true

### evals-validate

- skill: evals:validate
- args: `<eval suite paths>`
- applies-when: repo has plugin eval suites
- prime: false
- checked: true

### verify

- skill: verification:confirm
- args:
- applies-when: always
- checked: true
