# Part 1: standards repo cloud-bootstrap prompt

Hub: [cloud-bootstrap-rollout.md](cloud-bootstrap-rollout.md). Paste once into a session on
`melodic-software/standards` before running [Part 2](cloud-bootstrap-part2-accounts.md).

```text
Update the existing Claude Code cloud-environment component in this repo
(components/cloud-environment/setup.sh and its README) for the fleet's
bootstrap-rename rollout.

Context (verified 2026-08-15 in melodic-software/claude-code-plugins, in its
docs/cloud-sessions.md §"Plugins in sessions on this repo" and
docs/cloud-fleet-setup.md): Claude Code builds its plugin/command/skill
registry at process start and never re-reads it, so plugin installs must land
before the session process launches, meaning in this component at environment
cache build, to be loaded at turn one. Fleet repos are renaming their
committed bootstrap from .claude/hooks/session-start.sh to
.claude/cloud-bootstrap.sh (one script, two callers: this component
pre-launch, and the repo's SessionStart hook per session).

Do this:
1. Where the component runs the checked-out repo's bootstrap, invoke
   .claude/cloud-bootstrap.sh when present, and only that path, with no
   session-start.sh fallback, best-effort (|| true) with
   CLAUDE_CODE_REMOTE=true and with CLAUDE_PROJECT_DIR set to the checkout
   root, so repo scripts never have to guess their root from their own path.
   A repo without the file is a clean no-op: it simply has not migrated yet,
   and its sessions rely on their SessionStart hook until it does.
2. Update the component README (division of labor, account stub if it is
   reproduced there) to match, and restate the rebuild rule: a merged
   component change reaches an environment only on its next cache rebuild,
   and a trivial edit to the account's script field forces one.
3. shellcheck the script, keep every step best-effort and exit-0 within the
   cache-build limit in the cloud-environments docs' Script requirements
   section, then commit (Conventional Commits) and
   push / open a PR per this repo's conventions.

Report the diff summary and anything you could not verify from this session.
```
