# Rewriting a plugin's skills

The order of work for bringing one plugin's skills to the [skill criteria](skill-criteria.md),
one plugin per pull request. The [rewrite protocol](skill-criteria.md#measurement) decides what
ships; this page says how to run it across a plugin. "Step N" below is the protocol's step N.

## Contents

- [Before you start](#before-you-start)
- [Order of work](#order-of-work)
- [Checks eval files trip](#checks-eval-files-trip)

## Before you start

This page runs `/skill-quality:check`, the `/evals:*` skills and `/docs-hygiene:compress` when the
`skill-quality`, `evals` and `docs-hygiene` plugins are enabled. When one is not, say which
step's check did not run and that enabling that plugin would run it; never report that step as
passed.

- Run `/evals:plugin-eval preflight <plugin>`. A case that grants `Bash`, `Write` or `Edit` needs a
  sandbox backend, and the skill names the route when this host has none or when the CLI refuses a
  repository with many linked worktrees.
- Each eval pass is a paid run. `/evals:plugin-eval` estimates every pass before it starts and
  stops at the configured ceiling; set the ceiling for the whole plugin, step 4's control passes
  included, before step 4, because a pass cut short by the ceiling is not comparable.
- Work on a branch from the default branch and open the pull request as a draft.
- Preregister step 4's negative control in the draft pull request body before the first paid run
  (step 2's smoke pass): each degraded copy, its model and the two detection thresholds. A control
  chosen after seeing scores can be picked to pass.

## Order of work

1. **Inventory.** List each skill, whether it is model-invoked, its outcome cases under
   `evals/`, and its probe file `probes/<skill>.json`. Run `/skill-quality:check <plugin root>` and
   keep the output as the before state.
2. **Cases (step 2).** A skill with no outcome case gets them from `/evals:design`, written by a
   fresh agent from the before contract. Prefix each case directory with a short tag for its
   skill. Shared fixtures go in `evals/fixtures/`; name each one in a scaffold, or in a seed script
   a scaffold runs. Then:
   - `/evals:validate` the suite, and calibrate each `llm` grader as `/evals:plugin-eval`
     "Calibrating a judge" says.
   - Run one smoke pass on the before version. Hand each failure to a fresh agent that classifies
     it as real, a grader defect, or a case defect. A grader fix must accept every reply that meets
     the case's expected outcome, proved on the observed replies and on a reply written to fail.
   - Freeze the suite: record a digest of the `evals/` tree, and change nothing in it after the
     first after-version run.
3. **Probes (step 3).** Keep the frozen set in `probes/<skill>.json`, checked with
   `/skill-quality:check measure-invocation`. Write the held-out set outside the repository. The
   rewriter's brief forbids reading any probe file, because a rewriter that can read probes tunes
   to them.
4. **Rewrite.** Apply the skill criteria. Keep each description's quoted trigger phrases until a
   held-out run on every target model shows they are not needed. A rule's stated reason can carry
   behavior, so cut a rationale only when a case covers the behavior it explains.
5. **Measure (step 4).** Copy the before and after plugins outside the repository and launch every
   pass together: each version on each target model, with and without the plugin, the same
   `--runs`, judge and threshold, and `--keep-temp`. For triggering, emit cases from the held-out
   probes with `/skill-quality:check measure-invocation` `emit-plugin-eval` and run them with
   the run line in the README it writes beside them. Write any exclusion rule (a case the harness cannot run, say) before reading a
   number, and apply it to both versions. Then, per suite and model:
   - `/evals:plugin-eval` must judge each result VALID.
   - Read its two-version noise report, after against before, at the protocol's margin.
   - For a `case drop`, restore the cut text and re-run that case against a fresh before control,
     launched together. When no restore closes the gap, the before text ships.

   Prove each suite can detect a loss with a negative control, since a suite whose cases score the
   same on a broken copy as on the before version would pass any cut. For each changed part, copy
   the before plugin and degrade only that part: for a body cut, delete the skill's procedure steps
   and keep its frontmatter; for a description cut, give it a generic description and keep its
   body. A whole-page deletion is proven with a sensitivity control instead: replace the page with
   a plausible but wrong version and keep every other file; every other cut keeps the negative
   control. Run the degraded copy on one target model, compared against a before run launched
   together with it. The suite detects a loss when the noise report calls a `case drop` or the mean case
   score falls by 0.15 or more (scores run 0 to 1). When it does neither, the part is unmeasurable.
   Merge each version's per-case result files into one file before the compare: the noise report
   calls no `case drop` when fewer than 3 cases are scored in both results. A guard that denies
   the degraded copy's commands makes its pass INVALID, so the control cannot read the cases where
   the loss is largest; degrade the guidance in a way that invites no denied command, or count the
   part unmeasurable. A degraded copy often searches its own plugin copy for the text it lost: pass
   `--own-copy-search-warns` to `/evals:plugin-eval`'s run-validity gate on the degraded side only,
   so that search warns instead of failing, and never on a before or after pass. The before run has
   no such denial, so a case whose degraded runs carry one cannot decide the control: the `case drop`
   or the 0.15 fall must hold with those cases left out, or the part is unmeasurable.
6. **Meaning diff (step 5).** Run `/docs-hygiene:compress compare` with two independent labelers
   and take the union of their losses, since one labeler can miss a loss the other catches.
7. **Decide (step 6).** Decide each skill's description and body separately. An unmeasurable part
   (step 4's negative control) ships its before text, whatever its own pass shows. Generic advice the
   owner approves removing is the one exception ([skill-criteria.md](skill-criteria.md), "Cutting
   text"). Put the
   per-skill decision table in the pull request body, with the numbers behind each row and each
   control's before and degraded scores.
8. **Ship (step 7).** Commit the skills, cases, fixtures and probe files, plus the plugin's version
   or changelog entry in the plugin's release mode. Run `/skill-quality:check <plugin root>` again
   and compare it with the before state.

## Checks eval files trip

- A file that starts with `#!`, fixtures included, must be committed executable:
  `git update-index --chmod=+x <file>`.
- Every file under `evals/fixtures/` must be named by a scaffold, or by a seed script a scaffold
  runs, or the orphaned-fixtures check fails it.
- Scaffolds and seed scripts pass ShellCheck with the rc file that the repository's lint uses.
- The spelling check reads grader regexes too: write `behav(?:ior|iour)`, not a truncated stem.
- A `file_exists` grader with `exists: false` fails on every run in which the skill runs git,
  because the harness counts git's own index files as created. Use must-not-call `Write` and `Edit`
  graders instead. Pointer: the `file_exists` row of the grader types table,
  <https://code.claude.com/docs/en/plugin-evals#grader-types>; basis: observed in kept traces at
  Claude Code 2.1.289. As of: 2026-10-07. Recheck trigger: that section or a release note changes
  how created files are counted.
- The eval sandbox denied a skill's read of its plugin config and its writes under `.claude/`, so
  a setup-style skill could not be measured there. Name such cases as unmeasured in the pull
  request rather than reading their scores. Pointer: the OS-level sandbox behavior at
  <https://code.claude.com/docs/en/plugin-evals#grant-tools>; basis: observed at Claude Code
  2.1.289. As of: 2026-10-07. Recheck trigger: that section or a release note changes eval sandbox
  permissions.
