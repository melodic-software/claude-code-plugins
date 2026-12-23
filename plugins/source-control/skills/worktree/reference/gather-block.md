# Gather-block composition record

The claim that a skill's whole pre-compute block reaches the shell as a single invocation is
unproven. What a worktree-isolated session does with the block is
recorded in a repository convention; the first section below points there. The second section is the owner
record for the Bash shapes a worktree-isolated session accepts.

## The pre-compute block runs as one shell invocation

The record (claim, basis, as-of date and recheck trigger) lives in the
[gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation),
"The pre-compute block runs as one shell invocation". Cite it there.

## Accepted command shapes for body-time and subagent Bash

The owner record for which Bash shapes a worktree-isolated session runs without a retry. It covers
every Bash call in the session (a skill's body steps and each subagent it spawns), not only a
pre-compute block. A worker brief that sends a subagent into an isolated session points here
instead of restating the shapes.

**Accepted.** One plain command per call, with a literal absolute path and no `$` expansion other
than a bare `$HOME`, which the guard accepts per the observation
`/session-flow:handoff` records for its run-time gather. Give
each git read its own call. Read a file with the Read tool rather than `sed`, `cat` or `head` over
a path held in a variable.

**Refused.** The first and third classes come from Claude Code's built-in isolation guard;
the second is attributed to it by owner decision (see its basis). None of the refusal texts quoted
in #5673 appears in this repository's hooks.

| Class | Rewrite | Basis |
| --- | --- | --- |
| A command that trips Claude Code's worktree isolation guard; check the upstream worktrees and errors sections for current refusal rules | Split into plain, separate commands and spell each value literally | [Worktrees: how Claude Code enforces isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation); [Errors: command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks) |
| A compound command with a path word the guard reads as git, such as `github` in a ghq path (`~/repos/github.com/...`) or a slice path ending in `git` | Run it as one plain call | Owner decision on #5673, from one machine's hook list; the slice-path probe in #6067 allowed the same path as one plain command. Keep this plain-call rewrite pending a live headless `--worktree` re-probe of compound path words against current upstream rules ([Errors: command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks), [changelog 2.1.337](https://code.claude.com/docs/en/changelog#2-1-337), [changelog 2.1.345](https://code.claude.com/docs/en/changelog#2-1-345)) |
| `eval` as a command word | Stop and give the user the exact command to run | `/evals:plugin-eval`; upstream watch in #5696 |

**Not settled.** The pre-compute record's non-git `$VAR` observation and the #5673 report of a
2026-09-30 refusal of `sed -n ... $F` (with `F` a scratchpad file) have not been reconciled by a
live headless `--worktree` probe against current upstream isolation rules
([Errors: command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks)).
Keep `$` other than a bare `$HOME` out of worker commands until a probe settles it.

**Basis.** The upstream sections linked above are pointer records (read live rather than storing an
upstream behavior or version snapshot); for the bare `$HOME` exception, the observation
`/session-flow:handoff` records for its run-time gather (as of 2026-10-11, citing
melodic-software/claude-code-plugins#1687). **Recheck trigger.** Either linked upstream section
changes its isolation checks, a changelog note changes worktree command screening or `$`-expansion
handling, or a headless `--worktree` probe re-tests compound `github`/`/git` paths and
`sed -n 1,5p` on a `$F` scratchpad path.
