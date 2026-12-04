# Escalation record write: launch mode

**Background-job launch mode.** The tracker marker comment is the escalation of record whether or
not the record file was written. A loop lane must not call `EnterWorktree` (the terminal would end
the long-lived orchestrator session). Launch a background lane from inside an isolated linked git
worktree to keep the record Write; a background launch from a checkout that is not a linked
worktree may have the Write refused or landed in an auto-created worktree. Which launch conditions
let the record file be written is a harness behavior this convention does not verify. The
work-loop skill's "Background-job launch mode" paragraph in
[`SKILL.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/work-items/skills/work-loop/SKILL.md)
owns that text and its verification record.
