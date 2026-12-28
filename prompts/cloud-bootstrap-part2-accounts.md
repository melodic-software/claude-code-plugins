# Part 2: per-account cloud environment setup

Hub: [cloud-bootstrap-rollout.md](cloud-bootstrap-rollout.md). Takes ~2 minutes per account.

For each claude.ai account, at [claude.ai/code](https://claude.ai/code) → environment selector →
edit **Default** (one environment per account; see
[One environment per account?](cloud-bootstrap-rollout.md#one-environment-per-account)):

1. **Network access**: **Full** (operator decision 2026-08-22: avoids `.NET` installer redirect `403`s
   under Trusted). For an account handling sensitive material, use **Custom** with **Also include
   default list of common package managers** checked plus `dot.net`, `aka.ms`,
   `builds.dotnet.microsoft.com`, and `download.visualstudio.microsoft.com`.
2. **Environment variables**: none (who can read them is in
   [Set environment variables](https://code.claude.com/docs/en/cloud-environments#set-environment-variables)).
3. **Setup script**: paste the
   [bootstrap from standards](https://github.com/melodic-software/standards/blob/main/components/cloud-environment/README.md#bootstrap-paste-into-the-environments-setup-script-field),
   save. Saving rebuilds the environment cache, which is also how a later standards component
   change is picked up early: any trivial edit-and-save forces a rebuild.

4. **Verify**: start a cloud session and confirm:
   - `cat /opt/melodic-env-setup.done` exists (missing means the cache build stopped early; inspect
     `/var/log/melodic-env-setup.log` and force a rebuild via a trivial setup-script edit);
   - `gh --version` matches `GH_VERSION` in standards `setup.sh`, `pwsh`, `dotnet --list-sdks`,
     `node --version`, `shfmt`, `vault-exec`, and `pages-publish` resolve;
   - no `~/.claude/settings.json` was written by `setup.sh`, and `echo $GH_TOKEN` prints
     `proxy-injected`.
