# Gather-block composition record

The claim that a skill's whole pre-compute block reaches the shell as a single invocation is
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
| A command whose working directory resolves to (or cannot be verified outside) the main checkout, or whose text redirects git into it; before Claude Code 2.1.345, also any command whose text the guard could not verify kept git inside the worktree | Split into plain, separate commands and spell each value literally (or update to 2.1.345+ for pre-2.1.345 unverifiable-command refusals) | [Worktrees: how Claude Code enforces isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation); [Errors: command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks); [2.1.345](https://code.claude.com/docs/en/changelog#2-1-345) |
| A compound command with a path word the guard reads as git, such as `github` in a ghq path (`~/repos/github.com/...`) or a slice path ending in `git` (pre-2.1.337/2.1.345 false-positive class) | Run it as one plain call | Owner decision on #5673, from one machine's hook list; the slice-path probe in #6067 allowed the same path as one plain command. [2.1.337](https://code.claude.com/docs/en/changelog#2-1-337) (item 2.1.337-012) fixed worktree sessions and subagents refusing commands that name a path or branch such as `tests/eval` or `x/source`, and [2.1.345](https://code.claude.com/docs/en/changelog#2-1-345) dropped unverifiable-command refusals ([Errors](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks)); neither upstream page documents path-word matching directly, and no headless `--worktree` probe has re-checked compound `github`/`/git` paths on 2.1.345+ yet |
| `eval` as a command word | Stop and give the user the exact command to run | `/evals:plugin-eval`; upstream watch in #5696; [2.1.337](https://code.claude.com/docs/en/changelog#2-1-337); [2.1.345](https://code.claude.com/docs/en/changelog#2-1-345) |

**Not settled.** The live errors section documents that Claude Code 2.1.345 stopped refusing
commands whose text cannot be verified (`computed at runtime`). Earlier, the #5673 report of a
2026-09-30 refusal of `sed -n ... $F` (with `F` a scratchpad file) left open whether `$VAR` reads
not touching git could still trip pre-2.1.345 guards. No headless `--worktree` probe on 2.1.345+
has re-checked compound `github`/`/git` paths or `$F` directly yet; keep `$` other than a bare
`$HOME` out of worker commands until one does (and for pre-2.1.345 clients).

**Basis.** The two upstream sections linked in the table and the
[2.1.337](https://code.claude.com/docs/en/changelog#2-1-337) and
[2.1.345](https://code.claude.com/docs/en/changelog#2-1-345) changelog entries, all read
2026-12-16, plus, for the bare `$HOME` exception, the observation `/session-flow:handoff` records
for its run-time gather (as of 2026-10-11, citing melodic-software/claude-code-plugins#1687).
**Recheck trigger.** Either upstream section changes the checks or versions it names, a release
note changes how worktree-isolated agents screen commands or `$`-expansion, or a headless
`--worktree` probe on 2.1.345+ tests compound `github`/`/git` paths and `sed -n 1,5p` on a `$F`
scratchpad path.
