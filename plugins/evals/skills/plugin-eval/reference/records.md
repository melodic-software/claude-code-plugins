# Basis behind the hub's dated records

Each hub rule that rests on an upstream specific carries its pointer, as-of date and recheck
trigger in `SKILL.md`. This file holds the observations behind them, for a human reader deciding
whether a recheck trigger has fired. When a trigger fires: re-read the pointer, re-run what the
row names, refresh the hub rule and this row with the outcome, and record a drift outcome in this
plugin's CHANGELOG.

## Contents

- [Version floor](#version-floor)
- [Sandbox and credential store](#sandbox-and-credential-store)
- [Worktrees](#worktrees)
- [Command flags](#command-flags)
- [Spoke reach](#spoke-reach)
- [Ceiling, trust and report behavior](#ceiling-trust-and-report-behavior)
- [Cost anchors](#cost-anchors)
- [Timing anchors](#timing-anchors)

## Version floor

`claude plugin eval --help` on the floor release (2.1.269) plus the troubleshooting section of
<https://code.claude.com/docs/en/plugin-evals>, verified 2026-09-12. Recheck: re-run `--help` and
re-read the page.

## Sandbox and credential store

- Bash sandbox: the plugin-evals platform notes, verified 2026-09-12, and
  [Set up Linux and WSL2](https://code.claude.com/docs/en/sandbox-setup#set-up-linux-and-wsl2),
  fetched 2026-10-04. Recheck: re-derive the hub's backend table from that section.
- Docker credential store: the refusal hit all 60 runs of one pass at Claude Code 2.1.289 under
  WSL2, observed 2026-10-04. Docker Desktop's WSL integration links `contexts` and `features.json`
  into `/mnt/c`. The `~/.docker/bin` exemption on macOS is from the 2.1.293 changelog entry. Docs
  lag: neither the plugin-evals page nor the sandboxing page covers the refusal as of 2026-10-10.
  The refusal on 2.1.316 under WSL2, 2026-11-01, is recorded on
  [#8378](https://github.com/melodic-software/claude-code-plugins/issues/8378): it names the link
  under `contexts` in the store under `$HOME`. Recheck: re-run one `Bash`-granting case on a host
  with such a link after a release note touches sandbox credential exclusion.
- Link swap (`scripts/docker-links.py`): it swaps every link the preflight's `find` lists, and the
  store itself when that is a link, rather than only the links the CLI is thought to check, since
  which names the CLI exempts was read from one 2.1.314 binary and failed independent
  verification. Pointer: <https://code.claude.com/docs/en/changelog>, the release notes on sandbox
  credential exclusion. As of 2026-10-30. Recheck: a docs page documents the check or its exempt
  names, or a release note touches them. The fixture suite (`test_docker_links.py`) proves the
  swap and restore on a temporary `HOME`. Host run on 2.1.316 under WSL2, 2026-11-01, against
  Docker Desktop's own `~/.docker`: one `Bash`-granting case scored 1/1 with Bash returning no
  error, both links (`contexts`, `features.json`) listed the same before and after, and no
  manifest was left. `features.json` was a dangling link, which the swap removed and restored
  ([#8378](https://github.com/melodic-software/claude-code-plugins/issues/8378)).

- Read-only run root under `/tmp` with `--allow-tools Bash`: on Claude Code 2.1.316, Linux/WSL2,
  a run whose sandbox sat under the default `/tmp` saw the scratch repo's `.git` as read-only
  (`git merge` failed on `.git/ORIG_HEAD.lock`, "Read-only file system"), and the shell's
  cwd-tracking write into the session tmp failed, so a Bash call could report exit 1 though its
  command succeeded. Runs on 2.1.310 and 2.1.314 showed the same signature (`git fetch` failed on
  `.git/FETCH_HEAD`); their `TMPDIR` was not recorded. The kept
  run's `config/settings.json` names the cause: `sandbox.filesystem.allowWrite` lists the run's
  `home` and `tmp` directories, and `denyWrite` lists `//tmp`, which covers both and wins, so the
  whole root, workspace included, is read-only (the workspace part is inferred from the settings,
  not observed). The same two source-control pull-request-ready cases, run with `TMPDIR` outside
  `/tmp`, showed no read-only write and both reached `gh pr ready`. Why 2.1.302 completed a merge
  on 2026-10-18 is unknown. Evidence, 2026-11-01, 2.1.316:
  [#12070](https://github.com/melodic-software/claude-code-plugins/issues/12070); earlier runs:
  [#6997](https://github.com/melodic-software/claude-code-plugins/issues/6997). Recheck: a release
  note touching `plugin eval` sandbox paths or `TMPDIR`.

- Read-only workspace under a `/tmp` or `/var/tmp` `TMPDIR`: on Claude Code 2.1.316 on a WSL2 host,
  a positive control (Sonnet, `--allow-tools Bash`, one run, a `file_exists` grader on a file Bash
  creates) changed only `TMPDIR`. With the default `/tmp` or one under `/var/tmp`, Bash could not
  write the workspace or `TMPDIR` (`touch: cannot touch './made-by-bash': Read-only file system`);
  under the home directory or `/run/user/<uid>` the write worked. A scan of every kept trace on that
  host agreed: Bash writes succeeded in 396 runs rooted under home or `/run/user/<uid>` and failed
  in all 7 rooted under `/tmp` or `/var/tmp`. The same unwritable tmp fails a skill's pre-computed
  (``!`command` ``) line, whose shell writes a cwd-tracking file there: a case prompting
  `/bangrepro:hi` for a skill holding ``!`echo precomputed-ok` `` ended at 0 turns, its trace's user
  turn carrying a `local-command-stderr` reading `Shell command failed for pattern`. A Skill-tool
  prompt for the same skill looked like a workaround but passed falsely: Bash was not granted, and
  the grader matched the pattern quoted in the denial text. The upstream page says writes are
  confined to the run's workspace
  ([plugin-evals, Grant tools](https://code.claude.com/docs/en/plugin-evals#grant-tools)).
  Not checked: a non-WSL Linux host or the CI runners. Evidence:
  [#12422](https://github.com/melodic-software/claude-code-plugins/issues/12422), found while
  running [#12151](https://github.com/melodic-software/claude-code-plugins/issues/12151).
  Recheck: a release note touching `plugin eval` sandbox paths or `TMPDIR`; then rerun the positive
  control with a `/tmp` `TMPDIR`, and when its write works, drop the SKILL.md gotcha.

- GitHub Actions: with `TMPDIR` moved out of `/tmp`
  ([PR 12643](https://github.com/melodic-software/claude-code-plugins/pull/12643)), a `Bash,Write`
  case scored 1.00 in one run with `env-scrub` on, its graders matching a `git merge` call and the
  file that merge brings in ([run](https://github.com/melodic-software/claude-code-plugins/actions/runs/41706844559)).
  The earlier pass, also `env-scrub` on, logged only sandbox refusals under `/tmp`
  ([record](https://github.com/melodic-software/claude-code-plugins/issues/6649#issuecomment-6589725145)).
  As of 2026-11-04. Recheck: when the recheck trigger of the hub's GitHub Actions row fires.

## Worktrees

- The Bash guard's `eval` refusal: `claude plugin eval --help` refused from a worktree-isolated
  subagent on Claude Code 2.1.296, Linux/WSL2, verified 2026-10-13 (#5696), with the message `this
  command runs a string through eval, which can't be verified to stay inside the worktree`. The
  user's own `!` command was refused on Claude Code 2.1.285, Linux/WSL2, verified 2026-10-01; that
  refusal no longer reproduces on 2.1.347 (see below). Upstream: anthropics/claude-code#88312,
  anthropics/claude-code#90377.
- Session shapes, headless `claude -p --permission-mode auto` probes with an `echo ok` control
  each, Claude Code 2.1.301, Linux/WSL2, 2026-10-16:
  - Allowed: a normal session whose working directory is a `git worktree add` worktree; the same
    session after `ExitWorktree` with `keep`.
  - Refused, same message: `claude -p --worktree`; a session after `EnterWorktree`; a subagent
    spawned with no `isolation` from a `--worktree` session, with an absolute target (the message
    names the parent's worktree).
  - Allowed in every shape: the static validator, `validate-cases.py <absolute eval dir>`.
  - Not probed: whether `ExitWorktree` lifts isolation in a `--worktree` session.
  - A peer isolated session also had routine Bash refused for the bare word (`grep -i eval`).
  Recheck: re-run `claude plugin eval --help` in a `--worktree` session and in a normal session
  started in a worktree.
- Recheck on Claude Code 2.1.316, Linux/WSL2, 2026-10-31 (#5696), same probe shape: `claude -p
  --worktree` still refused, same message; a normal session in a `git worktree add` worktree
  allowed.
- Recheck on Claude Code 2.1.318, Linux/WSL2, 2026-11-04 (#5696), same probe shape: `claude -p
  --worktree` still refused, same message; a normal session in a `git worktree add` worktree
  allowed.
- Recheck on Claude Code 2.1.347, Linux/WSL2, 2026-12-16 (#21088):
  - User `!` commands in an interactive `claude --worktree` TUI session (`!echo ok`,
    `!ls tests/eval`, `!claude plugin eval --help`, `!echo eval | grep -i eval`) all ran without
    refusal, so the 2.1.285 `!` refusal no longer reproduces on 2.1.347.
  - Upstream docs now cover worktree isolation refusals at
    [Command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks)
    (see also [2.1.337](https://code.claude.com/docs/en/changelog#2-1-337) and
    [2.1.345](https://code.claude.com/docs/en/changelog#2-1-345)).
  - The headless `claude -p --worktree --permission-mode auto` Bash-tool probe was not completed on
    2.1.347 because the host subscription had hit its weekly usage limit. The hub's `Worktree
    isolation` refusal routes remain active both for users on older releases and until a headless
    Bash-tool probe re-tests `claude plugin eval --help`. Recheck: re-run the headless
    `claude -p --worktree` probe (`echo ok` control plus `claude plugin eval --help`) once quota
    resets, or when a release note touches worktree isolation.
- The CLI's linked-worktree refusal (`registers more linked worktrees than can be screened`):
  observed on Claude Code 2.1.289, Linux/WSL2, 2026-10-04. Recheck: re-run on a plugin in a
  repository with many linked worktrees.

## Command flags

`claude plugin eval --help` plus <https://code.claude.com/docs/en/plugin-evals>, verified
2026-09-12, with the argument order and trust behavior reproduced against this repository's suite.
For the current `--judge-model` and `--threshold` defaults and the `-j/--concurrency` range, read
`claude plugin eval --help` or the command options table at
<https://code.claude.com/docs/en/plugin-evals#command-options>. Recheck: re-run `--help` when a
release note touches the flag set.

## Spoke reach

Kept traces (`--keep-temp`):

- 2.1.270: six with-arm runs of this plugin's suite, every spoke `Read` denied with `File is in a
  directory that is denied by your permission settings`, verified 2026-09-13.
- 2.1.287 under `--runs 2`: all three spoke `Read` calls in six with-arm runs denied with that
  text and listed in each trace's `permission_denials`, verified 2026-10-01. With a path-scoped
  `--allow-tools "Read(//<plugin>/skills/**)"` grant on one case, both with-arm runs still denied a
  spoke `Read` and the run's settings held no deny rule, verified 2026-10-02.
- 2.1.289: the `debugging` suite read `skills/debug/reference/rendered-view.md` in all three
  with-arm runs of one case, with `is_error` unset and `permission_denials: []`; the
  `architecture` and `planning` suites (12 with-arm runs each) had every spoke `Read` succeed,
  including `skills/interview/context/loop.md` and `skills/interview/context/relentless-mode.md`
  (10 of 12 `planning` runs read a `context/` file) and the plugin-level
  `plugins/planning/reference/artifact-protocol.md`, with no `Read` denied, verified 2026-10-04.
  At that version a skill's `context/`, `reference/`, `actions/` and `templates/` reads succeeded
  with no grant.
- 2.1.316, one with-arm run each of this plugin's `grading-method-choice`: copied to a directory
  named `evals`, the `Read` of a methodology reference file (`grading.md` then; its content is now the upstream [Grade your evaluations](https://platform.claude.com/docs/en/test-and-evaluate/develop-tests#grade-your-evaluations) section) was denied with the text
  above and listed in `permission_denials`; copied to `evals-plugin`, the same `Read` succeeded,
  verified 2026-10-31. The run's sandbox settings listed the plugin root under `denyRead`. Every
  denial above is this plugin, whose directory is named `evals` like the default eval directory,
  so the earlier entries do not show a version boundary.

For what a grant covers, see <https://code.claude.com/docs/en/plugin-evals#grant-tools>, as of
2026-10-02. Recheck: re-run one case with `--keep-temp` and read the with-arm trace.

## Ceiling, trust and report behavior

- The ceiling's two shapes, `--trust-plugin` persisting, and `--json <file>` suppressing the
  table: reproduced across five pilot passes at Claude Code 2.1.269 and 2.1.270, recorded in
  [`docs/specs/plugin-evals-pilot-measurement.md`](https://github.com/melodic-software/claude-code-plugins/blob/9a0d6f5cf47098fa73bb4b8bb41336be1945c70e/docs/specs/plugin-evals-pilot-measurement.md),
  "Observations for the runner skill", verified 2026-09-12 against the `--max-cost-usd` and
  exit-code rows of the plugin-evals page. Recheck: re-run one ceilinged pass.
- A usage or rate limit not marked partial, `kept local` versus publishing, and `init` needing a
  terminal: the plugin-evals page's troubleshooting entry for a usage or rate limit, its HTML-report
  section, and its "Write a case manually" and CI sections, verified 2026-09-13.
- A headless `-p` session that backgrounded the CLI call exited, and the run ended unfinished
  (2026-09-13: empty `out/`, no JSON; 2026-10-04: three runs partial, interrupted, INVALID),
  seen on the versions current then. Which way those runs backgrounded the call is not
  recorded, so they do not show why the runs died.
- 2.1.316, a host probe on a throwaway one-case plugin, 2026-10-31: a `claude -p` session told to
  start the command through the Bash tool with `run_in_background`, answer at once and not wait,
  stayed open until the command ended. A `claude plugin eval` run (one case, two runs, 12 s)
  exited 0 with `partial: false` and wrote its results JSON; a `sleep 120` stand-in wrote its
  marker. A shell-level `(sleep 60; ...) &` inside a foreground Bash call got no wait: the
  session answered and exited about a minute before the child wrote its marker. That arm was a
  stand-in, not `claude plugin eval`. No arm tested a time limit. Recheck: re-run the three arms
  on a release that touches background tasks or `-p` exit.

## Cost anchors

List-price estimates measured on this plugin's own read-only suite with no `--model` (it served
opus-5-5):

| Claude Code | Date | Pass | Cost |
|---|---|---|---|
| 2.1.287 | 2026-10-02 | 24 runs: four cases, three runs, two arms, sonnet judge | 1.67 USD |
| 2.1.287 | 2026-10-02 | 16 runs: two runs, haiku judge (Haiku 4.5) | 0.98 USD |
| 2.1.287 | 2026-10-02 | 42 short single-arm calibration runs | 1.79 USD |
| 2.1.296 | 2026-10-11 | 16 runs: four cases, two runs, two arms, haiku judge (Haiku 5.5) | 1.98 USD |

That is 0.04 to 0.125 USD per run on average, judge calls included, and 0.03 to 0.2 USD for one
run. The 0.2 USD headroom figure is 1.6 to 4.7 times each pass's per-run cost.

The older 0.8 USD per without-run anchor came from passes at 2.1.270 (2026-09-12 and 2026-09-13)
whose without-arm loaded the bundled `claude-api` skill on every run, costing five to seven times
the with-arm; that skill's injected body was about fourteen times the size of this plugin's hub.
At 2.1.287 no without-run loaded a skill, and that arm cost less than the with-arm.

Recheck: a Claude Code release note touches `plugin eval`, the model a run serves changes, or a
pass averages more than 0.2 USD per run. Then re-derive from the last three passes.

## Timing anchors

List-price estimates and timings measured on 2026-12-21 on Claude Code 2.1.353 (`effort: medium`,
CI `mode: suite`, `--ablation none`, 3 `pe-*` cases × 3 runs = 9 single-arm runs; Refs
[#21381](https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7901382785)):

| Model | Pass | Per-run dur (p50 / max) | Summed run dur | CI eval job wall | List-price estimate | Capped | CI run |
|---|---|---|---|---|---|---|---|
| `claude-sonnet-5-5` | 3 `pe-*` × 3, `ablation=none` | 8.0s / 16.0s | ~72s | 2m 25s (workflow 4m 21s) | 1.06 USD | 0 | [50719129278](https://github.com/melodic-software/claude-code-plugins/actions/runs/50719129278) |
| `claude-opus-5-5` | 3 `pe-*` × 3, `ablation=none` | 10.0s / 18.0s | ~90s | 2m 44s (workflow 4m 36s) | 2.07 USD | 0 | [50719132293](https://github.com/melodic-software/claude-code-plugins/actions/runs/50719132293) |

- **Per-run duration vs. end-to-end wall time:** individual runs finish in ~8–18s, while the
  end-to-end CI eval job wall time (~2.5–2.7 min; full workflow ~4.5 min) includes ~1.5–2 min of
  fixed overhead (runner setup, credit checks, sandbox staging, and CLI overhead) that does not
  scale with run count.
- **Two-arm ablation and timeout sizing:** default `--ablation with-without` doubles the agent runs
  (`cases × runs × 2`) relative to the measured single-arm (`ablation=none`) passes above (~3m for
  3×3), and local passes with `--judge-model opus` add judge calls. No 2-arm pass was measured on
  2026-12-21; extrapolating from the measured p50 single-arm timings at concurrency 1 gives an
  unmeasured estimate of ~6m for a typical 3×3 2-arm + judge pass (~2m fixed overhead + ~3m for 18
  runs at ~10s p50 + judge calls, or ~7.5m+ at the 18s per-run max). Size tool timeouts from the
  formula `fixed overhead + (cases × runs × arms × max per-run duration) / concurrency + judge
  overhead` rather than the retired `claude-opus-5` pilot anchor.
- **Turn-cap check (Item 39, `max_turns: 10`):** verified healthy on 2026-12-21 (Claude Code 2.1.353,
  6 cases × 3 runs = 18 runs, `effort: medium`; list-price estimates): `claude-sonnet-5-5` p50 3.0 /
  max 5 turns, `capped=0`, p50 10.0s / max 14.0s, 1.23 USD
  ([50710777283](https://github.com/melodic-software/claude-code-plugins/actions/runs/50710777283));
  `claude-opus-5-5` p50 3.0 / max 4 turns, `capped=0`, p50 10.0s / max 16.0s, 2.65 USD
  ([50710779688](https://github.com/melodic-software/claude-code-plugins/actions/runs/50710779688)).

Recheck: a Claude Code release note touches `plugin eval`, the served model changes, or a
three-case single-arm pass exceeds 3 minutes eval job wall time.
