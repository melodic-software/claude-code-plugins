# Part 2: per-account cloud environment setup

Hub: [cloud-bootstrap-rollout.md](cloud-bootstrap-rollout.md). Complete
[Part 1](cloud-bootstrap-part1-standards.md) first. Takes ~2 minutes per account.

For each claude.ai account, at [claude.ai/code](https://claude.ai/code) → environment selector →
edit **Default** (one environment per account; see
[One environment per account?](cloud-bootstrap-rollout.md#one-environment-per-account)):

1. **Network access**: **Full** (operator decision 2026-08-22; rationale in
   [cloud-fleet-setup.md](../docs/cloud-fleet-setup.md#step-1-the-shared-environment-claudeai-ui-one-time)).
   **Full** removes the blocked-host failure class, including the `dot.net` special case, so
   [#2654](https://github.com/melodic-software/claude-code-plugins/issues/2654) Blocker 1 is moot
   under Full. The one exception is an account that handles sensitive material: drop that account
   back to **Custom**, and configure it in full, or the .NET SDK install is back in the failure
   mode Blocker 1 found. In full means **Also include default list of common package managers**
   checked, plus `dot.net`, `aka.ms`, `builds.dotnet.microsoft.com`,
   `download.visualstudio.microsoft.com`.
2. **Environment variables**: none (who can read them is in
   [Set environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables)).
3. **Setup script**: paste the canonical stub below (same as
   [cloud-fleet-setup.md](../docs/cloud-fleet-setup.md) step 1), save. Saving rebuilds the
   environment cache, which is also how a later standards component change is picked up early:
   any trivial edit-and-save forces a rebuild.

   ```bash
   #!/bin/bash
   curl -fsSL https://raw.githubusercontent.com/melodic-software/standards/main/components/cloud-environment/setup.sh \
     -o /tmp/melodic-env-setup.sh && bash /tmp/melodic-env-setup.sh
   exit 0
   ```

4. **Verify**: start a fresh session on a repo that declares plugins and make the *first*
   message a plugin slash command (e.g. `/harness-config:audit` on claude-code-plugins). If it
   resolves, pre-launch install works end to end. If not: `/opt/melodic-env-setup.done` missing
   means an interrupted cache build (#2654 Blocker 2, so force a rebuild);
   `/var/log/melodic-env-setup.log` shows what the build did; and a populated
   `~/.claude/plugins/installed_plugins.json` alongside an unloaded catalog means the snapshot's
   `~/.claude` did not reach the session, a platform limitation to report upstream (resume is
   the standing workaround). If SessionStart alone just installed plugins and the first slash
   returns `Unknown command`, that is the harness residual documented in
   [cloud-sessions.md](../docs/cloud-sessions.md) (#2733): resume, or read the skill's
   `SKILL.md` from the working tree. Do not expect a plugin-side fix.
