# Security routing: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and
the upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| A verified security-relevant finding in resting code is recommended to the Claude Security plugin for an in-depth scan of its path; read where the plugin sits among other security tools | [claude-security: how the plugin fits with other security tools](https://code.claude.com/docs/en/claude-security#how-the-plugin-fits-with-other-security-tools) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read its prerequisites and install steps before suggesting it | [claude-security: prerequisites](https://code.claude.com/docs/en/claude-security#prerequisites), [claude-security: install the plugin](https://code.claude.com/docs/en/claude-security#install-the-plugin) |
| This skill never starts a scan or asks for patch files; read what a scan and a fix run write before recommending one | [claude-security: scan and fix your codebase](https://code.claude.com/docs/en/claude-security#scan-and-fix-your-codebase) |
