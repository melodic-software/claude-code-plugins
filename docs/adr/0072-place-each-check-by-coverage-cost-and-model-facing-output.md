# Place each check by coverage, measured cost and model-facing output

- Status: accepted
- Date: 2026-10-15
- Related: [guard defaults by measured precision](../plugin-philosophy.md#classifying-a-hook),
  ADR 0019
  (vendored shared code), [ADR 0048](0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md) (changelog
  fragments). The rubric, the registration contract and the duration budgets are in
  [`docs/contracts/check-placement/README.md`](../contracts/check-placement/README.md).

## Context

Every check plugin in this marketplace (formatters, linters, typos, actionlint) runs from a
per-edit `PostToolUse` row, and most report their findings to the model as `additionalContext` on
every matching edit while findings remain. Two problems follow:

- **Coverage.** A Claude Code hook sees only Claude Code's tool calls. A human, another agent, or a
  Bash write that bypasses Write and Edit commits without the check ever running.
- **Cost and noise.** Probes on Claude Code 2.1.300-2.1.301 with Sonnet 5.5 (2026-10-15) measured
  most real per-edit hooks at 40-180 ms on the reference host, and powershell-format at about 1 s
  per `.ps1` edit. A per-edit formatter on a partly formatted file broke 2-3 of 5 batched edits in
  every run and nearly doubled wall time, turns and context; the same formatter run once per batch
  from `PostToolBatch` broke none and cost about 0.7 s. In an open-ended task, an exit-2 per-edit
  lint finding led 2 of 2 runs to edit a line the user had not asked about.

A git `pre-commit` hook blocked every commit form probed (`git commit`, `git -C . commit`,
`git -c k=v commit`, `cd . && git commit`, `sh -c 'git commit'`) and passed its stderr straight
into the Bash result. A Claude Code `if: Bash(git commit *)` filter missed `git -C`, `git -c` and
`sh -c` forms.

Matt Pocock's guidance puts typecheck and tests in a pre-commit hook
([aihero.dev](https://www.aihero.dev/essential-ai-coding-feedback-loops-for-type-script-projects)).
This decision adopts that placement on the probe evidence above, not on his authority: his
"slows, fills context, distracts" wording was not found at his own sources, and Anthropic's own
docs show per-edit lint and test hooks as well.

## Decision

1. **Placement by rubric.** Each check runs where the rubric in
   [check-placement](../contracts/check-placement/README.md#the-rubric) puts it: a Claude Code
   hook to act before a tool call or change files in session; a git hook to cover every author;
   `pre-commit` within the commit budget, `pre-push` up to 60 s, CI beyond. Report-only findings
   never reach the model per edit. Each report-only check runs in exactly one local place
   (formatters excepted; the spelling pilot left the end-of-turn check opt-in, off by default)
   and CI re-runs it on the change only; CI never skips a check because a
   hook passed; the twice-daily full-tree CI run stays.
2. **Formatters** rewrite once per batch in session from `PostToolBatch`, with no model-facing
   output, while the median per fire stays at or under 1 s, and again at `pre-commit`, rewriting
   and re-staging. A slower formatter runs at `pre-commit` only.
3. **Durations live in the convention**, one row per hook with the host that measured it. Other
   hosts re-measure; CI enforces counts ([hook-budget](../contracts/hook-budget/README.md)), not
   durations.
4. **One skip, defined once.** `git -c checks.skipmissing=<tool>[,<tool>]`, honored only for a tool
   the check finds absent and printed on stderr. An agent commit with a missing tool fails with the
   install command; a human commit gets a one-line notice. Both rely on CI re-running the check.

### The registration contract

Each check plugin ships `git-hooks/entries.json` (entry name, event, script, tools, whether it
rewrites) and its check scripts. Its setup gains `apply install-git-hooks [scope=local|shared]`,
and `check` runs `verify`. One installer, `lib/git-hooks/install.mjs`, vendored per ADR 0019,
implements a `HookManager` port (`detect`, `list`, `plan`, `copy`, `decline`) with lefthook, husky
and plain adapters, and `lib/git-hooks/check-lib.sh` gives every check script the same inputs:
staged files or the push range, changed-line ranges, the skip key, and agent detection. Installed
copies live in the repository, not the plugin cache: git hooks run outside Claude Code, and a
committed entry cannot name a versioned per-user cache path. Plain shared hooks are a committed
`.githooks/`, activated per clone with `git config core.hooksPath .githooks`; for teams with
non-Claude authors the convention recommends lefthook or husky. The convention's
[registration contract](../contracts/check-placement/README.md#the-registration-contract) holds
the manifest schema, the runtime contract and the port.

### The content-hash stamp

Line 2 of every installed copy is `# <plugin> <name> sha256:<hex>`, the hash of the source script
plus the check lib. `verify` compares it with the current source (stale) and with the copy's own
body (modified locally), and reports missing and declined entries; the SessionStart drift line runs
inside each plugin's existing `prerequisites.mjs probe` row. A plugin-version stamp was rejected:
this repository releases several times a day, so most version-drift notices would be false, and at
shared scope each rerun would add a commit to every consumer repository.

### The D1 split

Scripts only detect, list, diff, render snippets, verify, and write files the plugin owns outright:
copied check scripts, the plain dispatcher and its entries, and the `git config --local` decline
key. Every step that needs judgment returns to the setup agent as data, and the agent applies it:
edits to user-owned hook-manager config, a foreign hook, a manager conflict, scope in an attended
run, local-to-shared migration, which install command to run, and acting on drift.

## Alternatives considered

- **Keep per-edit hooks and tune them.** Rejected: they cover only Claude Code's own tool calls,
  and the probes measured broken batched edits and off-task fixes from per-edit output.
- **A Claude Code `if: Bash(git commit *)` gate in place of a git hook.** Rejected: the `if` filter
  missed `git -C`, `git -c` and `sh -c` commit forms, and each global git option would need its own
  pattern; it still covers no human or non-Claude author.
- **An environment-variable skip.** Rejected: any process inherits it, so one exported variable
  silently disables checks for every later commit. A `git -c` key applies to one command, is
  visible in the command line, and is honored only for a tool the check finds absent.
- **Agent-followed install recipes per plugin** (guardrails' current shape). Rejected: a SessionStart
  hook cannot run a recipe, so drift detection needs a script anyway; a recipe has no unit test; and
  the recipe repeats in every plugin.
- **git config-defined hooks (`hook.<name>.*`).** Not adopted: git 2.53.0 ignored a configured
  pre-commit entry in a probe. Recheck when the consumer git floor reaches the release that
  introduced them.

## Consequences

- Check plugins replace their per-edit report rows with git-hook entries, after a measured
  spelling pilot; formatters move to one `PostToolBatch` row per plugin or to `pre-commit` only.
- Consumer repositories gain installed hook copies: local scope under the git hooks directory or
  `lefthook-local.yml`, shared scope under a committed `.githooks/`.
- A consumer without a CI job that re-runs a check should not use the skip, since nothing then
  backs it up; setup's agent says so per entry.
- Consumer-facing audit skills stop recommending per-edit report-only hooks and flag existing ones
  with the rubric's placement.

Recheck when a Claude Code release changes `PostToolBatch`, the "hook modified `<file>`" note, `if`
matching, or hook `ask` handling in auto mode.

Recheck the rubric's rule 4 (report-only findings never reach the model per edit;
[check-placement](../contracts/check-placement/README.md#the-rubric)) when sessions move off Sonnet
5.5: its evidence is the Sonnet 5.5 probes in Context and the spelling pilot, which also ran on
Sonnet ([2026-10-25 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6402548080)).

## Addendum (2026-11-22): 3 s git-hook budgets and a pre-PR check

Owner decision. This replaces Decision item 1's "`pre-push` up to 60 s":

- **Budgets.** `pre-commit` gets 3 s, measured on a 10-file commit, and `pre-push` gets 3 s. Basis:
  a course instructor's guidance to keep git hooks to about three seconds and leave slow checks
  to CI, and the measured timings: the 11 shipped `pre-commit`
  entries took 1.91 s on 10 files, and `pre-push-content` took 0.17 s.
- **Over budget.** A check over its hook's budget runs in the pre-PR check or in CI, never in a
  git hook.
- **Pre-push keeps one entry:** guardrails `pre-push-content`, the secrets and machine-path scan
  of the pushed commits. It is the only check whose failure cannot be undone once the commits
  reach a public repository.
- **The pre-PR check.** `/source-control:pull-request` runs one quick check of the changed files
  once per head before the pull request opens: the repository's affected-files check without its
  test suites, plus guardrails `reference-verify` and bash-format `lint-full` where the
  repository has them. Both left `pre-push` for it and also run in CI over the whole pull
  request. CI runs the test suites.

## Addendum (2026-11-24): a changelog-fragment entry in pre-push

Owner decision
(retired `melodic-software/architecture` `docs/owner-decisions.md` L412).
This replaces the 2026-11-22 addendum's "Pre-push keeps one entry":

- **Second entry.** This repository's `lefthook.yml` adds `branch-checks`
  (`scripts/pre-push-branch-checks.sh`): `check-changelog-fragments.sh --check` and
  `--check-required` against the remote's default branch, for a pushed branch whose tip is HEAD.
  On 2026-11-24 missing or malformed fragments caused 406 of the 962 PR-minutes that Check Plugins
  and Check Catalog spent red, all on causes these two gates catch.
- **Budget unchanged.** The entry stays under the 3 s `pre-push` budget; its time is checked by
  the hook budget gate (`scripts/check-git-hook-time-budget.sh`).
  The rest of the affected-files check (about 7.6 s plus 0.25 s per changed file, measured on 29
  red heads) stays in the pre-PR check and CI. A further gate joins `pre-push` only when it runs
  in 3 s.
- **Over budget: optimize first, then move**
  (retired `melodic-software/architecture` `docs/owner-decisions.md` L413).
  When the hook budget gate trips, the first response is an optimization item for the slow check.
  The check leaves the hook for CI only when it cannot be brought under 3 s. One over-run on an
  unusually large change is a signal to look at, not by itself a removal. The check that grows
  with the repository is `validate-plugin-contracts.mjs`.
- **Seven whole-branch checks**
  (retired `melodic-software/architecture` `docs/owner-decisions.md` L413).
  After the fragment checks the same job runs, in parallel against the same base, the four
  changelog-parity modes, `sync-plugin-options-docs.py --check`, `validate-plugin-contracts.mjs`
  (a warning fails), and the marketplace, catalog and cheat-sheet generators in `--check` mode.
  They read the working tree, so a dirty tree leaves them to CI. On native Windows (MINGW, MSYS,
  Cygwin) only the fragment checks run until the job is timed there.

## Addendum (2026-11-24): CI times the git hooks

Owner decision. For git hooks only, this amends Decision item 3's "CI enforces counts, not
durations": CI installs every hook tool and times every shipped `pre-commit` entry on a
10-file staged fixture and every `pre-push` entry on a shared clone of the real checkout, one
fixture commit past HEAD pushed as a new branch: pre-push cost grows with the repository, which
the clone keeps, and the fixed one-commit range keeps a large pull request's own diff out of the
timing (`scripts/check-git-hook-time-budget.sh`).
A piped group counts as one unit. It runs when a change touches a hook config or a script an
entry calls, or adds or removes a plugin, and on the scheduled full run of main, so growth
alone can trip it. Each run times four reference parts that run no hook code and do not
grow with the repository: a pwsh start compiling a one-line type with Add-Type, bare starts
of python3, node, bash and git, a fixed git and node file part, and one short process
spawn. Each hook's budget is 3 s x its reference ratio: each part's time / its time on the
desk that set the budget (Linux on WSL2, 2026-11-24; under Windows Git Bash, a Windows 11
desk, 2026-12-03), weighted by the share of that hook's
time the same kind of work takes. The Windows desk keeps Windows' costlier process starts from
widening the budget. An informational `windows-2025` job in `pr-test-platforms.yml` times the
hooks there too and becomes required once both hooks pass on Windows. Required once: #20945.
pre-commit is about a quarter pwsh; pre-push runs none
and is mostly short process spawns, so one reference cannot track both. A slower runner therefore does not flake; each run also prints the hooks'
own ratio to that desk, and CI warns when the two ratios differ by more than 30%. It fails a
hook over that budget, an entry whose tool is missing, and a pre-push entry that skips a check
or exits non-zero. A local run skips a missing tool (item 4's skip). Nothing kills a hook at
run time, except the `branch-checks` deadline in the 2026-11-28 addendum below.

**Over or near budget** (near: within 10% of it, a judgment threshold). In order: measure it on
the fixture; confirm every entry reads only the staged files (`pre-commit`) or the pushed range
(`pre-push`), never the whole tree; optimize it (fewer process starts, one tool run instead of
two); only if it still risks the budget, move the check to CI and remove it from the hook.

## Addendum (2026-11-28): a run-time deadline for the branch checks

Owner decision, given 2026-11-28 at about 23:40 UTC in the optimization session in reply to
the recommended option (a): "go w/ recommendations". This amends the 2026-11-24 addenda's
"Budget unchanged" and "Nothing kills a hook at run time" for `branch-checks` only:

- **Optimize first.** `check-changelog-fragments.sh --check` reads every fragment in one awk
  pass (548 process starts to 6 on 135 fragments), and `validate-plugin-contracts.mjs` indexes
  the plugin file list by directory once.
- **Deadline.** The whole-branch checks share one deadline that starts with the hook, 3 s
  (`hook_budget_ms` in `scripts/pre-push-branch-checks.sh`). A check still running at it is
  killed with its process group and reported as left to CI (over the 3 s hook budget), the same
  way a check whose tool is missing is left to CI; CI runs every one of these checks anyway. A
  check that finished with a failure still blocks the push.
- **Fragment checks stay outside the deadline.** They run first and still block, as the
  2026-11-24 addendum places them.
- **CI raises the deadline.** The hook budget gate sets `PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS` to
  its scaled budget, so a slower runner still times every check and fails only past that budget.
- **Evidence.** The job costs 2.0 to 2.4 CPU-s over 297 process starts, so its wall time follows
  the CPU share it gets: under `systemd-run --user --scope -p CPUQuota=` it took 8,216 ms at 25%
  and 24,607 ms at 10%, matching real pushes of 24,870 ms and 21,202 ms (16 pushes over budget on
  2026-11-28). With the cuts and the deadline, base against head: 7,911 ms to 3,265 ms at 25%
  and 19,981 ms to 4,069 ms at 10%, where the fragment checks alone took 3,028 ms.

## Addendum (2026-12-03): the push budget is a fixed 3 s

This amends the 2026-11-28 addendum's "Deadline" for `branch-checks`
([issue #20780](https://github.com/melodic-software/claude-code-plugins/issues/20780)):

- **Fixed budget.** The push-time warning and the deadline are both 3000 ms on every host, and
  the push times no host reference. The owner's rule of 2026-12-03 is "pre push hooks should be
  rare, and if we do have them, they need to be under 3 seconds (MAX)". A budget scaled by the
  host was capped at 3 s, so scaling could only shrink it, which on a fast host left checks to CI
  sooner for no gain. Timing the reference ran before the deadline's watchdog with no bound, so a
  push that re-timed it could pass 3 s on its own (a measured re-timing push took 1,998 ms
  against its 1,980 ms scaled budget).
- **The timing test scales only itself.** `scripts/pre-push-timing.test.sh` times the reference
  workload in `scripts/lib/host-reference.sh` to size its own expected time, so a slower host is
  not held to the desk host's numbers. Where it checks the hook's deadline, it reads the time the
  hook reports from its own start and allows 3 s plus the whole-branch time the hook reports when
  its checks are stopped at once, the cost of starting and stopping them. Windows runs no
  deadline and only the fragment checks, so on a slower Windows host the time the hook reports
  must itself be within 3 s.
- **A push that runs no check prints no warning.** A push from a dirty tree or on Windows runs
  no deadline and warns past 3 s.
- **An override replaces it.** `PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS`, which the hook budget gate
  sets to its own scaled budget, sets both the warning threshold and the deadline.

## Addendum (2026-12-03): formatters run per matching edit

This amends Decision 2 ([issue #20551](https://github.com/melodic-software/claude-code-plugins/issues/20551),
owner decision): bash-format, go-format, javascript-format, markdown-format and python-format run
from `PostToolUse` handlers on `Write|Edit`, one per tool and extension, each gated by an `if` such
as `Edit(//**/*.py)`; eol-normalizer runs from one `PostToolUse` row on exactly
`Write|Edit|MultiEdit`, since its file set is every file.

- **Why.** `PostToolBatch` takes no matcher, and an `if` there disables the hook, so each row
  started `node` on every tool batch, reads included: 132 to 206 ms per row on a Windows host,
  six rows per batch. Claude Code evaluates a handler's matcher and `if` before starting it, so
  now a `Read`, `Grep`, `Glob` or `Bash` call, or an edit of another file type, starts no
  formatter process, and a matching edit starts at most one per plugin.
- **Same file set for one edit.** The `//**/` anchor matches the file at any path on any drive,
  as the scripts' own path filters do. In a hook `if`, an `Edit(...)` rule matches only Edit calls
  and a `Write(...)` rule only Write calls, each at absolute paths outside the working directory
  under the root-anchored recursive glob (probe on Claude Code 2.1.285, Windows, recorded in
  [the guardrails README](../../plugins/guardrails/README.md)), hence two handlers per extension. `if` cannot name `MultiEdit`, so the five per-type
  formatters no longer see it; eol-normalizer's matcher still does.
- **Cost accepted.** The Context's probe found a per-edit formatter broke 2 to 3 of 5 batched
  edits to one partly formatted file, because a rewrite landed between sibling edits. That risk
  returns for parallel edits to one file of a formatted type. A batch that edits several files
  also runs the formatter once per file: markdown-format's rewrite measured 0.45 s median per
  fire, and a batch of several Markdown edits pays it once per file.
- **Recheck** when `PostToolBatch` gains a matcher or `if`, or a batch of edits to one formatted
  file is seen failing on `old_string` after a rewrite.

## Addendum (2026-12-04): every change size, and one exempt scan

Owner decisions recorded on
[issue #20945](https://github.com/melodic-software/claude-code-plugins/issues/20945). This
amends the 2026-11-22 addendum's "Budgets" and "Over budget":

- **A ceiling for every size.** "Git pre-commit hooks: 3-second max", proven "with a variety of
  large file sizes" ([comment](https://github.com/melodic-software/claude-code-plugins/issues/20945#issuecomment-7393906786)).
  The hook budget gate (`scripts/check-git-hook-time-budget.sh`) runs each hook at 120, 2,000 and
  10,000 lines per file of a 10-file change and fails a hook over budget at any of them.
- **Over budget moves to CI here.** A pre-commit job that does not fit leaves the local hook
  through the root `lefthook.yml` `exclude_tags`, and `scripts/check-excluded-hook-jobs.sh` runs
  every excluded job in CI on each pull request's diff. Pre-push `branch-checks` does not fit
  beside the content scan on Windows only, so there it leaves every check to Check Plugins and
  Check Catalog; elsewhere it runs them.
- **One exemption, at the largest size only.** The guardrails content scan (secrets and
  machine-specific paths, pre-commit and pre-push) stays in the hook even past 3 s on very large
  changes: at the gate's largest size it runs outside the hook's total
  (`scripts/git-hook-budget-exempt.txt`), and at every smaller size it counts toward it: a leaked secret cannot be taken back once pushed, and a
  faster secret scanner alone does not fit, since the scan's largest costs are the changed-line
  work its machine-path checks share ([comment](https://github.com/melodic-software/claude-code-plugins/issues/20945#issuecomment-7398359436)).
  [Issue #20992](https://github.com/melodic-software/claude-code-plugins/issues/20992) moves both
  checks to one gitleaks pass and ends the exemption.

## Addendum (2026-12-13): the contract validator leaves pre-push

This applies the 2026-11-24 changelog-fragment addendum's "Over budget: optimize first, then
move" to `branch-checks`, and amends its "Seven whole-branch checks":

- **Optimized.** `check-changelog-fragments.sh --check` reads the em-dash list only for a
  fragment that has an em dash; it matched every fragment against every glob in the list (median
  390 ms to 95 ms). The changelog order scan skips lines that open no fence, `##` heading or
  comment and computes each version's sort key once, and `branch-checks` runs it beside the other
  three parity modes instead of after them.
- **Moved.** `validate-plugin-contracts.mjs` leaves `branch-checks`, already optimized by the
  2026-11-28 addendum. On one CPU's share (`CPUQuota=100%`) it alone took 1.8 to 2.6 s (1.7 to
  2.6 CPU-s), leaving too little of the 3 s for the rest of the hook, which takes 1,420 ms there;
  on a loaded host (load average 28 to 54 on 32 cores) it took 3.05 to 3.5 s, so the deadline
  stopped it on most pushes there while every push still paid for it. Check Catalog runs it with
  the base ref set on every pull request out of draft, and a warning fails there too
  (`scripts/validate-plugins.sh`); a contract error pushed to a draft now surfaces when the pull
  request is marked ready. The whole-branch checks are now the changelog-parity modes,
  `sync-plugin-options-docs.py --check`, and the marketplace, catalog and cheat-sheet generators.
- **Evidence.** One changed skill line with its fragment, the hook run at both commits
  interleaved, nothing pushed (WSL2, 2026-12-13): medians 3,020 ms to 1,420 ms under
  `systemd-run --user --scope -p CPUQuota=100%`, where the old hook left a check to CI on 4 of 7
  runs and the new one on none; 1,530 ms to 830 ms at load average 13, with CPU time 3,030 ms
  to 1,460 ms. At `CPUQuota=50%` the parity job still reaches the deadline and is left to CI.

## Addendum (2026-12-14): the gate judges jobs other repositories run

This adds to the 2026-12-04 addendum's "Over budget moves to CI here"; the 3 s hook total stays the
rule for every repository. `exclude_tags` in this repository's `lefthook.yml` takes a job out of
this repository's hook only: every repository that pulls `lefthook-remote.yml` still runs it, and
the gate timed it without judging it.

- **Judged on its own.** A plugin job excluded here fails the hook budget gate when it alone takes
  longer than its hook's scaled 3 s budget, at every size the gate runs. A job over it once is timed
  again after the others and fails when over both times, or when it exits non-zero the second time:
  one Windows job measured 79%, 83% and 103% of its budget in three CI runs of the same code.
- **A floor, not the total.** The gate does not yet hold the sum of those jobs to 3 s, so a
  repository whose commit stages several file types can still go over with every job passing here.
- **Formatting rules on.** This repository has no PSScriptAnalyzer settings, so the fixture timed the
  PowerShell formatter with every rule off. It now turns on common formatting rules.
- **Known overruns are listed.** `scripts/git-hook-over-budget.txt` names each job known to run over
  or within 15% of its budget, its platform and the size it starts at; the gate still judges it at
  smaller sizes. Shell lint cannot move to CI for every consumer: not every one lints shell there.

## Addendum (2026-12-14): the branch checks stop at 1.5 s

This amends the 2026-12-03 "Fixed budget", which set the push-time warning and the deadline both to
3000 ms. Guardrails `pre-push-content` runs after `branch-checks`, so a `branch-checks` that used its
whole 3 s left no time for the scan and the push went over.

- **Deadline.** The whole-branch checks stop 1500 ms after the hook starts, on every host. That is
  the 3 s less the scan's 1,440 ms p90 below and the time to stop the checks. A stopped check is still
  named as left to CI, where Check Plugins and Check Catalog run it once the pull request is out of
  draft.
- **Warning.** It stays at 3000 ms, the hook's budget, so only the git reads and fragment checks, which
  run outside the deadline, can reach it. `PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS` still sets both.
- **Evidence.** lefthook's own times for 146 real pushes from one host over three days (WSL2, 32
  CPUs, 2026-12-11 to 2026-12-14): p50 and p90 were 1,630 and 3,110 ms for `branch-checks`, 370 and
  1,440 ms for the scan, 2,020 and 4,180 ms together; 52 pushes took over 3 s. With each push's
  `branch-checks` cut at 1500 ms, 15 of them would still be over 3 s, from the scan or the fragment
  checks alone. A 2000 ms deadline would leave 21 over and 2500 ms would leave 41.
- **Cost.** 76 of those 146 pushes ran `branch-checks` past 1500 ms, so about half the pushes from a
  host that busy leave at least one check to CI.
- **The gate runs the checks.** The hook budget gate's push fixture changed no path that turns a
  whole-branch check on, so the gate timed `branch-checks` with every check skipped (49 to 83 ms in
  CI) and could not see one grow. Its fixture commit now also adds a blank line to
  `scripts/pre-push-branch-checks.sh`, which turns on all five, and the gate sets the deadline to
  the hook's own 1500 ms default times its push reference ratio. A check that would be stopped on a
  push, in any of the gate's runs, prints that it is left to CI, which fails the gate in CI. The
  gate's push total now includes the checks; on Windows the hook runs none of them, so only the
  Linux gate gains this.
