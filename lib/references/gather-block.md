# Gather-block composition record

Owner doc for the gather-block rule text that many skills in this marketplace carry, and for what a
worktree-isolated session does with a skill's pre-compute block. Cite this page instead of restating
either.

The record of which Bash shapes a worktree-isolated session accepts at body time and in subagents
is owned by `/source-control:worktree`, under "Accepted command shapes for body-time and subagent
Bash".

## The gather-block rule text has one home

[`BLOCK_TEXT` in `scripts/sync-gather-block.py`](../../scripts/sync-gather-block.py) is the one home of the rule text a skill's `## Repository context. Gather
first` section carries: run each listed command as its own Bash call and send them all in parallel
in one message. [`scripts/sync-gather-block.py`](../../scripts/sync-gather-block.py) writes it
between the `BEGIN GENERATED: gather-block` and `END GENERATED: gather-block` markers in every
`plugins/*/skills/*/SKILL.md` that carries them, and CI runs it with `--check`. A skill opts in by
carrying the markers, so they are the consumer list. The commands stay outside the markers, since
each skill gathers its own. Edit `BLOCK_TEXT` in `scripts/sync-gather-block.py`, then run the script; never hand-edit a generated block.
A skill whose body reads none of the gathered values carries no gather section at all.

## The pre-compute block runs as one shell invocation

This heading keeps its name because the generated blocks and other skills link to it.

**Why git reads are body calls.** A pre-computed command that fails or is refused stops the whole
skill from loading. A body call that fails leaves one value unknown, and the skill carries on.

- **Pointer**: when checking what a failed or refused command does to the load, fetch
  [Skills: when an injected command fails](https://code.claude.com/docs/en/skills#when-an-injected-command-fails)
  and
  [Skills: permission checks on injected commands](https://code.claude.com/docs/en/skills#permission-checks-on-injected-commands)
  live.

A git command that shares a block with other lines is no reason to refuse the block: no session and
no gate does so.

**Claim.** A worktree-isolated session runs a `## Pre-computed context` block that holds a git
command and other lines. It refuses the block when a command runs git outside the session's own
worktree, for example `git -C <main checkout>`.

**Basis.**

- A probe on 2026-12-23 with Claude Code 2.1.357, in a throwaway repository, by
  `claude -p --worktree` and by a subagent with `isolation: worktree`. A block of one git line and
  two other lines, and a block of three git lines with pipes and `||` lists, both ran. The control,
  a block with `git -C <main checkout> status`, was refused both ways.
- **Pointer**: when checking which command shapes a worktree-isolated session refuses, fetch
  [Worktrees: how Claude Code enforces isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)
  and
  [Errors: command blocked by the worktree isolation checks](https://code.claude.com/docs/en/errors#command-blocked-by-the-worktree-isolation-checks)
  live.

**Recheck trigger.** The worktrees page changes its isolation checks, or a release note names skill
shell injection or worktree isolation.

**Scope.** The probe did not test how Claude Code groups a block's commands.

## Named readers

- `scripts/sync-gather-block.py` (inlines and syncs the generated gather-block across 36 `plugins/*/skills/*/SKILL.md` files)
- `plugins/attribution/skills/setup/SKILL.md`, `plugins/eol-normalizer/skills/setup/SKILL.md`, `plugins/repo-hygiene/skills/setup/SKILL.md`, `plugins/source-control/skills/babysit-prs/SKILL.md`
- `plugins/playbooks/skills/skill-authoring/reference/precompute-context.md`, `plugins/source-control/skills/commit/reference/config-probes.md`, `plugins/source-control/skills/worktree/reference/gather-block.md`
- `docs/upstream/claude-code.md`
