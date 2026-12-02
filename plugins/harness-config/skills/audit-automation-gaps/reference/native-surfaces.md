# Automation recommender routing: decision records

Detail behind the `claude-code-setup` Boundary section in [SKILL.md](../SKILL.md). Each row is our
decision and the upstream source to read live before acting on it.

| Decision | Pointer |
|---|---|
| A repository with no Claude Code setup yet gets a first pass from the recommender, and this skill keeps the gated verdicts; read what the recommender covers and that it writes nothing | [claude-automation-recommender SKILL.md](https://github.com/anthropics/claude-plugins-official/blob/main/plugins/claude-code-setup/skills/claude-automation-recommender/SKILL.md) |
| The route is presence-gated and never assumes the plugin is installed or enabled; read how a person installs a plugin from the official marketplace before suggesting it | [Install and manage plugins: install a plugin](https://code.claude.com/docs/en/discover-plugins#install-a-plugin) |
