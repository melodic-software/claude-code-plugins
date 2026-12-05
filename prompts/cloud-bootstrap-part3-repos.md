# Part 3: per-repo cloud-bootstrap migration prompt

Hub: [cloud-bootstrap-rollout.md](cloud-bootstrap-rollout.md). Paste into a session on each
repository to migrate from `.claude/hooks/session-start.sh` to `.claude/cloud-bootstrap.sh`.

```text
Migrate this repository's Claude Code cloud bootstrap from the SessionStart-hook
layout to the split cloud-bootstrap layout.

Context (verified 2026-08-15 in melodic-software/claude-code-plugins, see its
docs/cloud-sessions.md §"Plugins in sessions on this repo"): Claude Code builds
its plugin/command/skill registry at process start and never re-reads it, so
anything a SessionStart hook installs is invisible to the session that ran the
hook. Our account environments fetch the standards cloud-environment component
at cache build; after cloning, it runs the repo's committed
.claude/cloud-bootstrap.sh (that exact path only, with no session-start.sh
fallback) with CLAUDE_CODE_REMOTE=true before the session process launches.
That pre-launch call is what makes plugins live at turn one, so this migration
is what switches it on for this repo. The SessionStart hook stays registered
and runs the same script per
session start/resume as drift repair (the environment cache can be ~7 days
stale); its plugin installs go live at the next resume.

Do this:
1. If .claude/hooks/session-start.sh exists, git mv it to
   .claude/cloud-bootstrap.sh. If the repo has no cloud bootstrap script at
   all, stop and report that instead of inventing one.
2. Keep the script's CLAUDE_CODE_REMOTE guard, idempotency, and provisioning
   logic intact, but audit any path-relative self-location: a fallback that
   derives the repo root from the script's own path (e.g.
   "$(dirname "${BASH_SOURCE[0]}")/../.." from the old .claude/hooks/ depth)
   now resolves one level too high. Adjust it to the new .claude/ depth
   ("$(dirname "${BASH_SOURCE[0]}")/..") and keep CLAUDE_PROJECT_DIR as the
   preferred source of the root.
3. Rewrite header comments that describe it as "a SessionStart hook": it is
   the repo's cloud bootstrap with two callers, the environment cache build
   pre-launch (the only path that gets plugins loaded at turn one) and the
   SessionStart hook (per-session drift repair).
4. In .claude/settings.json, point the SessionStart hook (matcher
   startup|resume) at:
   bash "$CLAUDE_PROJECT_DIR/.claude/cloud-bootstrap.sh"
   Leave all other hooks and settings untouched.
5. Search the repo for remaining references to session-start.sh (docs, CI,
   scripts) and update them.
6. Verify: bash -n on the script; shellcheck if available; in this cloud
   session run it twice with CLAUDE_CODE_REMOTE=true and confirm the second
   run is a fast no-op and that it operated on the repo root (not its
   parent); run it once without the variable and confirm it exits immediately
   without mutating anything.
7. Commit with a Conventional Commits message, e.g.
   refactor(claude): split cloud bootstrap out of the SessionStart hook
   and push / open a PR per this repository's contribution conventions.

Report: what moved, the new hook registration, any references you could not
fix, and the verification results.
```
